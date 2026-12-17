{ pkgs, lib, nonoProfile, nono, sshSettings ? { } }:

# Shared Bubblewrap sandbox builder for coding agents.
#
# Builds two variants from a single agent definition via `mkPair`:
#   1. `<agent>-sandbox`       (withCreds = false): fast plain Bubblewrap with `--share-net`
#                              and no injected API credentials.
#   2. `<agent>-sandbox-creds` (withCreds = true):  Bubblewrap WITHOUT `--share-net`,
#                              bridged over Unix sockets to a per-session `nono proxy`
#                              for phantom-token credential injection & L7 wofi approvals.
#
# Common Bubblewrap layout:
# --unshare-all        isolates pid, ipc, uts, mount, user, cgroup (and net when withCreds)
# --share-net          enabled ONLY in plain `<agent>-sandbox`
# --die-with-parent    kill sandbox if the wrapper exits
# (no --new-session)   it would break resize (SIGWINCH); TIOCSTI terminal injection is
#                      blocked kernel-wide instead (dev.tty.legacy_tiocsti = 0, set in
#                      modules/agent-sandboxes.nix)
# --uid/--gid          preserves real uid/gid inside the user namespace
# --proc/--dev         minimal proc and dev filesystems
# --tmpfs /tmp         fresh tmp to avoid leaks from other processes
# --ro-bind /nix       Nix store binaries and libraries
# --ro-bind /etc       SSL certs, DNS, TLS (lifts /.host-etc inside FHS IDE terminals;
#                      --tmpfs /etc/ssh hides host SSH config)
# --ro-bind /run/current-system  symlinks to /nix/store binaries (needed for PATH)
# --tmpfs $HOME        blank home - hides ssh keys, age keys, dotfiles, shell history
# --bind $PWD          read-write access to the current project directory
let
  mkSandbox = {
    name,
    command,
    withCreds ? false,
    nonoProfiles ? nonoProfile.defaults,
    stateDirs ? [ ],
    mkdirDirs ? stateDirs,
    stateFiles ? [ ],
    roBinds ? [ ],
    extraBwrapArgs ? [ ],
    extraFlagInit ? "",
    extraFlagCases ? "",
    extraPreBwrap ? "",
    allowedSshHosts ? [ "hetzner-green" "hetzner-blue" ],
  }:
    let
      escapedCommand = lib.concatMapStringsSep " " lib.escapeShellArg command;

      # Common startup: create persistent state paths, parse CLI flags, detect /.host-etc,
      # and assemble per-agent Bubblewrap bind arguments.
      commonPreamble = ''
        set -euo pipefail

        ${lib.concatMapStringsSep "\n" (d: ''mkdir -p "$HOME/${d}"'') mkdirDirs}
        ${lib.concatMapStringsSep "\n" (f: ''touch "$HOME/${f}"'') stateFiles}

        EXTRA_ARGS=()
        ${extraFlagInit}
        while [ "$#" -gt 0 ]; do
          case "$1" in
            ${extraFlagCases}
            *)
              break
              ;;
          esac
        done
        ${extraPreBwrap}

        # Bind the whole /etc directory so atomically replaced files like /etc/resolv.conf
        # stay live across Wi-Fi/VPN changes. Inside NixOS buildFHSEnv (VS Code / Antigravity
        # IDE), /etc is a tmpfs of symlinks into /.host-etc, so lift /.host-etc directly.
        ETC_SRC=/etc
        if [ -d /.host-etc ]; then
          ETC_SRC=/.host-etc
        fi

        ${lib.concatMapStringsSep "\n" (d: ''EXTRA_ARGS+=(--bind "$HOME/${d}" "$HOME/${d}")'') stateDirs}
        ${lib.concatMapStringsSep "\n" (f: ''EXTRA_ARGS+=(--bind "$HOME/${f}" "$HOME/${f}")'') stateFiles}
        ${lib.concatMapStringsSep "\n" (p: ''EXTRA_ARGS+=(--ro-bind-try "$HOME/${p}" "$HOME/${p}")'') roBinds}
        ${lib.concatMapStringsSep "\n" (a: ''EXTRA_ARGS+=(${a})'') extraBwrapArgs}

        if [ -n "''${SSH_AUTH_SOCK:-}" ] && [ -S "$SSH_AUTH_SOCK" ]; then
          EXTRA_ARGS+=(--bind "$SSH_AUTH_SOCK" /run/sandbox/ssh-agent --setenv SSH_AUTH_SOCK /run/sandbox/ssh-agent)
        fi
      '';

      commonBwrapFlags = lib.removeSuffix "\n" ''
        --uid "$(id -u)" --gid "$(id -g)" \
        --proc /proc --dev /dev --tmpfs /tmp \
        --ro-bind /nix /nix \
        --symlink /run/current-system/sw/bin/sh /bin/sh \
        --symlink /run/current-system/sw/bin/env /usr/bin/env \
        --ro-bind "$ETC_SRC" /etc --tmpfs /etc/ssh \
        --ro-bind-try /run/current-system /run/current-system \
        --tmpfs "$HOME" \
        --ro-bind-try "$HOME/.config/git/config" "$HOME/.config/git/config" \
        --ro-bind-try "$HOME/.config/git/ignore" "$HOME/.config/git/ignore" \
        --ro-bind-try "$HOME/.ssh/known_hosts" "$HOME/.ssh/known_hosts" \
        --bind "$PWD" "$PWD" --chdir "$PWD"
      '';

      # --- Variant 1: Plain `<agent>-sandbox` (--share-net, no proxy) ---
      plainScript = ''
        ${commonPreamble}

        exec ${pkgs.bubblewrap}/bin/bwrap \
          --unshare-all --share-net --die-with-parent \
          ${commonBwrapFlags} \
          "''${EXTRA_ARGS[@]}" \
          -- ${escapedCommand} "$@"
      '';

      # --- Variant 2: `<agent>-sandbox-creds` (no --share-net, nono proxy + UDS) ---
      merged = nonoProfile.merge nonoProfiles;
      profileJson = pkgs.writeText "${name}-nono.json" (builtins.toJSON merged.profile);
      creds = merged.profile.network.custom_credentials or { };

      # Resolve allowed SSH host aliases directly from Home Manager's
      # `programs.ssh.settings` (defined in modules/ssh.nix) so IPs/users stay DRY.
      sshHosts = map (alias:
        let h = sshSettings.${alias}.data; in {
          inherit alias;
          hostname = h.Hostname;
          user = h.User;
          target = "${h.Hostname}:${toString (h.Port or 22)}";
        }
      ) (lib.filter (alias: sshSettings ? ${alias}) allowedSshHosts);

      # SSH config copied into sandbox $HOME/.ssh/config (mode 0600, user-owned)
      # so OpenSSH routes ONLY the listed dev hosts through their Unix sockets.
      sshConfig = pkgs.writeText "${name}-ssh-config" (
        lib.concatMapStringsSep "\n" (h: ''
          Host ${h.alias} ${h.hostname}
            User ${h.user}
            ProxyCommand ${pkgs.socat}/bin/socat - UNIX-CONNECT:/run/sandbox/ssh-${h.alias}.sock
        '') sshHosts
      );

      sandboxInit = pkgs.writeShellScript "${name}-init" ''
        install -d -m 700 "$HOME/.ssh"
        install -m 600 ${sshConfig} "$HOME/.ssh/config"

        ${pkgs.socat}/bin/socat \
          TCP-LISTEN:8080,bind=127.0.0.1,fork,reuseaddr \
          UNIX-CONNECT:/run/sandbox/proxy.sock 2>>/tmp/socat.log &
        sleep 0.1

        exec ${escapedCommand} "$@"
      '';

      credsScript = ''
        ${commonPreamble}

        # Per-session directory for sockets and nono runtime files; cleaned up on exit.
        WORK="$(mktemp -d "''${XDG_RUNTIME_DIR:-/tmp}/${name}.XXXXXX")"
        chmod 700 "$WORK"
        PIDS=()
        cleanup() {
          for p in "''${PIDS[@]}"; do kill "$p" 2>/dev/null || true; done
          rm -rf "$WORK"
        }
        trap cleanup EXIT INT TERM

        # 1. Start local wofi approval webhook.
        ${pkgs.python3}/bin/python3 ${./nono-approval-hook.py} \
          "$WORK/approval.sock" "${pkgs.wofi}/bin/wofi" "${pkgs.libnotify}/bin/notify-send" &
        PIDS+=($!)

        # 2. Pick a free loopback port and random session password for nono proxy.
        PORT="$(${pkgs.python3}/bin/python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')"
        TOKEN="$(${pkgs.openssl}/bin/openssl rand -hex 24)"
        sed "s|@APPROVAL_SOCK@|$WORK/approval.sock|g" ${profileJson} > "$WORK/profile.json"

        # Activate credentials whose host prerequisites are available,
        # and pass the matching phantom token env var into the sandbox.
        NONO_ARGS=(--listen 127.0.0.1 --port "$PORT" -p "$WORK/profile.json" --allow-http2)
        ACTIVE_CREDS=0
        ${lib.concatStringsSep "\n" (lib.mapAttrsToList (credName: def:
          let
            envVar = def.env_var or "";
            phantomFmt = def.phantom_format or "{}";
          in ''
            if ${merged.available credName}; then
              NONO_ARGS+=(--credential ${lib.escapeShellArg credName})
              ACTIVE_CREDS=1
              ${lib.optionalString (envVar != "") ''
                PHANTOM_TMPL=${lib.escapeShellArg phantomFmt}
                EXTRA_ARGS+=(--setenv ${lib.escapeShellArg envVar} "''${PHANTOM_TMPL/\{\}/$TOKEN}")
              ''}
            fi
          ''
        ) creds)}

        # 3. Start standalone nono proxy and wait until its port (and CA bundle) are ready.
        NONO_PROXY_PASS="$TOKEN" XDG_STATE_HOME="$WORK/state" \
          ${nono}/bin/nono proxy "''${NONO_ARGS[@]}" > "$WORK/proxy.log" 2>&1 &
        PIDS+=($!)

        CA_BUNDLE=""
        for _ in $(seq 1 50); do
          if ${pkgs.python3}/bin/python3 -c "import socket; socket.create_connection(('127.0.0.1', $PORT), 0.1).close()" 2>/dev/null; then
            if [ "$ACTIVE_CREDS" = "0" ]; then break; fi
            CA_BUNDLE="$(ls "$WORK"/state/nono/sessions/intercept-*/intercept-ca.pem 2>/dev/null | head -n1 || true)"
            [ -n "$CA_BUNDLE" ] && break
          fi
          sleep 0.1
        done
        if [ "$ACTIVE_CREDS" = "1" ] && [ -z "$CA_BUNDLE" ]; then
          echo "${name}: nono proxy failed to start:" >&2
          cat "$WORK/proxy.log" >&2
          exit 1
        fi
        CA_BUNDLE="''${CA_BUNDLE:-${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt}"

        # 4. Bridge nono proxy + allowed SSH hosts into the sandbox via Unix sockets.
        ${pkgs.socat}/bin/socat "UNIX-LISTEN:$WORK/proxy.sock,fork,reuseaddr,mode=600" "TCP:127.0.0.1:$PORT" 2>>"$WORK/socat.log" &
        PIDS+=($!)
        ${lib.concatMapStringsSep "\n" (h: ''
          ${pkgs.socat}/bin/socat "UNIX-LISTEN:$WORK/ssh-${h.alias}.sock,fork,reuseaddr,mode=600" "TCP:${h.target}" 2>>"$WORK/socat.log" &
          PIDS+=($!)
          EXTRA_ARGS+=(--ro-bind "$WORK/ssh-${h.alias}.sock" "/run/sandbox/ssh-${h.alias}.sock")
        '') sshHosts}
        sleep 0.1

        PROXY_URL="http://nono:$TOKEN@127.0.0.1:8080"

        # 5. Run the sandboxed agent without --share-net.
        ${pkgs.bubblewrap}/bin/bwrap \
          --unshare-all --die-with-parent \
          --setenv HTTP_PROXY "$PROXY_URL" \
          --setenv HTTPS_PROXY "$PROXY_URL" \
          --setenv http_proxy "$PROXY_URL" \
          --setenv https_proxy "$PROXY_URL" \
          --setenv NO_PROXY "localhost,127.0.0.1" \
          --setenv no_proxy "localhost,127.0.0.1" \
          --setenv SSL_CERT_FILE /run/sandbox/ca.pem \
          --setenv NIX_SSL_CERT_FILE /run/sandbox/ca.pem \
          --setenv CURL_CA_BUNDLE /run/sandbox/ca.pem \
          --setenv NODE_EXTRA_CA_CERTS /run/sandbox/ca.pem \
          --setenv REQUESTS_CA_BUNDLE /run/sandbox/ca.pem \
          --setenv GRPC_DEFAULT_SSL_ROOTS_FILE_PATH /run/sandbox/ca.pem \
          ${commonBwrapFlags} \
          --ro-bind "$WORK/proxy.sock" /run/sandbox/proxy.sock \
          --ro-bind "$CA_BUNDLE" /run/sandbox/ca.pem \
          "''${EXTRA_ARGS[@]}" \
          -- ${sandboxInit} "$@"
      '';
    in
    pkgs.writeShellScriptBin name (if withCreds then credsScript else plainScript);

  mkPair = { baseName, ... }@spec:
    let cleanSpec = builtins.removeAttrs spec [ "baseName" ]; in {
      plain = mkSandbox (cleanSpec // { name = "${baseName}-sandbox"; withCreds = false; });
      creds = mkSandbox (cleanSpec // { name = "${baseName}-sandbox-creds"; withCreds = true; });
    };
in
{
  inherit mkSandbox mkPair;
}

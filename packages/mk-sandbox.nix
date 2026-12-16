{ pkgs, lib, nono, sshSettings ? { } }:

# Reusable Bubblewrap + per-session `nono proxy` sandbox builder.
#
# Mirrors our existing bubblewrap wrappers (codex-sandbox, claude-sandbox, etc.),
# replacing `--share-net` with a Unix-socket bridge to `nono proxy`:
#
# --unshare-all        isolates all namespaces (pid, ipc, uts, mount, user, cgroup, net)
#                      NOTE: no --share-net — only isolated loopback exists inside
# --die-with-parent    kill sandbox if the wrapper exits
# --new-session        prevents terminal injection (TIOCSTI), breaks resize (SIGWINCH)
#                      Pass --secure to enable; omit for normal use with working resize
# --uid/--gid          preserves real uid/gid inside the user namespace
# --proc/--dev         minimal proc and dev filesystems
# --tmpfs /tmp         fresh tmp to avoid leaks from other processes
# --ro-bind /nix       actual binaries live here
# --ro-bind /etc       ssl certs, dns, tls (--tmpfs /etc/ssh hides host SSH config)
# --ro-bind /run/current-system  symlinks to /nix/store binaries (needed for PATH)
# --tmpfs $HOME        blank home - hides ssh keys, dotfiles, shell history, credentials
# --bind $PWD          read-write access to the project directory
#
# Network & credentials:
#   1. Host starts `nono-approval-hook.py` (wofi) + `nono proxy` (ephemeral port, token, CA).
#   2. Host `socat` bridges expose `nono proxy` and allowed SSH hosts as Unix sockets.
#   3. Inside the sandbox, a local `socat` listens on 127.0.0.1:8080 -> /run/sandbox/proxy.sock,
#      and standard HTTPS_PROXY / SSL_CERT_FILE env vars route traffic through it.
#   4. Everything runs per-session and is cleaned up on exit (no background daemons).
let
  # Merge a list of native `nono` JSON profiles (e.g. base.json + gitlab.json):
  # concatenates allow_domain lists and merges custom_credentials maps.
  mergeProfiles = files:
    let
      nets = map (f: (builtins.fromJSON (builtins.readFile f)).network or { }) files;
    in
    {
      network = (lib.foldl' lib.recursiveUpdate { } nets) // {
        allow_domain = lib.unique (lib.concatLists (map (n: n.allow_domain or [ ]) nets));
        custom_credentials = lib.foldl' (a: b: a // b) { } (map (n: n.custom_credentials or { }) nets);
      };
    };
in
{
  name,
  command,
  nonoProfiles ? [ ../home/nono/base.json ../home/nono/gitlab.json ],
  stateDirs ? [ ],
  stateFiles ? [ ],
  roBinds ? [ ],
  extraBwrapArgs ? [ ],
  allowedSshHosts ? [ "hetzner-green" "hetzner-blue" ],
}:
let
  merged = mergeProfiles nonoProfiles;
  profileJson = pkgs.writeText "${name}-nono.json" (builtins.toJSON merged);
  creds = merged.network.custom_credentials or { };

  # Resolve allowed SSH host aliases directly from Home Manager's
  # `programs.ssh.settings` (defined in modules/ssh.nix) so IPs/users stay DRY.
  sshHosts = map (alias:
    let h = sshSettings.${alias}.data; in {
      inherit alias;
      user = h.User;
      target = "${h.Hostname}:${toString (h.Port or 22)}";
    }
  ) (lib.filter (alias: sshSettings ? ${alias}) allowedSshHosts);

  # SSH config copied into sandbox $HOME/.ssh/config (mode 0600, user-owned)
  # so OpenSSH routes ONLY the listed dev hosts through their Unix sockets.
  sshConfig = pkgs.writeText "${name}-ssh-config" (
    lib.concatMapStringsSep "\n" (h: ''
      Host ${h.alias}
        User ${h.user}
        ProxyCommand ${pkgs.socat}/bin/socat - UNIX-CONNECT:/run/sandbox/ssh-${h.alias}.sock
    '') sshHosts
  );

  # Small entrypoint run inside bubblewrap before exec'ing the agent:
  # installs ~/.ssh/config into tmpfs and starts the local 127.0.0.1:8080 -> UDS bridge.
  sandboxInit = pkgs.writeShellScript "${name}-init" ''
    install -d -m 700 "$HOME/.ssh"
    install -m 600 ${sshConfig} "$HOME/.ssh/config"

    ${pkgs.socat}/bin/socat \
      TCP-LISTEN:8080,bind=127.0.0.1,fork,reuseaddr \
      UNIX-CONNECT:/run/sandbox/proxy.sock &
    sleep 0.1

    exec ${lib.concatMapStringsSep " " lib.escapeShellArg command} "$@"
  '';
in
pkgs.writeShellScriptBin name ''
  set -euo pipefail

  # Ensure persistent agent state paths exist before binding them in.
  ${lib.concatMapStringsSep "\n" (d: ''mkdir -p "$HOME/${d}"'') stateDirs}
  ${lib.concatMapStringsSep "\n" (f: ''touch "$HOME/${f}"'') stateFiles}

  NEW_SESSION=""
  if [ "''${1:-}" = "--secure" ]; then
    NEW_SESSION="--new-session"
    shift
  fi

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

  # Activate each credential defined in the JSONs if its secret file is readable,
  # and pass the matching phantom token env var into the sandbox.
  NONO_ARGS=(--listen 127.0.0.1 --port "$PORT" -p "$WORK/profile.json" --allow-http2)
  EXTRA_ARGS=()
  ACTIVE_CREDS=0
  ${lib.concatStringsSep "\n" (lib.mapAttrsToList (credName: def:
    let
      secretPath = lib.removePrefix "file://" (def.credential_key or "");
      envVar = def.env_var or "";
      phantomFmt = def.phantom_format or "{}";
    in ''
      if [ -r ${lib.escapeShellArg secretPath} ]; then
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
  ${pkgs.socat}/bin/socat "UNIX-LISTEN:$WORK/proxy.sock,fork,reuseaddr,mode=600" "TCP:127.0.0.1:$PORT" &
  PIDS+=($!)
  ${lib.concatMapStringsSep "\n" (h: ''
    ${pkgs.socat}/bin/socat "UNIX-LISTEN:$WORK/ssh-${h.alias}.sock,fork,reuseaddr,mode=600" "TCP:${h.target}" &
    PIDS+=($!)
    EXTRA_ARGS+=(--ro-bind "$WORK/ssh-${h.alias}.sock" "/run/sandbox/ssh-${h.alias}.sock")
  '') sshHosts}
  sleep 0.1

  # Add per-agent binds and SSH agent socket.
  ${lib.concatMapStringsSep "\n" (d: ''EXTRA_ARGS+=(--bind "$HOME/${d}" "$HOME/${d}")'') stateDirs}
  ${lib.concatMapStringsSep "\n" (f: ''EXTRA_ARGS+=(--bind "$HOME/${f}" "$HOME/${f}")'') stateFiles}
  ${lib.concatMapStringsSep "\n" (p: ''EXTRA_ARGS+=(--ro-bind-try "$HOME/${p}" "$HOME/${p}")'') roBinds}
  ${lib.concatMapStringsSep "\n" (a: ''EXTRA_ARGS+=(${a})'') extraBwrapArgs}

  if [ -n "''${SSH_AUTH_SOCK:-}" ] && [ -S "$SSH_AUTH_SOCK" ]; then
    EXTRA_ARGS+=(--bind "$SSH_AUTH_SOCK" /run/sandbox/ssh-agent --setenv SSH_AUTH_SOCK /run/sandbox/ssh-agent)
  fi

  PROXY_URL="http://nono:$TOKEN@127.0.0.1:8080"

  # 5. Run the sandboxed agent.
  ${pkgs.bubblewrap}/bin/bwrap \
    --unshare-all --die-with-parent $NEW_SESSION \
    --uid "$(id -u)" --gid "$(id -g)" \
    --setenv HTTP_PROXY "$PROXY_URL" \
    --setenv HTTPS_PROXY "$PROXY_URL" \
    --setenv http_proxy "$PROXY_URL" \
    --setenv https_proxy "$PROXY_URL" \
    --setenv NO_PROXY "localhost,127.0.0.1" \
    --setenv no_proxy "localhost,127.0.0.1" \
    --setenv SSL_CERT_FILE /run/sandbox/ca.pem \
    --setenv CURL_CA_BUNDLE /run/sandbox/ca.pem \
    --setenv NODE_EXTRA_CA_CERTS /run/sandbox/ca.pem \
    --setenv REQUESTS_CA_BUNDLE /run/sandbox/ca.pem \
    --proc /proc --dev /dev --tmpfs /tmp \
    --ro-bind /nix /nix \
    --symlink /run/current-system/sw/bin/sh /bin/sh \
    --symlink /run/current-system/sw/bin/env /usr/bin/env \
    --ro-bind /etc /etc --tmpfs /etc/ssh \
    --ro-bind-try /run/current-system /run/current-system \
    --tmpfs "$HOME" \
    --ro-bind-try "$HOME/.config/git/config" "$HOME/.config/git/config" \
    --ro-bind-try "$HOME/.config/git/ignore" "$HOME/.config/git/ignore" \
    --ro-bind-try "$HOME/.ssh/known_hosts" "$HOME/.ssh/known_hosts" \
    --ro-bind "$WORK/proxy.sock" /run/sandbox/proxy.sock \
    --ro-bind "$CA_BUNDLE" /run/sandbox/ca.pem \
    --bind "$PWD" "$PWD" --chdir "$PWD" \
    "''${EXTRA_ARGS[@]}" \
    -- ${sandboxInit} "$@"
''

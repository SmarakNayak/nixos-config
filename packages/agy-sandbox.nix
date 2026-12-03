{ pkgs, llmAgentPackages, ... }:

# Sandboxed Antigravity CLI (agy) using bubblewrap
#
# Combines two isolation layers:
#   1. Outer bwrap (filesystem): --tmpfs "$HOME" hides the rest of $HOME (SSH keys,
#      age keys, other repos, credentials) from the entire agy process — including
#      read_file, plugins, MCP servers, and any approved BypassSandbox commands.
#   2. Inner agy sbox (network + per-command): agy's built-in Linux sandbox runs
#      run_command in a nested namespace with no network by default, prompting per
#      command when network or host access is needed. Requires read_file(/nix) and
#      read_file(/run/current-system) in ~/.gemini/antigravity-cli/settings.json.
#
# --unshare-all        isolates all namespaces (pid, ipc, uts, mount, user, cgroup)
# --share-net          re-enables network so agy can reach Google's API
#                      (shell commands stay network-isolated inside agy's nested sbox)
# --new-session        prevents terminal injection attacks (TIOCSTI), but breaks terminal resize (SIGWINCH)
# Pass --secure to enable --new-session; omit for normal use with working resize
# --bind $XDG_RUNTIME_DIR/bus  D-Bus session socket for GNOME Keyring OAuth token persistence
# Pass --no-keyring to omit the D-Bus session socket (--keyring is accepted as a no-op)
# --uid/--gid          preserves real uid/gid inside the user namespace (default would be root)
# --proc/--dev         minimal proc and dev filesystems required for programs to run
# --tmpfs /tmp         fresh tmp to avoid leaks from other processes
# --ro-bind /nix       actual binaries and glibc/ld-linux live here
# --symlink /bin/sh    POSIX shell path expected by scripts and tools
# --symlink /usr/bin/env  env path expected by scripts
# --ro-bind /etc       ssl certs, dns, tls, /etc/profiles (--tmpfs /etc/ssh to remove SSH config with readonly perms)
# --ro-bind /run/current-system  symlinks to /nix/store binaries (needed for PATH)
# --tmpfs $HOME        blank home - hides ssh keys, dotfiles, shell history, credentials
# --bind ~/.gemini/antigravity-cli  punch through agy state, logs, settings, and brain/artifacts
# --ro-bind ~/.gemini/config        global agy skills, rules, and customizations
# --ro-bind ~/.config/git/config    git needs user identity
# --ro-bind ~/.config/git/ignore    global gitignore
# --ro-bind ~/.ssh/known_hosts      host key verification for SSH git remotes
# --bind $SSH_AUTH_SOCK             ssh agent socket (set by UWSM) for git push/pull over ssh urls
# --bind $PWD          read-write access to the project directory
pkgs.writeShellScriptBin "agy-sandbox" ''
  mkdir -p "$HOME/.gemini/antigravity-cli"

  KEYRING=1
  EXTRA_ARGS=()
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --secure)
        EXTRA_ARGS+=(--new-session)
        shift
        ;;
      --keyring)
        KEYRING=1
        shift
        ;;
      --no-keyring)
        KEYRING=0
        shift
        ;;
      *)
        break
        ;;
    esac
  done

  if [ "$KEYRING" = 1 ] && [ -n "''${XDG_RUNTIME_DIR:-}" ] && [ -S "$XDG_RUNTIME_DIR/bus" ]; then
    EXTRA_ARGS+=(--bind "$XDG_RUNTIME_DIR/bus" "$XDG_RUNTIME_DIR/bus")
  fi

  if [ -n "''${SSH_AUTH_SOCK:-}" ]; then
    EXTRA_ARGS+=(--bind-try "$SSH_AUTH_SOCK" "$SSH_AUTH_SOCK")
  fi

  # Bind the whole /etc directory (rather than individual files) so atomically
  # replaced files like /etc/resolv.conf stay live across Wi-Fi/VPN changes
  # instead of pinning stale inodes. Inside NixOS buildFHSEnv (e.g. Antigravity
  # IDE / VS Code), /etc is a tmpfs of symlinks into /.host-etc, so lift
  # /.host-etc directly into /etc to avoid dangling references in the sandbox.
  ETC_SRC=/etc
  if [ -d /.host-etc ]; then
    ETC_SRC=/.host-etc
  fi

  exec ${pkgs.bubblewrap}/bin/bwrap \
    --unshare-all --share-net \
    --uid "$(id -u)" --gid "$(id -g)" \
    --proc /proc --dev /dev --tmpfs /tmp \
    --ro-bind /nix /nix \
    --symlink /run/current-system/sw/bin/sh /bin/sh \
    --symlink /run/current-system/sw/bin/env /usr/bin/env \
    --ro-bind "$ETC_SRC" /etc --tmpfs /etc/ssh \
    --ro-bind-try /run/current-system /run/current-system \
    --tmpfs "$HOME" \
    --bind "$HOME/.gemini/antigravity-cli" "$HOME/.gemini/antigravity-cli" \
    --ro-bind-try "$HOME/.gemini/GEMINI.md" "$HOME/.gemini/GEMINI.md" \
    --ro-bind-try "$HOME/.gemini/config" "$HOME/.gemini/config" \
    --ro-bind-try "$HOME/.config/git/config" "$HOME/.config/git/config" \
    --ro-bind-try "$HOME/.config/git/ignore" "$HOME/.config/git/ignore" \
    --ro-bind-try "$HOME/.ssh/known_hosts" "$HOME/.ssh/known_hosts" \
    --bind "$PWD" "$PWD" --chdir "$PWD" \
    "''${EXTRA_ARGS[@]}" \
    -- ${llmAgentPackages.antigravity-cli}/bin/agy "$@"
''

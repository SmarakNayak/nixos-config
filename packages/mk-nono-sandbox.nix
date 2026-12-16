{ pkgs, lib, nono }:

# Native `nono run` sandbox builder (Option A — for side-by-side comparison
# against Bubblewrap + `nono proxy` in mk-sandbox.nix).
#
# Reuses the exact same `home/nono/*.json` network/credential profiles, swapping
# the approval backend to `nono`'s built-in interactive terminal prompt and
# using Landlock + namespaces (`ipc`, `uts`, `mounts`) instead of Bubblewrap.
#
# Tradeoff vs mk-sandbox.nix:
#   + Zero socat bridges, zero wofi webhook, built-in PTY approval prompts.
#   - Subtractive Landlock + no PID namespace.
#   - Uses `connect_port: [22]` (Landlock port filter) with `isolate.network: false`
#     because nono 0.83.0 cannot combine `isolate.network: true` with `connect_port`.
let
  mergeProfiles = files:
    let
      nets = map (f: (builtins.fromJSON (builtins.readFile f)).network or { }) files;
    in
    {
      allow_domain = lib.unique (lib.concatLists (map (n: n.allow_domain or [ ]) nets));
      custom_credentials = lib.foldl' (a: b: a // b) { } (map (n: n.custom_credentials or { }) nets);
    };
in
{
  name,
  command,
  nonoProfiles ? [ ../home/nono/base.json ../home/nono/gitlab.json ],
  stateDirs ? [ ],
  stateFiles ? [ ],
  roBinds ? [ ],
}:
let
  net = mergeProfiles nonoProfiles;

  profile = {
    groups.exclude = [
      "system_read_linux_core"
      "system_write_linux"
      "system_read_macos"
      "system_write_macos"
      "user_tools"
      "homebrew_linux"
      "homebrew_macos"
      "dangerous_commands"
      "dangerous_commands_linux"
      "dangerous_commands_macos"
    ];

    filesystem = {
      allow = [ "$WORKDIR" "/tmp" "/dev/pts" ] ++ map (d: "~/${d}") stateDirs;
      allow_file = [ "/dev/null" "/dev/zero" "/dev/tty" ] ++ map (f: "~/${f}") stateFiles;
      read = [ "/nix" "/etc" "/run/current-system" "/proc/self" ];
      read_file = [
        "/dev/random"
        "/dev/urandom"
        "/proc/cpuinfo"
        "/proc/meminfo"
        "~/.config/git/config"
        "~/.config/git/ignore"
        "~/.ssh/known_hosts"
        "~/.ssh/config"
      ] ++ map (p: "~/${p}") roBinds;
      unix_socket = [ "$XDG_RUNTIME_DIR/ssh-agent" ];
    };

    linux.isolate = {
      network = false;
      ipc = true;
      uts = true;
      mounts = true;
      extra_masks = [ "/etc/ssh" ];
    };

    network = {
      connect_port = [ 22 ];
      approval_backends.terminal = {
        type = "terminal";
        timeout_secs = 120;
      };
      approval_defaults.backend = "terminal";
      inherit (net) allow_domain custom_credentials;
    };
  };

  profileJson = pkgs.writeText "${name}-nono.json" (builtins.toJSON profile);
in
pkgs.writeShellScriptBin name ''
  set -euo pipefail

  ${lib.concatMapStringsSep "\n" (d: ''mkdir -p "$HOME/${d}"'') stateDirs}
  ${lib.concatMapStringsSep "\n" (f: ''touch "$HOME/${f}"'') stateFiles}

  NONO_ARGS=(--profile ${profileJson} --allow-http2)
  ${lib.concatStringsSep "\n" (lib.mapAttrsToList (credName: def:
    let secretPath = lib.removePrefix "file://" (def.credential_key or ""); in ''
      if [ -r ${lib.escapeShellArg secretPath} ]; then
        NONO_ARGS+=(--credential ${lib.escapeShellArg credName})
      fi
    ''
  ) net.custom_credentials)}

  exec ${nono}/bin/nono run "''${NONO_ARGS[@]}" \
    -- ${lib.concatMapStringsSep " " lib.escapeShellArg command} "$@"
''

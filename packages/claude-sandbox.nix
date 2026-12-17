{ pkgs, mkSandbox }:

# Sandboxed Claude Code (`claude-sandbox` and `claude-sandbox-creds`)
let
  # Sandbox-only settings: bypass-mode acceptance is only read from ~/.claude/settings.json.
  # Bound over the resolved store file since bwrap can't mount onto a symlink.
  sandboxSettings = pkgs.writeText "claude-sandbox-settings.json" (builtins.toJSON (
    builtins.fromJSON (builtins.readFile ../dotfiles/claude/settings.json)
    // { skipDangerousModePermissionPrompt = true; }
  ));
in
mkSandbox.mkPair {
  baseName = "claude";
  stateDirs = [ ".claude" ];
  stateFiles = [ ".claude.json" ];
  extraBwrapArgs = [
    ''--ro-bind ${sandboxSettings} "$(readlink -f "$HOME/.claude/settings.json")"''
  ];
  command = [ "${pkgs.claude-code}/bin/claude" "--dangerously-skip-permissions" ];
}

{ llmAgentPackages, mkSandbox }:

# Sandboxed OpenCode (`opencode-sandbox` and `opencode-sandbox-creds`)
mkSandbox.mkPair {
  baseName = "opencode";
  stateDirs = [ ".config/opencode" ".local/share/opencode" ];
  command = [ "${llmAgentPackages.opencode}/bin/opencode" ];
}

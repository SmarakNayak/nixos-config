{ llmAgentPackages, mkSandbox }:

# Sandboxed Pi coding agent (`pi-sandbox` and `pi-sandbox-creds`)
mkSandbox.mkPair {
  baseName = "pi";
  mkdirDirs = [ ".pi/agent" ];
  stateDirs = [ ".pi" ];
  command = [ "${llmAgentPackages.pi}/bin/pi" ];
}

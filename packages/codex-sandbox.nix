{ llmAgentPackages, mkSandbox }:

# Sandboxed OpenAI Codex CLI (`codex-sandbox` and `codex-sandbox-creds`)
mkSandbox.mkPair {
  baseName = "codex";
  stateDirs = [ ".codex" ];
  command = [
    "${llmAgentPackages.codex}/bin/codex"
    "--no-daemon"
    "--dangerously-bypass-approvals-and-sandbox"
  ];
}

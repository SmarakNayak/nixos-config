{ llmAgentPackages, mkSandbox }:

# Sandboxed Antigravity CLI (`agy-sandbox` and `agy-sandbox-creds`)
#
# Combines outer bwrap filesystem/network containment with agy's inner `sbox`
# per-command sandbox. Persist OAuth tokens in the CLI state directory
# without exposing the desktop session bus.
mkSandbox.mkPair {
  baseName = "agy";
  stateDirs = [ ".gemini/antigravity-cli" ];
  roBinds = [ ".gemini/GEMINI.md" ".gemini/config" ];
  extraBwrapArgs = [ "--setenv AGY_CLI_FORCE_FILE_TOKEN_STORAGE 1" ];
  command = [ "${llmAgentPackages.antigravity-cli}/bin/agy" ];
}

{ lib, ... }:

let
  # Static tokens: environment variable -> agent-prefixed agenix name.
  # Exported to antec-pc's agent-vault.nix as well as decrypted for nono.
  agentSecrets = {
    GITLAB_TOKEN = "agent-gitlab-token";
    CLOUDFLARE_API_TOKEN = "agent-cloudflare-token";
    POSTHOG_PERSONAL_API_KEY = "agent-posthog-token";
  };

  # Multi-line signing keys (PEM / service-account JSON) used by nono token
  # minters; decrypted to /run/agenix/ but kept out of agent-vault.env.
  agentKeyFiles = {
    smarak-agent-github-app = ../secrets/smarak-agent-github-app.age;
    agent-google-analytics-sa = ../secrets/agent-google-analytics-sa.json.age;
  };

  mkSecret = file: {
    inherit file;
    owner = "miltu";
    mode = "0400";
  };
in
{
  _module.args.agentSecrets = agentSecrets;

  age.secrets =
    lib.genAttrs (builtins.attrValues agentSecrets) (name: mkSecret (../secrets + "/${name}.age"))
    // lib.mapAttrs (_: mkSecret) agentKeyFiles;
}

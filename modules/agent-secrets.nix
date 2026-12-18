{ lib, ... }:

let
  # Environment variable -> agent-prefixed agenix name.
  agentSecrets = {
    GITLAB_TOKEN = "agent-gitlab-token";
    CLOUDFLARE_API_TOKEN = "agent-cloudflare-token";
    POSTHOG_PERSONAL_API_KEY = "agent-posthog-token";
  };
in
{
  _module.args.agentSecrets = agentSecrets;

  age.secrets = lib.genAttrs (builtins.attrValues agentSecrets) (name: {
    file = ../secrets + "/${name}.age";
    owner = "miltu";
    mode = "0400";
  });
}

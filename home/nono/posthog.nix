{ osConfig }:

let
  token = osConfig.age.secrets.agent-posthog-token.path;
in
{
  requiredFiles.posthog-api = token;
  network = {
    allow_domain = [ "us.posthog.com" ];
    custom_credentials.posthog-api = {
      upstream = "https://us.posthog.com";
      credential_key = "file://${token}";
      env_var = "POSTHOG_PERSONAL_API_KEY";
      phantom_format = "phx_{}";
      inject_header = "Authorization";
      credential_format = "Bearer {}";
      # Permissions are enforced by PostHog's own scoped token; nono only keeps
      # the real key out of the sandbox.
      endpoint_policy.default.decision = "allow";
    };
  };
}

{ osConfig, pkgs }:

let
  githubAppTokenMinter = import ../../packages/github-app-token-minter.nix { inherit pkgs; };
  githubKey = osConfig.age.secrets.smarak-agent-github-app.path;
in
{
  requiredFiles.github-api = githubKey;
  credential_capture.github = {
    command = [ "${githubAppTokenMinter}" githubKey ];
    timeout_secs = 20;
    cache_ttl_secs = 2700;
  };

  network = {
    allow_domain = [ "api.github.com" ];
    custom_credentials.github-api = {
      upstream = "https://api.github.com";
      credential_key = "cmd://github";
      env_var = "GITHUB_TOKEN";
      phantom_format = "ghs_{}";
      inject_header = "Authorization";
      credential_format = "Bearer {}";
      endpoint_policy = {
        default.decision = "deny";
        allow = [
          { method = "GET"; path = "/installation/repositories"; }
          { method = "GET"; path = "/repos/**"; }
          { method = "HEAD"; path = "/repos/**"; }
          { method = "GET"; path = "/search/**"; }
          { method = "GET"; path = "/rate_limit"; }
        ];
        approve = [
          { method = "POST"; path = "/repos/*/*/issues"; }
          { method = "POST"; path = "/repos/*/*/pulls"; }
          { method = "POST"; path = "/repos/*/*/actions/workflows/*/dispatches"; }
        ];
      };
    };
  };
}

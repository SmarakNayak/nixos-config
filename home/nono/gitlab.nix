{ osConfig }:

let
  token = osConfig.age.secrets.agent-gitlab-token.path;
in
{
  requiredFiles.gitlab-api = token;
  network = {
    allow_domain = [ "gitlab.com" ];
    custom_credentials.gitlab-api = {
      upstream = "https://gitlab.com";
      credential_key = "file://${token}";
      env_var = "GITLAB_TOKEN";
      phantom_format = "glpat-{}";
      inject_header = "PRIVATE-TOKEN";
      credential_format = "{}";
      endpoint_policy = {
        default.decision = "deny";
        allow = [
          { method = "GET"; path = "/api/v4/**"; }
          { method = "HEAD"; path = "/api/v4/**"; }
        ];
        approve = [
          { method = "POST"; path = "/api/v4/projects/*/issues"; }
          { method = "POST"; path = "/api/v4/projects/*/merge_requests"; }
        ];
        deny = [
          { method = "*"; path = "/api/v4/user/keys**"; }
          { method = "*"; path = "/api/v4/personal_access_tokens**"; }
          { method = "*"; path = "/api/v4/projects/*/access_tokens**"; }
          { method = "DELETE"; path = "/api/v4/projects/*"; }
        ];
      };
    };
  };
}

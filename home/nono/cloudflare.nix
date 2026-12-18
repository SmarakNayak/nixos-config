{ osConfig }:

let
  token = osConfig.age.secrets.agent-cloudflare-token.path;
in
{
  requiredFiles.cloudflare-api = token;
  network = {
    allow_domain = [ "api.cloudflare.com" ];
    custom_credentials.cloudflare-api = {
      upstream = "https://api.cloudflare.com";
      credential_key = "file://${token}";
      env_var = "CLOUDFLARE_API_TOKEN";
      phantom_format = "cf_{}";
      inject_header = "Authorization";
      credential_format = "Bearer {}";
      endpoint_policy = {
        default.decision = "deny";
        allow = [
          { method = "GET"; path = "/client/v4/**"; }
          { method = "HEAD"; path = "/client/v4/**"; }
        ];
        approve = [
          { method = "POST";  path = "/client/v4/zones/*/purge_cache"; }
          { method = "POST";  path = "/client/v4/zones/*/dns_records"; }
          { method = "POST";  path = "/client/v4/zones/*/dns_records/batch"; }
          { method = "PATCH"; path = "/client/v4/zones/*/dns_records/*"; }
          { method = "PUT";   path = "/client/v4/zones/*/dns_records/*"; }
          { method = "PATCH"; path = "/client/v4/zones/*/dns_settings"; }
          { method = "POST";  path = "/client/v4/zones/*/rulesets"; }
          { method = "POST";  path = "/client/v4/zones/*/rulesets/**"; }
          { method = "PUT";   path = "/client/v4/zones/*/rulesets/**"; }
          { method = "PATCH"; path = "/client/v4/zones/*/rulesets/**"; }
          { method = "POST";  path = "/client/v4/zones/*/pagerules"; }
          { method = "PUT";   path = "/client/v4/zones/*/pagerules/*"; }
          { method = "PATCH"; path = "/client/v4/zones/*/pagerules/*"; }
          { method = "POST";  path = "/client/v4/zones/*/healthchecks"; }
          { method = "PUT";   path = "/client/v4/zones/*/healthchecks/*"; }
          { method = "PATCH"; path = "/client/v4/zones/*/healthchecks/*"; }
          { method = "PUT";   path = "/client/v4/zones/*/bot_management"; }
          { method = "PUT";   path = "/client/v4/zones/*/custom_pages/*"; }
        ];
        deny = [
          { method = "*"; path = "/client/v4/user/tokens**"; }
          { method = "*"; path = "/client/v4/accounts/*/tokens**"; }
          { method = "DELETE"; path = "/client/v4/zones/*"; }
        ];
      };
    };
  };
}

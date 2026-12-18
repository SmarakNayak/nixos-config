{ osConfig, pkgs }:

let
  googleSaTokenMinter = import ../../packages/google-sa-token-minter.nix { inherit pkgs; };
  saKey = osConfig.age.secrets.agent-google-analytics-sa.path;

  mkRoute = upstream: {
    inherit upstream;
    credential_key = "cmd://google_analytics";
    env_var = "GOOGLE_ANALYTICS_TOKEN";
    phantom_format = "ya29.{}";
    inject_header = "Authorization";
    credential_format = "Bearer {}";
    # Token is strictly read-only at Google's layer (analytics.readonly scope +
    # Viewer role in GA4), so nono allows all requests without prompting.
    endpoint_policy.default.decision = "allow";
  };
in
{
  requiredFiles = {
    google-analytics-data = saKey;
    google-analytics-admin = saKey;
  };
  credential_capture.google_analytics = {
    command = [
      "${googleSaTokenMinter}"
      saKey
      "https://www.googleapis.com/auth/analytics.readonly"
    ];
    timeout_secs = 20;
    cache_ttl_secs = 2700;
  };

  network = {
    allow_domain = [
      "analyticsdata.googleapis.com"
      "analyticsadmin.googleapis.com"
    ];
    custom_credentials = {
      google-analytics-data = mkRoute "https://analyticsdata.googleapis.com";
      google-analytics-admin = mkRoute "https://analyticsadmin.googleapis.com";
    };
  };
}

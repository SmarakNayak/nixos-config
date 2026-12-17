{ pkgs }:

# Print one installation token for the caller to cache. The PEM stays on the host.
pkgs.writeShellScript "github-app-token-minter" ''
  set -euo pipefail
  key="''${1:?expected GitHub App PEM path}"
  app_id=3911988
  installation_id=136716951

  b64url() {
    ${pkgs.openssl}/bin/openssl base64 -A |
      ${pkgs.coreutils}/bin/tr '+/' '-_' |
      ${pkgs.coreutils}/bin/tr -d '='
  }

  now="$(${pkgs.coreutils}/bin/date +%s)"
  header="$(printf '%s' '{"alg":"RS256","typ":"JWT"}' | b64url)"
  payload="$(printf '{"iat":%s,"exp":%s,"iss":"%s"}' "$((now - 60))" "$((now + 540))" "$app_id" | b64url)"
  unsigned="$header.$payload"
  signature="$(printf '%s' "$unsigned" |
    ${pkgs.openssl}/bin/openssl dgst -sha256 -sign "$key" -binary | b64url)"

  # Feed the JWT through stdin to keep it out of curl's arguments.
  printf 'Authorization: Bearer %s.%s\n' "$unsigned" "$signature" |
    ${pkgs.curl}/bin/curl -q --fail --silent --show-error --max-time 15 \
      --request POST --header @- \
      --header "Accept: application/vnd.github+json" \
      --header "X-GitHub-Api-Version: 2026-03-10" \
      "https://api.github.com/app/installations/$installation_id/access_tokens" |
    ${pkgs.jq}/bin/jq -er '.token | select(type == "string" and length > 0)'
''

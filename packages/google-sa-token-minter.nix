{ pkgs }:

# Mint one short-lived OAuth2 access token from a Google Cloud Service Account
# JSON key file. The JSON key stays on the host; nono caches the printed token.
pkgs.writeShellScript "google-sa-token-minter" ''
  set -euo pipefail
  sa_json="''${1:?expected Service Account JSON path}"
  scope="''${2:?expected OAuth2 scope}"

  client_email="$(${pkgs.jq}/bin/jq -er '.client_email' "$sa_json")"
  token_uri="$(${pkgs.jq}/bin/jq -er '.token_uri // "https://oauth2.googleapis.com/token"' "$sa_json")"

  umask 077
  key_file="$(${pkgs.coreutils}/bin/mktemp)"
  trap '${pkgs.coreutils}/bin/rm -f "$key_file"' EXIT
  ${pkgs.jq}/bin/jq -er '.private_key' "$sa_json" > "$key_file"

  b64url() {
    ${pkgs.openssl}/bin/openssl base64 -A |
      ${pkgs.coreutils}/bin/tr '+/' '-_' |
      ${pkgs.coreutils}/bin/tr -d '='
  }

  now="$(${pkgs.coreutils}/bin/date +%s)"
  header="$(printf '%s' '{"alg":"RS256","typ":"JWT"}' | b64url)"
  payload="$(${pkgs.jq}/bin/jq -cn \
    --arg iss "$client_email" \
    --arg scope "$scope" \
    --arg aud "$token_uri" \
    --argjson iat "$((now - 60))" \
    --argjson exp "$((now + 3300))" \
    '{iss: $iss, scope: $scope, aud: $aud, iat: $iat, exp: $exp}' | b64url)"
  unsigned="$header.$payload"
  signature="$(printf '%s' "$unsigned" |
    ${pkgs.openssl}/bin/openssl dgst -sha256 -sign "$key_file" -binary | b64url)"

  # Pass the signed JWT via stdin so it never appears in curl's arguments.
  printf 'grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=%s.%s' \
    "$unsigned" "$signature" |
    ${pkgs.curl}/bin/curl -q --fail --silent --show-error --max-time 15 \
      --request POST \
      --header "Content-Type: application/x-www-form-urlencoded" \
      --data-binary @- \
      "$token_uri" |
    ${pkgs.jq}/bin/jq -er '.access_token | select(type == "string" and length > 0)'
''

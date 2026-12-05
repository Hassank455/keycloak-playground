#!/usr/bin/env bash
# =============================================================================
# Logout ends the Keycloak SESSION. What happens to the tokens issued before?
#   - refresh token: dead (session is gone)
#   - introspection (online check): active=false
#   - offline signature check: STILL VALID until exp  <-- the key lesson
# =============================================================================
set -euo pipefail
DIR="$(dirname "$0")"
source "$DIR/lib.sh"

echo "== Logout =="
curl -s -o /dev/null -w "POST $OIDC/logout -> HTTP %{http_code} (204 = done)\n" -X POST "$OIDC/logout" \
  -d client_id="$PUBLIC_CLIENT" \
  -d refresh_token="$(load_token refresh_token)"
echo

echo "== 1) Refresh after logout =="
curl -s -X POST "$OIDC/token" -d grant_type=refresh_token -d client_id="$PUBLIC_CLIENT" \
  -d refresh_token="$(load_token refresh_token)" | jq -c '{error, error_description}'
echo

echo "== 2) Online check (introspection) after logout =="
"$DIR/08-introspect.sh" | tail -n +2 | jq -c '{active}'
echo

echo "== 3) Offline check (signature) after logout =="
"$DIR/04-verify-signature.sh" | grep -E "Signature|exp :"
echo
echo "The access token still verifies offline. That's why access tokens are short (5 min by default)."

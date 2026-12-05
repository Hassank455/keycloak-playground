#!/usr/bin/env bash
# =============================================================================
# Password grant (a.k.a. "Direct Access Grant", "Resource Owner Password Credentials").
# The app sends the user's username + password straight to Keycloak.
#
#   ./02-password-grant.sh              # hassan / hassan
#   ./02-password-grant.sh sara sara
#
# ⚠️ Learning only. In real apps the user types the password on Keycloak's own page
#    (Authorization Code flow, stage 5), so your app never sees it. OAuth 2.1 removes this grant.
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib.sh"

USERNAME="${1:-hassan}"
PASSWORD="${2:-$USERNAME}"

echo "POST $OIDC/token  (grant_type=password, client_id=$PUBLIC_CLIENT, username=$USERNAME)"
RESPONSE=$(curl -s -X POST "$OIDC/token" \
  -d grant_type=password \
  -d client_id="$PUBLIC_CLIENT" \
  -d username="$USERNAME" \
  -d password="$PASSWORD" \
  -d scope=openid)        # "openid" = also give me an id_token (that's what makes it OpenID Connect)

if echo "$RESPONSE" | jq -e '.error' > /dev/null; then
  echo "$RESPONSE" | jq .; exit 1
fi

echo
echo "== The token response (tokens shortened) =="
echo "$RESPONSE" | jq '{
  access_token:  (.access_token[0:25] + "..."),
  id_token:      (.id_token[0:25] + "..."),
  refresh_token: (.refresh_token[0:25] + "..."),
  token_type,            # "Bearer": send it as  Authorization: Bearer <access_token>
  expires_in,            # access token lifetime in seconds
  refresh_expires_in,    # refresh token lifetime in seconds
  scope,
  session_state          # id of the Keycloak session (SSO session)
}'

save_token access_token  "$(echo "$RESPONSE" | jq -r .access_token)"
save_token id_token      "$(echo "$RESPONSE" | jq -r .id_token)"
save_token refresh_token "$(echo "$RESPONSE" | jq -r .refresh_token)"
echo
echo "Saved in .tokens/. Next: ./03-anatomy.sh"

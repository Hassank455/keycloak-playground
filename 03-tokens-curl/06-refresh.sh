#!/usr/bin/env bash
# =============================================================================
# Refresh grant: trade the refresh token for a NEW access token, without the password.
# Apps do this in the background when the access token is about to expire.
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib.sh"

OLD_ACCESS=$(load_token access_token)
REFRESH=$(load_token refresh_token)

echo "Old access token: $(time_left "$(jwt_payload "$OLD_ACCESS" | jq .exp)")"
RESPONSE=$(curl -s -X POST "$OIDC/token" \
  -d grant_type=refresh_token \
  -d client_id="$PUBLIC_CLIENT" \
  -d refresh_token="$REFRESH")
# (a confidential client would also send its client_secret here)

if echo "$RESPONSE" | jq -e '.error' > /dev/null; then
  echo "$RESPONSE" | jq .; exit 1
fi

NEW_ACCESS=$(echo "$RESPONSE" | jq -r .access_token)
save_token access_token  "$NEW_ACCESS"
save_token refresh_token "$(echo "$RESPONSE" | jq -r .refresh_token)"

echo "New access token: $(time_left "$(jwt_payload "$NEW_ACCESS" | jq .exp)")"
echo "Same session?     old sid=$(jwt_payload "$OLD_ACCESS" | jq -r .sid | cut -c1-8)  new sid=$(jwt_payload "$NEW_ACCESS" | jq -r .sid | cut -c1-8)"
echo "Same token?       $([ "$OLD_ACCESS" = "$NEW_ACCESS" ] && echo yes || echo 'no, a brand new one')"
echo
echo "Roles are read again at refresh time: change a user's roles, refresh, and the new token shows it."

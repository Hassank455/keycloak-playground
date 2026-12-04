#!/usr/bin/env bash
# =============================================================================
# Log in as a user and print what Keycloak put inside the access token.
# This is how you CHECK that the roles, groups and mappers you configured work.
#
#   ./scripts/get-token.sh                 # user "hassan"
#   ./scripts/get-token.sh sara sara
#   ./scripts/get-token.sh hassan hassan "phone loyalty"   # also request optional scopes
#
# Uses the "password" grant on the "test-cli" client: fine for learning,
# never for real apps (stage 3 and stage 5 explain why).
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib.sh"

USERNAME="${1:-hassan}"
PASSWORD="${2:-$USERNAME}"
EXTRA_SCOPE="${3:-}"

RESPONSE=$(curl -s -X POST "$KC/realms/$REALM/protocol/openid-connect/token" \
  -d grant_type=password -d client_id=test-cli \
  -d username="$USERNAME" -d password="$PASSWORD" \
  -d scope="openid $EXTRA_SCOPE")

if [ "$(echo "$RESPONSE" | jq -r '.error // empty')" != "" ]; then
  echo "Login failed:"; echo "$RESPONSE" | jq .; exit 1
fi

ACCESS_TOKEN=$(echo "$RESPONSE" | jq -r .access_token)

echo "== Access token for '$USERNAME' (only the interesting claims) =="
jwt_payload "$ACCESS_TOKEN" | jq '{
  iss,                 # which realm issued the token
  aud,                 # who the token is for (added by the audience mapper)
  azp,                 # which client asked for it
  preferred_username,
  email,
  phone_number,        # only with scope "phone"   (built-in client scope)
  loyalty_level,       # only with scope "loyalty" (our client scope)
  groups,              # added by the group membership mapper
  realm_access,        # realm roles
  resource_access,     # client roles, per client
  scope
}' 2>/dev/null || jwt_payload "$ACCESS_TOKEN" | jq '{iss, aud, azp, preferred_username, email, phone_number, loyalty_level, groups, realm_access, resource_access, scope}'

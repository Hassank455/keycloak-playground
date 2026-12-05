#!/usr/bin/env bash
# =============================================================================
# Token introspection = ONLINE validation. A confidential client (the API) asks
# Keycloak: "is this token still active?" Keycloak checks its signature, expiry AND the session.
#
#   ./08-introspect.sh               # the user's access token
#   ./08-introspect.sh refresh_token # works for refresh tokens too
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib.sh"

WHICH="${1:-access_token}"
TOKEN=$(load_token "$WHICH")

echo "POST $OIDC/token/introspect  (as $API_CLIENT, token=$WHICH)"
curl -s -X POST "$OIDC/token/introspect" \
  -u "$API_CLIENT:$API_SECRET" \
  -d token="$TOKEN" | jq '{active, typ, username, client_id, exp, scope, realm_access}'

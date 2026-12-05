#!/usr/bin/env bash
# =============================================================================
# UserInfo endpoint: "who owns this access token?" Keycloak answers with the user's claims.
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ACCESS=$(load_token access_token)
echo "GET $OIDC/userinfo  (Authorization: Bearer <access_token>)"
curl -s "$OIDC/userinfo" -H "Authorization: Bearer $ACCESS" | jq .

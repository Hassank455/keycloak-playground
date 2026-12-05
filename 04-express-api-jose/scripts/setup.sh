#!/usr/bin/env bash
# =============================================================================
# One-time setup for stage 4 (README "Setup" shows the same in the console).
#
# Problem: a client_credentials token from shop-api has  "aud": "account",
# so our API rejects it (aud must contain shop-api).
# Fix: add an Audience mapper to shop-api itself, so its service-account tokens
# say  "aud": ["shop-api", "account"].
# =============================================================================
set -euo pipefail
KC="${KC:-http://localhost:8080}"
REALM="${REALM:-shop}"

TOKEN=$(curl -sf -X POST "$KC/realms/master/protocol/openid-connect/token" \
  -d grant_type=password -d client_id=admin-cli \
  -d username="${KC_ADMIN_USER:-admin}" -d password="${KC_ADMIN_PASSWORD:-admin}" | jq -r .access_token)
api() { curl -sf -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' "$@"; }

CID=$(api "$KC/admin/realms/$REALM/clients?clientId=shop-api" | jq -r '.[0].id')

if api "$KC/admin/realms/$REALM/clients/$CID/protocol-mappers/models" | jq -e '.[] | select(.name=="audience shop-api")' > /dev/null; then
  echo "Mapper already exists, nothing to do."
  exit 0
fi

api -X POST "$KC/admin/realms/$REALM/clients/$CID/protocol-mappers/models" -d '{
  "name": "audience shop-api",
  "protocol": "openid-connect",
  "protocolMapper": "oidc-audience-mapper",
  "config": {
    "included.client.audience": "shop-api",
    "access.token.claim": "true",
    "id.token.claim": "false",
    "introspection.token.claim": "true"
  }
}'
echo "Added audience mapper to shop-api. Service-account tokens now include aud=shop-api."

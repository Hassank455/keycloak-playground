#!/usr/bin/env bash
# =============================================================================
# Create the reference "shop" realm (what README.md walks you through by hand),
# using the Admin REST API. Use it to compare with what you built, or to skip ahead.
#
#   ./scripts/import-solution.sh          # fails if "shop" already exists
#   ./scripts/import-solution.sh --reset  # deletes "shop" first
#
# Every click in the Admin Console is an HTTP call to this same API.
# Open your browser's Network tab while using the console to see them.
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh

TOKEN=$(admin_token)
api() { curl -sf -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' "$@"; }

if [ "${1:-}" = "--reset" ]; then
  echo "Deleting realm '$REALM' (if it exists)..."
  curl -s -o /dev/null -X DELETE -H "Authorization: Bearer $TOKEN" "$KC/admin/realms/$REALM" || true
fi

# 1) The realm itself: roles, groups, users and clients, from one JSON file
echo "1) Creating realm '$REALM' from solution/shop-realm.json"
api -X POST "$KC/admin/realms" --data-binary @solution/shop-realm.json

# 2) Declare two custom attributes in the User Profile.
#    Since Keycloak 24, attributes that are not declared here cannot be edited in the console.
#    - phoneNumber : the name Keycloak's built-in "phone" scope reads (standard OIDC claim "phone_number")
#    - loyaltyLevel: our own attribute, exposed by our own "loyalty" scope (step 3)
echo "2) Adding 'phoneNumber' and 'loyaltyLevel' to the User Profile"
PROFILE=$(api "$KC/admin/realms/$REALM/users/profile")
PROFILE=$(echo "$PROFILE" | jq '.attributes += [
  { "name": "phoneNumber", "displayName": "Phone number",
    "permissions": { "view": ["admin", "user"], "edit": ["admin", "user"] },
    "validations": { "length": { "max": 30 } }, "multivalued": false },
  { "name": "loyaltyLevel", "displayName": "Loyalty level",
    "permissions": { "view": ["admin", "user"], "edit": ["admin"] },
    "validations": { "options": { "options": ["bronze", "silver", "gold"] } }, "multivalued": false }
]')
api -X PUT "$KC/admin/realms/$REALM/users/profile" -d "$PROFILE" > /dev/null

# Give hassan values for both (users were created in step 1, before the attributes existed)
HASSAN_ID=$(api "$KC/admin/realms/$REALM/users?username=hassan&exact=true" | jq -r '.[0].id')
api -X PUT "$KC/admin/realms/$REALM/users/$HASSAN_ID" \
  -d "$(api "$KC/admin/realms/$REALM/users/$HASSAN_ID" | jq '.attributes.phoneNumber = ["+970599000000"] | .attributes.loyaltyLevel = ["gold"]')"

# 3) Our own client scope "loyalty" with a mapper: user attribute loyaltyLevel -> claim loyalty_level
echo "3) Creating the 'loyalty' client scope"
api -X POST "$KC/admin/realms/$REALM/client-scopes" -d '{
  "name": "loyalty",
  "description": "Adds the loyalty level of the user to tokens",
  "protocol": "openid-connect",
  "attributes": { "include.in.token.scope": "true", "display.on.consent.screen": "true" },
  "protocolMappers": [{
    "name": "loyalty level",
    "protocol": "openid-connect",
    "protocolMapper": "oidc-usermodel-attribute-mapper",
    "config": {
      "user.attribute": "loyaltyLevel", "claim.name": "loyalty_level", "jsonType.label": "String",
      "access.token.claim": "true", "id.token.claim": "true",
      "userinfo.token.claim": "true", "introspection.token.claim": "true"
    }
  }]
}'
SCOPE_ID=$(api "$KC/admin/realms/$REALM/client-scopes" | jq -r '.[] | select(.name=="loyalty") | .id')

# 4) Attach it to test-cli as an OPTIONAL scope: only added when the app asks for scope=loyalty.
#    (The built-in "phone" scope is already optional on every new client.)
echo "4) Attaching 'loyalty' to test-cli as an optional scope"
CLIENT_ID=$(api "$KC/admin/realms/$REALM/clients?clientId=test-cli" | jq -r '.[0].id')
api -X PUT "$KC/admin/realms/$REALM/clients/$CLIENT_ID/optional-client-scopes/$SCOPE_ID"

echo
echo "Done. Try:  ./scripts/get-token.sh hassan hassan \"phone loyalty\""

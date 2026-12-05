#!/usr/bin/env bash
# =============================================================================
# One-time setup for this stage (README "Setup" explains how to do it in the console).
# Turns on "Service accounts" for shop-api so it can use the client_credentials grant,
# and gives its service account the client role orders-read.
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib.sh"

TOKEN=$(admin_token)
api() { curl -sf -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' "$@"; }

CID=$(api "$KC/admin/realms/$REALM/clients?clientId=$API_CLIENT" | jq -r '.[0].id')
[ "$CID" != "null" ] || { echo "Client $API_CLIENT not found in realm $REALM. Finish stage 2 first."; exit 1; }

echo "1) Enabling service accounts on $API_CLIENT"
api -X PUT "$KC/admin/realms/$REALM/clients/$CID" \
  -d "$(api "$KC/admin/realms/$REALM/clients/$CID" | jq '.serviceAccountsEnabled = true')"

echo "2) Giving its service account the client role orders-read"
SA_ID=$(api "$KC/admin/realms/$REALM/clients/$CID/service-account-user" | jq -r .id)
ROLE=$(api "$KC/admin/realms/$REALM/clients/$CID/roles/orders-read")
api -X POST "$KC/admin/realms/$REALM/users/$SA_ID/role-mappings/clients/$CID" -d "[$ROLE]"

echo "3) Your client secret (Clients -> $API_CLIENT -> Credentials):"
api "$KC/admin/realms/$REALM/clients/$CID/client-secret" | jq -r .value
echo "   If it is not 'shop-api-secret', run:  export API_SECRET=<that value>"

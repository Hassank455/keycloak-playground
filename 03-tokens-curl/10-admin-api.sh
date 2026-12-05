#!/usr/bin/env bash
# =============================================================================
# The Admin REST API: everything the Admin Console does, from code.
# Here: list users, create one, put it in a group, read it back, delete it.
# Docs: https://www.keycloak.org/docs-api/latest/rest-api/
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib.sh"

# 1) Admin token: the master-realm admin, through the built-in admin-cli client
TOKEN=$(admin_token)
api() { curl -s -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' "$@"; }
BASE="$KC/admin/realms/$REALM"

echo "== GET $BASE/users =="
api "$BASE/users" | jq -r '.[] | "  \(.username)\t\(.email // "-")"'
echo

echo "== POST $BASE/users  (create 'newbie') =="
api -o /dev/null -w "  HTTP %{http_code}  (201 created, 409 already exists)\n" -X POST "$BASE/users" -d '{
  "username": "newbie", "email": "newbie@example.com", "firstName": "New", "lastName": "User",
  "enabled": true, "emailVerified": true,
  "credentials": [{ "type": "password", "value": "newbie", "temporary": false }]
}'
USER_ID=$(api "$BASE/users?username=newbie&exact=true" | jq -r '.[0].id')
echo "  id = $USER_ID"
echo

echo "== PUT $BASE/users/{id}/groups/{groupId}  (join support-team) =="
GROUP_ID=$(api "$BASE/groups?search=support-team" | jq -r '.[] | select(.name=="support-team") | .id')
api -o /dev/null -w "  HTTP %{http_code}\n" -X PUT "$BASE/users/$USER_ID/groups/$GROUP_ID"
echo

echo "== Log in as newbie: the group role is in the token =="
curl -s -X POST "$OIDC/token" -d grant_type=password -d client_id="$PUBLIC_CLIENT" \
  -d username=newbie -d password=newbie | jq -r .access_token | cut -d. -f2 \
  | { read -r p; b64url_decode "$p"; } | jq -c '{preferred_username, groups, client_roles: .resource_access["shop-api"].roles}'
echo

echo "== DELETE $BASE/users/{id} =="
api -o /dev/null -w "  HTTP %{http_code}  (204 deleted)\n" -X DELETE "$BASE/users/$USER_ID"

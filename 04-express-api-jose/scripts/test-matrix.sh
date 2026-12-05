#!/usr/bin/env bash
# =============================================================================
# Call every route as every user and print the HTTP status codes as a table.
#   ./scripts/test-matrix.sh
# Needs: the API running (npm start), curl, jq.
# =============================================================================
set -uo pipefail
API="${API:-http://localhost:4000}"
KC="${KC:-http://localhost:8080}"
REALM="${REALM:-shop}"
API_SECRET="${API_SECRET:-shop-api-secret}"
TOKEN_URL="$KC/realms/$REALM/protocol/openid-connect/token"

user_token()    { curl -s -X POST "$TOKEN_URL" -d grant_type=password -d client_id=test-cli -d username="$1" -d password="$1" | jq -r .access_token; }
service_token() { curl -s -X POST "$TOKEN_URL" -d grant_type=client_credentials -d client_id=shop-api -d client_secret="$API_SECRET" | jq -r .access_token; }

# Plain variables instead of an associative array, so it also runs on macOS's bash 3.2
T_none=""
T_hassan=$(user_token hassan); T_sara=$(user_token sara); T_lina=$(user_token lina); T_boss=$(user_token boss)
T_service=$(service_token)

ROUTES=("GET /health" "GET /me" "GET /orders/mine" "GET /orders" "POST /orders" "GET /admin/stats")
COLS=(none hassan sara lina boss service)

printf "%-18s" "route"; for c in "${COLS[@]}"; do printf "%-9s" "$c"; done; echo
for r in "${ROUTES[@]}"; do
  read -r method path <<< "$r"
  printf "%-18s" "$r"
  for c in "${COLS[@]}"; do
    var="T_$c"; tok="${!var}"
    if [ -n "$tok" ]; then
      code=$(curl -s -o /dev/null -w "%{http_code}" -X "$method" "$API$path" -H "Authorization: Bearer $tok" -H 'Content-Type: application/json' -d '{"item":"Keyboard"}')
    else
      code=$(curl -s -o /dev/null -w "%{http_code}" -X "$method" "$API$path" -H 'Content-Type: application/json' -d '{"item":"Keyboard"}')
    fi
    printf "%-9s" "$code"
  done
  echo
done

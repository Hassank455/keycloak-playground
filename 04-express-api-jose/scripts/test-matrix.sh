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

declare -A TOKENS
for u in hassan sara lina boss; do TOKENS[$u]=$(user_token "$u"); done
TOKENS[service]=$(service_token)
TOKENS[none]=""

ROUTES=("GET /health" "GET /me" "GET /orders/mine" "GET /orders" "POST /orders" "GET /admin/stats")
COLS=(none hassan sara lina boss service)

printf "%-18s" "route"; for c in "${COLS[@]}"; do printf "%-9s" "$c"; done; echo
for r in "${ROUTES[@]}"; do
  read -r method path <<< "$r"
  printf "%-18s" "$r"
  for c in "${COLS[@]}"; do
    auth=(); [ -n "${TOKENS[$c]}" ] && auth=(-H "Authorization: Bearer ${TOKENS[$c]}")
    code=$(curl -s -o /dev/null -w "%{http_code}" -X "$method" "$API$path" "${auth[@]}" -H 'Content-Type: application/json' -d '{"item":"Keyboard"}')
    printf "%-9s" "$code"
  done
  echo
done

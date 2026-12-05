#!/usr/bin/env bash
# =============================================================================
# Send broken tokens to the API and read WHY each one is rejected.
#   ./scripts/bad-tokens.sh
# =============================================================================
set -uo pipefail
API="${API:-http://localhost:4000}"
KC="${KC:-http://localhost:8080}"
REALM="${REALM:-shop}"
OIDC="$KC/realms/$REALM/protocol/openid-connect"

call() { echo "• $1"; curl -s "$API/me" "${@:2}" | jq -c .; echo; }

RESP=$(curl -s -X POST "$OIDC/token" -d grant_type=password -d client_id=test-cli -d username=hassan -d password=hassan -d scope=openid)
ACCESS=$(echo "$RESP" | jq -r .access_token)
ID=$(echo "$RESP" | jq -r .id_token)
REFRESH=$(echo "$RESP" | jq -r .refresh_token)

# change one character in the middle of the payload
H=$(echo -n "$ACCESS" | cut -d. -f1); P=$(echo -n "$ACCESS" | cut -d. -f2); S=$(echo -n "$ACCESS" | cut -d. -f3)
TAMPERED="$H.${P:0:20}$( [ "${P:20:1}" = A ] && echo B || echo A )${P:21}.$S"

call "no header"
call "wrong scheme"            -H "Authorization: Basic abc"
call "garbage"                 -H "Authorization: Bearer hello"
call "tampered payload"        -H "Authorization: Bearer $TAMPERED"
call "ID token (aud=test-cli)" -H "Authorization: Bearer $ID"
call "refresh token (HS512)"   -H "Authorization: Bearer $REFRESH"
call "valid access token"      -H "Authorization: Bearer $ACCESS"

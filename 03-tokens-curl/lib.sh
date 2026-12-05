#!/usr/bin/env bash
# =============================================================================
# Shared settings and helpers for every script in this stage. Sourced, not run.
# Needs: curl, jq, openssl (for 04-verify-signature.sh)
# =============================================================================

KC="${KC:-http://localhost:8080}"         # Keycloak from stage 1
REALM="${REALM:-shop}"                    # realm built in stage 2
OIDC="$KC/realms/$REALM/protocol/openid-connect"

# Clients from stage 2
PUBLIC_CLIENT="test-cli"                  # public client, password grant enabled
API_CLIENT="shop-api"                     # confidential client
API_SECRET="${API_SECRET:-shop-api-secret}"   # copy it from Clients -> shop-api -> Credentials

KC_ADMIN_USER="${KC_ADMIN_USER:-admin}"
KC_ADMIN_PASSWORD="${KC_ADMIN_PASSWORD:-admin}"

# Tokens are saved here between scripts (git-ignored)
TOKENS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/.tokens"
mkdir -p "$TOKENS_DIR"

save_token() { echo -n "$2" > "$TOKENS_DIR/$1"; }          # save_token access_token "<jwt>"
load_token() {                                              # load_token access_token
  [ -s "$TOKENS_DIR/$1" ] || { echo "No $1 saved yet. Run ./02-password-grant.sh first." >&2; exit 1; }
  cat "$TOKENS_DIR/$1"
}

# base64url -> plain text. JWT parts use base64url: '-' and '_' instead of '+' and '/', no '=' padding.
b64url_decode() {
  local s
  s=$(echo -n "$1" | tr '_-' '/+')
  case $(( ${#s} % 4 )) in 2) s="$s==" ;; 3) s="$s=" ;; esac
  echo -n "$s" | base64 -d 2>/dev/null
}

jwt_header()  { b64url_decode "$(echo -n "$1" | cut -d. -f1)"; }
jwt_payload() { b64url_decode "$(echo -n "$1" | cut -d. -f2)"; }

# Pretty "in 4m 59s" / "expired 2m ago" from an exp timestamp
time_left() {
  local now diff
  now=$(date +%s); diff=$(( $1 - now ))
  if [ $diff -ge 0 ]; then echo "expires in $((diff/60))m $((diff%60))s"; else diff=$(( -diff )); echo "EXPIRED $((diff/60))m $((diff%60))s ago"; fi
}

admin_token() {
  curl -sf -X POST "$KC/realms/master/protocol/openid-connect/token" \
    -d grant_type=password -d client_id=admin-cli \
    -d username="$KC_ADMIN_USER" -d password="$KC_ADMIN_PASSWORD" | jq -r .access_token
}

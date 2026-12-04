#!/usr/bin/env bash
# =============================================================================
# Shared helpers for the stage 2 scripts. Sourced, not run directly.
# =============================================================================

# Keycloak from stage 1. Override with:  KC=http://localhost:8080 ./scripts/xxx.sh
KC="${KC:-http://localhost:8080}"
REALM="${REALM:-shop}"

# Same admin as in stage 1 (.env). Override with KC_ADMIN_USER / KC_ADMIN_PASSWORD.
KC_ADMIN_USER="${KC_ADMIN_USER:-admin}"
KC_ADMIN_PASSWORD="${KC_ADMIN_PASSWORD:-admin}"

# Get an access token for the Admin REST API.
# The admin lives in the "master" realm and logs in through the built-in "admin-cli" client.
admin_token() {
  curl -sf -X POST "$KC/realms/master/protocol/openid-connect/token" \
    -d grant_type=password -d client_id=admin-cli \
    -d username="$KC_ADMIN_USER" -d password="$KC_ADMIN_PASSWORD" | jq -r .access_token
}

# Decode the payload (middle part) of a JWT without any library.
# A JWT is three base64url parts joined by dots: header.payload.signature
jwt_payload() {
  local p
  p=$(echo -n "$1" | cut -d. -f2 | tr '_-' '/+')
  case $(( ${#p} % 4 )) in 2) p="$p==" ;; 3) p="$p=" ;; esac
  echo "$p" | base64 -d 2>/dev/null
}

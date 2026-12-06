#!/usr/bin/env bash
# =============================================================================
# Creates the two web-app clients for stage 5 through the Admin REST API.
# The README "Setup in the console" section shows the same thing by hand.
#
#   shop-web    -> http://localhost:3001   secret: shop-web-secret
#   shop-admin  -> http://localhost:3002   secret: shop-admin-secret
#
# Both are CONFIDENTIAL clients (they have a backend that can keep a secret)
# with ONLY the Standard flow (Authorization Code) enabled, PKCE S256 required,
# and a back-channel logout URL.
#
# Safe to run again: an existing client is updated, not duplicated.
#
# APP_HOST: the host Keycloak uses to call our apps for back-channel logout.
#   Keycloak in Docker (stage 1)  -> host.docker.internal  (default)
#   Keycloak running on your host -> APP_HOST=localhost ./scripts/setup.sh
# =============================================================================
set -euo pipefail
KC="${KC:-http://localhost:8080}"
REALM="${REALM:-shop}"
APP_HOST="${APP_HOST:-host.docker.internal}"

TOKEN=$(curl -sf -X POST "$KC/realms/master/protocol/openid-connect/token" \
  -d grant_type=password -d client_id=admin-cli \
  -d username="${KC_ADMIN_USER:-admin}" -d password="${KC_ADMIN_PASSWORD:-admin}" | jq -r .access_token)
api() { curl -sf -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' "$@"; }

# create_client <clientId> <port> <secret> <display name>
create_client() {
  local id="$1" port="$2" secret="$3" name="$4"
  local url="http://localhost:$port"

  local body
  body=$(jq -n --arg id "$id" --arg name "$name" --arg url "$url" --arg secret "$secret" \
               --arg bcl "http://$APP_HOST:$port/backchannel-logout" '{
    clientId: $id,
    name: $name,
    enabled: true,
    protocol: "openid-connect",
    publicClient: false,                 # confidential: has a secret
    secret: $secret,
    standardFlowEnabled: true,           # Authorization Code flow  <- the only one we need
    implicitFlowEnabled: false,          # legacy, never use
    directAccessGrantsEnabled: false,    # no password grant for a real web app
    serviceAccountsEnabled: false,
    rootUrl: $url,
    baseUrl: "/",
    redirectUris: [($url + "/callback")],  # exact callback, no wildcards
    webOrigins: [$url],
    frontchannelLogout: false,
    attributes: {
      "pkce.code.challenge.method": "S256",              # Keycloak REJECTS a login without PKCE
      "post.logout.redirect.uris": ($url + "/"),         # where Keycloak may send the user after logout
      "backchannel.logout.url": $bcl,                    # Keycloak POSTs a logout_token here
      "backchannel.logout.session.required": "true"      # put "sid" in the logout_token
    }
  }')   # (jq allows # comments, so the notes above are fine)

  local existing
  existing=$(api "$KC/admin/realms/$REALM/clients?clientId=$id" | jq -r '.[0].id // empty')
  if [ -n "$existing" ]; then
    api -X PUT "$KC/admin/realms/$REALM/clients/$existing" -d "$body" > /dev/null
    echo "Updated client $id"
  else
    api -X POST "$KC/admin/realms/$REALM/clients" -d "$body" > /dev/null
    existing=$(api "$KC/admin/realms/$REALM/clients?clientId=$id" | jq -r '.[0].id')
    echo "Created client $id"
  fi

  # Audience mapper: the access token this app gets must be accepted by the
  # stage 4 API, which checks  aud contains "shop-api".
  if ! api "$KC/admin/realms/$REALM/clients/$existing/protocol-mappers/models" \
       | jq -e '.[] | select(.name=="audience shop-api")' > /dev/null; then
    api -X POST "$KC/admin/realms/$REALM/clients/$existing/protocol-mappers/models" -d '{
      "name": "audience shop-api",
      "protocol": "openid-connect",
      "protocolMapper": "oidc-audience-mapper",
      "config": {
        "included.client.audience": "shop-api",
        "access.token.claim": "true",
        "id.token.claim": "false",
        "introspection.token.claim": "true"
      }
    }' > /dev/null
    echo "  + audience mapper (aud=shop-api)"
  fi
  echo "  redirect URI:         $url/callback"
  echo "  back-channel logout:  http://$APP_HOST:$port/backchannel-logout"
}

create_client shop-web   3001 shop-web-secret   "Shop Web"
create_client shop-admin 3002 shop-admin-secret "Shop Admin"
echo
echo "Done. Next:  cp .env.web.example .env.web && cp .env.admin.example .env.admin"

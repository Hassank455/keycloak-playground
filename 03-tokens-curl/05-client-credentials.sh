#!/usr/bin/env bash
# =============================================================================
# Client Credentials grant: a backend logs in AS ITSELF (no user involved).
# Typical use: a cron job or another microservice calling shop-api.
# Needs ./00-setup.sh (or the console steps in the README) first.
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib.sh"

echo "POST $OIDC/token  (grant_type=client_credentials, client_id=$API_CLIENT + secret)"
RESPONSE=$(curl -s -X POST "$OIDC/token" \
  -d grant_type=client_credentials \
  -d client_id="$API_CLIENT" \
  -d client_secret="$API_SECRET")
# Alternative: send the secret as HTTP Basic auth:  curl -u shop-api:shop-api-secret ...

if echo "$RESPONSE" | jq -e '.error' > /dev/null; then
  echo "$RESPONSE" | jq .
  echo "Did you run ./00-setup.sh? Is API_SECRET right?"; exit 1
fi

TOKEN=$(echo "$RESPONSE" | jq -r .access_token)
save_token service_token "$TOKEN"

echo "$RESPONSE" | jq '{expires_in, refresh_token: (.refresh_token // "none"), scope}'
echo
echo "== payload =="
jwt_payload "$TOKEN" | jq '{azp, sub, preferred_username, client_id, resource_access}'
echo
echo "Notice: preferred_username is 'service-account-$API_CLIENT' (a hidden user Keycloak made for the client),"
echo "and there is no refresh token: the service just asks again with its secret."

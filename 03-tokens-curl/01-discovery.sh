#!/usr/bin/env bash
# =============================================================================
# The OIDC discovery document: one URL that lists every endpoint of the realm.
# Libraries (openid-client, passport, Spring...) only need the issuer URL and read the rest from here.
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib.sh"

URL="$KC/realms/$REALM/.well-known/openid-configuration"
echo "GET $URL"
echo
curl -s "$URL" | jq '{
  issuer,
  authorization_endpoint,   # browser login page (stage 5)
  token_endpoint,           # get / refresh tokens (this stage)
  userinfo_endpoint,        # who is this token for?
  introspection_endpoint,   # is this token still valid? (online check)
  jwks_uri,                 # public keys to verify signatures (offline check)
  end_session_endpoint,     # logout
  grant_types_supported,
  id_token_signing_alg_values_supported
}'

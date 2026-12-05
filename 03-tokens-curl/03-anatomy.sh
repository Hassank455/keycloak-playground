#!/usr/bin/env bash
# =============================================================================
# Take the three tokens from 02 apart and compare them.
# A JWT = base64url(header) . base64url(payload) . signature
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ACCESS=$(load_token access_token)
ID=$(load_token id_token)
REFRESH=$(load_token refresh_token)

echo "The access token is $(echo -n "$ACCESS" | tr -cd '.' | wc -c | tr -d ' ') dots = 3 parts:"
echo "  header    $(echo -n "$ACCESS" | cut -d. -f1 | cut -c1-40)..."
echo "  payload   $(echo -n "$ACCESS" | cut -d. -f2 | cut -c1-40)..."
echo "  signature $(echo -n "$ACCESS" | cut -d. -f3 | cut -c1-40)..."
echo

echo "== 1) HEADER: how it was signed =="
jwt_header "$ACCESS" | jq '{
  alg,   # RS256 = RSA signature with SHA-256 (private key in Keycloak, public key in JWKS)
  typ,
  kid    # key id: which of Keycloak'"'"'s keys signed it (look for it in ./04-verify-signature.sh)
}'

echo "== 2) ACCESS TOKEN payload: for APIs =="
P=$(jwt_payload "$ACCESS")
echo "$P" | jq '{
  iss,                # issuer: the realm URL. APIs must check it
  aud,                # audience: who it is for. APIs must check it
  sub,                # subject: the user id (stable, use it as foreign key in your DB)
  azp,                # authorized party: the client that requested it
  typ,                # "Bearer"
  iat, exp,           # issued at / expires (seconds since 1970)
  sid,                # session id
  scope,
  preferred_username, email,
  realm_access, resource_access
}'
echo "   -> $(time_left "$(echo "$P" | jq .exp)") (lifetime $(( $(echo "$P" | jq .exp) - $(echo "$P" | jq .iat) ))s)"
echo

echo "== 3) ID TOKEN payload: for the app itself (who logged in) =="
jwt_payload "$ID" | jq '{iss, aud, typ, azp, sub, name, email, at_hash}'
echo "   -> aud is the CLIENT ($PUBLIC_CLIENT), not the API. Never send an id_token to an API."
echo

echo "== 4) REFRESH TOKEN payload: only Keycloak reads it =="
jwt_payload "$REFRESH" | jq '{iss, aud, typ, sub, sid, iat, exp}'
echo "   -> it is also a JWT, but signed with a key only Keycloak knows (alg $(jwt_header "$REFRESH" | jq -r .alg))."
echo "      Treat it as an opaque secret: store it safely, never send it to APIs."

#!/usr/bin/env bash
# =============================================================================
# OFFLINE validation, by hand: verify the access token's RS256 signature with
# Keycloak's PUBLIC key, using only openssl. No call to Keycloak's token endpoints.
# This is exactly what libraries like "jose" do in stage 4.
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ACCESS=$(load_token access_token)
KID=$(jwt_header "$ACCESS" | jq -r .kid)
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT

echo "1) Download the realm's public keys (JWKS)"
curl -s "$OIDC/certs" > "$WORK/jwks.json"
jq '.keys[] | {kid, kty, alg, use}' "$WORK/jwks.json"
echo

echo "2) Pick the key whose kid matches the token header: $KID"
CERT=$(jq -r --arg kid "$KID" '.keys[] | select(.kid==$kid) | .x5c[0]' "$WORK/jwks.json")
[ -n "$CERT" ] && [ "$CERT" != "null" ] || { echo "No key with that kid. Was the token issued by another realm?"; exit 1; }
{ echo "-----BEGIN CERTIFICATE-----"; echo "$CERT" | fold -w 64; echo "-----END CERTIFICATE-----"; } > "$WORK/cert.pem"
openssl x509 -in "$WORK/cert.pem" -pubkey -noout > "$WORK/pub.pem"
echo "   certificate subject: $(openssl x509 -in "$WORK/cert.pem" -noout -subject)"
echo

echo "3) Verify: signature must match SHA-256 of 'header.payload'"
echo -n "$ACCESS" | cut -d. -f1,2 | tr -d '\n' > "$WORK/signed-data"
b64url_decode "$(echo -n "$ACCESS" | cut -d. -f3)" > "$WORK/signature.bin"
if openssl dgst -sha256 -verify "$WORK/pub.pem" -signature "$WORK/signature.bin" "$WORK/signed-data" > /dev/null 2>&1; then
  echo "   ✅ Signature valid: the token was really issued by realm '$REALM' and nobody changed it."
else
  echo "   ❌ Signature INVALID: someone changed the token, or another key signed it. An API must reject it."
  exit 1
fi
echo
P=$(jwt_payload "$ACCESS")
echo "4) A real API must ALSO check the claims:"
echo "   iss = $(echo "$P" | jq -r .iss)   (expected $KC/realms/$REALM)"
echo "   aud = $(echo "$P" | jq -c .aud)   (expected to contain $API_CLIENT)"
echo "   exp : $(time_left "$(echo "$P" | jq .exp)")"
echo
echo "Try: change one character in the payload of .tokens/access_token and run this again."

#!/usr/bin/env bash
# =============================================================================
# Shows where part A (our jose guard) and part B (nest-keycloak-connect) behave
# differently. Run both APIs first:
#   (cd a-jose-guard && npm start)              -> :4001
#   (cd b-nest-keycloak-connect && npm start)   -> :4002   (KC_TOKEN_VALIDATION=online)
# Needs: curl, jq
# =============================================================================
set -uo pipefail
A="${A:-http://localhost:4001}"
B="${B:-http://localhost:4002}"
KC="${KC:-http://localhost:8080}"
OIDC="$KC/realms/${REALM:-shop}/protocol/openid-connect"
now_ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time*1000'; }   # macOS date has no %N
step() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
call() { curl -s -w '   -> HTTP %{http_code}' "$1/me" ${2:+-H "Authorization: Bearer $2"}; echo; }
login() { curl -s "$OIDC/token" -d grant_type=password -d client_id="${2:-test-cli}" -d username="$1" -d password="$1"; }

step "1. Error messages"
echo "A:"; call "$A" "not.a.jwt"
echo "B:"; call "$B" "not.a.jwt"
echo "   A tells you why. B just says Unauthorized; the reason is only in B's log as a WARN."

step "2. A token made for another client (admin-cli, aud = admin realm URL)"
T=$(login lina admin-cli | jq -r .access_token)
echo "A:"; call "$A" "$T"
echo "B:"; call "$B" "$T"
echo "   Both refuse it. B only because app.module.ts sets verifyTokenAudience: true (default is false!)."

step "3. Logout: the user logs out, the old access token is still unexpired"
R=$(login lina); T=$(echo "$R" | jq -r .access_token); RT=$(echo "$R" | jq -r .refresh_token)
echo "before logout  A: $(curl -s -o /dev/null -w '%{http_code}' "$A/me" -H "Authorization: Bearer $T")   B: $(curl -s -o /dev/null -w '%{http_code}' "$B/me" -H "Authorization: Bearer $T")"
curl -s -o /dev/null "$OIDC/logout" -d client_id=test-cli -d refresh_token="$RT"
echo "after logout   A: $(curl -s -o /dev/null -w '%{http_code}' "$A/me" -H "Authorization: Bearer $T")   B: $(curl -s -o /dev/null -w '%{http_code}' "$B/me" -H "Authorization: Bearer $T")"
echo "   A (offline) still accepts it until it expires. B (online) asked Keycloak and got active=false."

step "4. Cost: 50 requests each"
T=$(login sara | jq -r .access_token)
for name in A B; do
  url="${!name}"
  start=$(now_ms)
  for _ in $(seq 50); do curl -s -o /dev/null "$url/orders" -H "Authorization: Bearer $T"; done
  end=$(now_ms)
  echo "$name: $(( end - start )) ms"
done
echo "   B makes one introspection call to Keycloak per request. Set KC_TOKEN_VALIDATION=offline to compare."

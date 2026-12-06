#!/usr/bin/env bash
# =============================================================================
# Plays the role of a BROWSER with curl, so you can see every redirect of the
# Authorization Code + PKCE flow and of SSO.
#
#   ./scripts/login-flow.sh                 # login to shop-web as hassan, then SSO into shop-admin
#   USER=sara PASS=sara ./scripts/login-flow.sh
#
# Two cookie jars matter:
#   - the Keycloak cookies (KEYCLOAK_SESSION, ...) on localhost:8080  -> this IS the SSO session
#   - each app's own session cookie (sid-3001, sid-3002)
# curl keeps both in one jar file, just like a browser keeps all cookies.
# =============================================================================
set -euo pipefail
WEB="${WEB:-http://localhost:3001}"
ADMIN="${ADMIN:-http://localhost:3002}"
USER="${USER_NAME:-${USER:-hassan}}"
PASS="${PASS:-hassan}"
JAR="$(mktemp)"; trap 'rm -f "$JAR"' EXIT
c() { curl -s -b "$JAR" -c "$JAR" "$@"; }              # a "browser" request
location() { c -o /dev/null -w '%{redirect_url}' "$1"; } # follow nothing, print the Location header

step() { printf '\n\033[1m== %s\033[0m\n' "$*"; }

step "1. Browser opens $WEB/login -> the app redirects to Keycloak"
AUTH_URL=$(location "$WEB/login")
echo "$AUTH_URL" | tr '?&' '\n ' | sed 's/^ /    /'
echo "   ^ note response_type=code, code_challenge (PKCE), state, nonce, redirect_uri"

step "2. Browser loads the Keycloak login page"
HTML=$(c "$AUTH_URL")
ACTION=$(echo "$HTML" | grep -o 'action="[^"]*"' | head -1 | sed 's/action="//; s/"$//; s/&amp;/\&/g')
[ -n "$ACTION" ] || { echo "No login form found. Is Keycloak up?"; exit 1; }
echo "   got the login form (posts to .../login-actions/authenticate)"

step "3. User types $USER / ******  -> Keycloak redirects back to the app with ?code=..."
CALLBACK=$(c -o /dev/null -w '%{redirect_url}' --data-urlencode "username=$USER" \
  --data-urlencode "password=$PASS" --data-urlencode "credentialId=" "$ACTION")
[[ "$CALLBACK" == *"code="* ]] || { echo "Login failed (wrong password?)"; exit 1; }
echo "   $CALLBACK" | cut -c1-140
echo "   ^ the code is short-lived and single use; it is useless without the PKCE code_verifier"

step "4. Browser follows it -> the app exchanges code + code_verifier for tokens (back channel)"
echo "   app answers: $(c -o /dev/null -w '%{http_code} -> %{redirect_url}' "$CALLBACK")"

step "5. Logged in on shop-web:"
c "$WEB/" | grep -o 'Hello <b>[^<]*</b>' || true

step "6. SSO: open $ADMIN/login. Keycloak already knows us (cookie), so NO login form:"
AUTH2=$(location "$ADMIN/login")
NEXT=$(c -o /dev/null -w '%{redirect_url}' "$AUTH2")
if [[ "$NEXT" == "$ADMIN/callback"* ]]; then
  echo "   Keycloak redirected straight back with a code: ${NEXT:0:90}..."
  c -o /dev/null "$NEXT"
  c "$ADMIN/" | grep -o 'Hello <b>[^<]*</b>' || true
else
  echo "   Keycloak showed a login form (no SSO session?)"
fi

step "7. Call the stage 4 API from shop-web (/orders)"
c "$WEB/orders" | sed -n '/answered/,$p' | sed 's/<[^>]*>//g; s/&quot;/"/g' | grep -v '^$' | head -20 || true

step "8. Logout from shop-web -> app redirects to Keycloak end_session endpoint"
END=$(location "$WEB/logout")
echo "   $END" | cut -c1-140
echo "   browser follows it -> Keycloak ends the SSO session and redirects to: $(c -o /dev/null -w '%{redirect_url}' "$END")"

step "9. shop-admin was logged out too (back-channel logout):"
if c "$ADMIN/" | grep -q 'not logged in'; then
  echo "   yes: Keycloak POSTed a logout_token to $ADMIN/backchannel-logout"
else
  echo "   NO: shop-admin still has a session. Check the back-channel URL / APP_HOST (README)."
fi

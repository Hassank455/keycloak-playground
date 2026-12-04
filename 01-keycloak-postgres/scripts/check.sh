#!/usr/bin/env bash
# =============================================================================
# Quick checks that stage 1 works. Needs curl (and jq for pretty output).
#   ./scripts/check.sh
# =============================================================================
set -uo pipefail
cd "$(dirname "$0")/.."
# load .env (if it exists) so POSTGRES_USER / POSTGRES_DB match your settings
[ -f .env ] && set -a && . ./.env && set +a

echo "1) Is Keycloak ready? (management port 9000)"
curl -s http://localhost:9000/health/ready; echo; echo

echo "2) Does the 'playground' realm exist? (OIDC discovery document)"
curl -s http://localhost:8080/realms/playground/.well-known/openid-configuration | jq '{issuer, token_endpoint}' 2>/dev/null \
  || echo "jq not installed, or realm missing"
echo

echo "3) Which tables did Keycloak create in PostgreSQL?"
docker compose exec -T postgres psql -U "${POSTGRES_USER:-keycloak}" -d "${POSTGRES_DB:-keycloak}" -c '\dt' | head -15
echo "   ..."
echo

echo "4) Users stored in the database (all realms):"
docker compose exec -T postgres psql -U "${POSTGRES_USER:-keycloak}" -d "${POSTGRES_DB:-keycloak}" \
  -c "select r.name as realm, u.username, u.email from user_entity u join realm r on r.id = u.realm_id order by 1,2;"

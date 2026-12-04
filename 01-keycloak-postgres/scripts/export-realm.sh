#!/usr/bin/env bash
# =============================================================================
# Export a realm (settings + users) to ./export/<realm>-realm.json
#
#   ./scripts/export-realm.sh            # exports "playground"
#   ./scripts/export-realm.sh myrealm
#
# How it works:
#   "docker compose run" starts a SECOND, short-lived Keycloak container with the
#   "export" command. It connects to the same PostgreSQL, writes the JSON file and exits.
#   The running Keycloak is not stopped.
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")/.."

REALM="${1:-playground}"

docker compose run --rm --no-deps keycloak export \
  --dir /opt/keycloak/data/export \
  --realm "$REALM" \
  --users realm_file   # put users inside the realm file (other options: different_files, skip)

echo
echo "Exported to ./export/${REALM}-realm.json"
echo "To re-import it on a fresh setup, copy it into ./realm/ and run: docker compose down -v && docker compose up -d"

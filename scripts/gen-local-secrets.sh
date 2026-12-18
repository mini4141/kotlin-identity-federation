#!/usr/bin/env bash
# Creates the gitignored .local/ folder: random passwords in .local/.env and two RSA signing keys.
# Idempotent: existing values are kept. Re-run with ROTATE=1 to add the next signing key.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .local/keys
ENV=.local/.env
rnd() { openssl rand -base64 24 | tr -d '/+=' | cut -c1-24; }
touch "$ENV"
for k in LDAP_PASSWORD AM_ADMIN_PASSWORD AM_LDAP_PASSWORD PG_PASSWORD SAMPLE_APP_CLIENT_SECRET SCIMSYNC_CLIENT_SECRET REPORTING_CLIENT_SECRET HR_INITIAL_PASSWORD GRAFANA_ADMIN_PASSWORD; do
  grep -q "^$k=" "$ENV" || echo "$k=$(rnd)" >> "$ENV"
done
[ -f .local/keys/signing-key-1.pem ] || openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out .local/keys/signing-key-1.pem 2>/dev/null
if [ "${ROTATE:-0}" = 1 ]; then
  n=$(( $(ls .local/keys/signing-key-*.pem | wc -l) + 1 ))
  openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out ".local/keys/signing-key-$n.pem" 2>/dev/null
  echo "added signing-key-$n.pem"
fi
chmod 644 .local/keys/*.pem # dev-only keys, read by the non-root hub container
echo ".local/ ready ($(ls .local/keys | wc -l) signing key(s))"

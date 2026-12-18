#!/usr/bin/env bash
# Starts the whole local stack (docker compose project "kif"), configures OpenAM and loads demo data.
. "$(dirname "$0")/lib.sh"
bash scripts/gen-local-secrets.sh
bash scripts/build.sh
dc up -d
wait_healthy() { timeout 600 bash -c "until [ \"\$(docker inspect -f '{{.State.Health.Status}}' $1)\" = healthy ]; do sleep 5; done"; }
for c in kif-opendj-1 kif-openam-1 kif-hub-1 kif-openidm-1 kif-sample-app-1; do wait_healthy $c; log "$c healthy"; done
bash scripts/configure-openam.sh
docker exec -i kif-opendj-1 /opt/opendj/bin/ldapmodify -h localhost -p 1389 -D "cn=Directory Manager" -w "$LDAP_PASSWORD" -a -c < identity/opendj/seed.ldif >/dev/null 2>&1 || true
bash scripts/seed.sh
log "ready: http://app.example.test:8081 (map *.example.test to 127.0.0.1), Grafana http://127.0.0.1:3300, Prometheus http://127.0.0.1:9090"

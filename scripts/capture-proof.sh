#!/usr/bin/env bash
# capture-proof.sh phase1|phase2: runs the flows and saves tests, logs and screenshots under proof/<phase>-*/.
# phase1 needs the compose stack; phase2 runs with MODE=k8s against AKS (scripts/deploy.sh sets the IPs).
. "$(dirname "$0")/lib.sh"
PHASE=${1:?phase1|phase2}
case $PHASE in phase1) DIR=proof/phase1-local ;; phase2) DIR=proof/phase2-cloud ;; *) echo "unknown phase"; exit 2 ;; esac
mkdir -p "$DIR"/{logs,tests,screenshots}
L=$DIR/logs S=$(cd "$DIR/screenshots" && pwd -W 2>/dev/null || pwd)
GRAFANA_URL=${GRAFANA_URL:-http://127.0.0.1:3300}; PROM_URL=${PROM_URL:-http://127.0.0.1:9090}
export GRAFANA_URL PROM_URL

am_script_id() {
  local tok h=(-H 'Content-Type: application/json' --resolve "openam.example.test:8080:$OPENAM_IP")
  tok=$(curl -s "${h[@]}" -X POST -H 'X-OpenAM-Username: amadmin' -H "X-OpenAM-Password: $AM_ADMIN_PASSWORD" -d '{}' \
    "http://openam.example.test:8080/openam/json/authenticate?authIndexType=service&authIndexValue=adminconsoleservice" | sed -E 's/.*"tokenId":"([^"]+)".*/\1/')
  curl -s "${h[@]}" -H "iPlanetDirectoryPro: $tok" "http://openam.example.test:8080/openam/json/scripts?_queryFilter=name%20eq%20%22hr-only%22" \
    | grep -oE '"_id":"[^"]+"' | head -1 | cut -d'"' -f4
}

if [ "$PHASE" = phase1 ]; then
  OUT=$DIR/tests bash scripts/test-all.sh 2>&1 | tee "$L/test-all.txt"
  cp "$DIR/tests/joiner-leaver.txt" "$L/joiner-leaver.txt"; cp "$DIR/tests/scim-smoke.txt" "$L/scim-smoke.txt"
  dc ps --format '{{.Service}}\t{{.Image}}\t{{.Status}}' > "$L/compose-ps.txt"
else
  bash scripts/joiner-leaver.sh 2>&1 | redact | tee "$L/cloud-joiner-leaver.txt"
  bash scripts/scim-smoke.sh 2>&1 | tee "$L/cloud-scim-smoke.txt"
  (cd tests/e2e && E2E_PASSWORD="$HR_INITIAL_PASSWORD" JUNIT_FILE="$(pwd)/test-results/junit-cloud.xml" \
    npx playwright test login.spec.ts joiner-leaver.spec.ts --reporter=list,junit 2>&1 || true) > /dev/null
  (cd tests/e2e && E2E_PASSWORD="$HR_INITIAL_PASSWORD" JUNIT_FILE="$(pwd)/test-results/junit-cloud.xml" SCREENSHOT_DIR="$S" SHOT_PREFIX=cloud- \
    npx playwright test login.spec.ts --reporter=list,junit) | tee "$DIR/tests/playwright-cloud.txt"
  cp tests/e2e/test-results/junit-cloud.xml "$DIR/tests/playwright-junit.xml"
fi

log "OIDC discovery, JWKS and token flows"
hcurl "$HUB/.well-known/openid-configuration" > "$L/oidc-discovery.json"
hcurl "$HUB/oauth2/jwks" > "$L/jwks.json"
bash scripts/token-flows.sh asmith 2>&1 | redact > "$L/token-flows.txt"

log "OpenIDM reconciliation and the directory it produced"
{
  echo "# POST recon?_action=recon&mapping=hr_ldap"; recon
  echo "# last reconciliations (summary)"; idm GET "recon" | tr ',' '\n' | grep -E '"(mapping|state|started|ended)"|"(CREATE|UPDATE|DELETE|SOURCE_MISSING|ABSENT|CONFIRMED)"' | head -40
  echo; echo "# OpenDJ ou=people after reconcile (HR-managed entries carry employeeNumber)"
  ldap_search "(objectClass=inetOrgPerson)" uid cn mail employeeNumber description | grep -E '^(dn|cn|mail|employeeNumber|description):|^$'
  echo "# OpenDJ ou=groups (written by the hub over SCIM)"
  ldap_search "(objectClass=groupOfUniqueNames)" cn uniqueMember | grep -E '^(dn|uniqueMember):|^$'
  echo "# Groovy transforms used by the mapping"; for f in identity/openidm/script/hr/*.groovy; do echo "## $f"; cat "$f"; done
} > "$L/idm-recon.txt" 2>&1

log "brute force -> alert, then screenshots"
bash scripts/brute-force.sh > "$L/brute-force.txt" 2>&1 || true
export AM_SCRIPT_ID; AM_SCRIPT_ID=$(am_script_id)
PREFIX=""; [ "$PHASE" = phase2 ] && PREFIX=cloud-
(cd tests/e2e && SCREENSHOT_DIR="$S" SHOT_PREFIX="$PREFIX" GRAFANA_SHOT="${PREFIX}04-grafana-logins" npx playwright test proof.spec.ts --reporter=list || true) | tee -a "$L/screenshots-run.txt"
[ "$PHASE" = phase1 ] && (cd tests/e2e && SCREENSHOT_DIR="$S" E2E_PASSWORD="$HR_INITIAL_PASSWORD" npx playwright test login.spec.ts --reporter=list >/dev/null)

log "audit log sample (PostgreSQL)"
Q="select ts, actor, action, protocol, outcome from audit_event order by id desc limit 25"
if [ "$MODE" = compose ]; then docker exec kif-postgres-1 psql -U idhub -d idhub -c "$Q" > "$L/audit-sample.txt"
else kc run psql-audit --rm -i --restart=Never --image=postgres:16.11-alpine --env "PGPASSWORD=$PG_PASSWORD" -- \
  psql "host=${PG_HOST:-postgres} user=idhub dbname=idhub sslmode=${PG_SSLMODE:-disable}" -c "$Q" > "$L/audit-sample.txt" 2>/dev/null; fi
log "hub structured log sample"
if [ "$MODE" = compose ]; then docker logs kif-hub-1 2>&1 | grep '"dev.alvie.idhub' | tail -5 > "$L/hub-log-sample.txt"
else kc logs deploy/hub --tail=400 | grep -E 'SAML IdP registration|Started' | tail -5 > "$L/hub-log-sample.txt"; fi
log "proof captured in $DIR"

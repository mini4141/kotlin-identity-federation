#!/usr/bin/env bash
# Headline test: an HR row becomes a directory entry, a hub account and two working logins (SAML and OIDC);
# removing the row removes all of it and the user's access token turns inactive at introspection.
# MODE=compose|k8s. Exits non-zero on any failed check.
. "$(dirname "$0")/lib.sh"
U=jdoe
ROW="$U,Jane,Doe,jane.doe@example.test,1003,Engineering"
fail() { log "FAIL: $*"; sed -i "/^$U,/d" hr/employees.csv; exit 1; }
trap 'sed -i "/^$U,/d" hr/employees.csv' EXIT

log "== joiner: add $U to hr/employees.csv"
sed -i "/^$U,/d" hr/employees.csv; echo "$ROW" >> hr/employees.csv; hr_publish
log "OpenIDM reconcile (CSV -> OpenDJ): $(recon)"
ldap_search "(uid=$U)" cn mail employeeNumber | grep -E "^(dn|cn|mail|employeeNumber):" || fail "$U not in OpenDJ"
log "scimsync push (OpenDJ -> hub over SCIM 2.0)"; scimsync push
log "Playwright: SAML and OIDC logins for $U"
e2e joiner-leaver.spec.ts E2E_USER=$U EXPECT=allowed || fail "logins after joiner"
log "authorization code + PKCE for $U (curl)"
TOKEN_JSON=$(oidc_code_flow "$U" "$HR_INITIAL_PASSWORD") || fail "code flow"
AT=$(sed -E 's/.*"access_token":"([^"]+)".*/\1/' <<<"$TOKEN_JSON")
echo "$TOKEN_JSON" | redact | cut -c1-300
INTRO=$(introspect "$AT"); echo "introspection: $INTRO" | cut -c1-200
grep -q '"active":true' <<<"$INTRO" || fail "token should be active"

log "== leaver: remove $U from hr/employees.csv"
sed -i "/^$U,/d" hr/employees.csv; hr_publish
log "OpenIDM reconcile: $(recon)"
if ldap_search "(uid=$U)" dn | grep -q "^dn:"; then fail "$U still in OpenDJ"; else echo "OpenDJ: no entry for uid=$U"; fi
log "scimsync push"; scimsync push
INTRO=$(introspect "$AT"); echo "introspection after leaver: $INTRO"
grep -q '"active":false' <<<"$INTRO" || fail "token should be inactive"
log "Playwright: both logins must now fail"
e2e joiner-leaver.spec.ts E2E_USER=$U EXPECT=denied || fail "logins after leaver"
log "scimsync diff: $(scimsync diff | tail -1)"
log "RESULT: PASS (joiner and leaver)"

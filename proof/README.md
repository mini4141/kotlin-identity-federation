# Proof index

Every file comes from a script (`scripts/capture-proof.sh`, `scripts/kind-helm.sh`, `scripts/gitlab-ci-local.sh`, `scripts/verify-destroyed.sh`). Passwords, tokens and subscription IDs are redacted.

## Phase 1: local (Docker Compose, kind)

| Artifact | What it proves |
|---|---|
| `phase1-local/tests/TEST-dev.alvie.idhub.*.xml` | Kotlin JUnit 5: claim mapping, SCIM filter, MockK service test, Testcontainers (PostgreSQL + OpenDJ) SCIM create/delete |
| `phase1-local/tests/go-test.txt` | Go tests of the scimsync plan (joiner, leaver, reactivation) |
| `phase1-local/tests/playwright-login.txt`, `playwright-junit.xml` | Playwright: SAML login at OpenAM and OIDC form login both end in the sample app with mapped claims |
| `phase1-local/logs/test-all.txt` | `scripts/test-all.sh`: every local layer green in one run |
| `phase1-local/logs/joiner-leaver.txt` | Headline on Compose: HR row -> OpenDJ -> SCIM account -> SAML and OIDC logins; row removed -> entry deleted, account deleted, introspection `active:false`, both logins refused |
| `phase1-local/logs/kind-joiner-leaver.txt` | The same headline on kind through the Helm chart |
| `phase1-local/logs/helm-status.txt`, `kubectl-pods.txt` | Helm release and pods on kind |
| `phase1-local/logs/scim-smoke.txt` | SCIM 2.0 smoke: create, get, filter `userName eq`, patch `active`, group with member (written to OpenDJ), invalid filter 400, delete, 404 |
| `phase1-local/logs/oidc-discovery.json`, `jwks.json` | OIDC discovery; JWKS with both keys after one rotation |
| `phase1-local/logs/token-flows.txt` | Client credentials -> protected API (401 without a token), auth code + PKCE with curl, ID token claims, introspection, revocation; tokens signed with `kid` `signing-key-2` |
| `phase1-local/logs/idm-recon.txt` | OpenIDM reconciliation summary, the OpenDJ entries and groups it produced, the Groovy transforms |
| `phase1-local/logs/audit-sample.txt` | PostgreSQL `audit_event` rows: logins per protocol and outcome, tokens per grant, SCIM changes |
| `phase1-local/logs/brute-force.txt` | Six wrong passwords, then the Prometheus alert `BruteForceLoginFailures` firing |
| `phase1-local/logs/trivy.txt` | Trivy scan of the four images built here (triage in `docs/threat-model.md`) |
| `phase1-local/logs/gitlab-ci-local.txt` | `.gitlab-ci.yml` run locally with gitlab-ci-local: build, unit tests, Go tests, Helm lint, Trivy fs |
| `phase1-local/logs/hub-log-sample.txt`, `compose-ps.txt` | Structured JSON logs (ECS) with trace IDs; the Compose services |
| `phase1-local/screenshots/00-hub-login-page.png` | Hub sign-in: password form (OpenDJ bind) or SAML at OpenAM |
| `phase1-local/screenshots/01-sample-app-claims.png`, `01-sample-app-claims-saml.png` | Sample app showing ID token claims after an LDAP login and after a SAML login (`idp` claim) |
| `phase1-local/screenshots/02-saml-login.png` | OpenAM login page reached from the hub's SAML AuthnRequest |
| `phase1-local/screenshots/03-openam-console.png`, `03b-openam-saml-entities.png` | OpenAM console: the Groovy auth script `hr-only`; the hosted IdP and the hub as a remote SP |
| `phase1-local/screenshots/04-grafana-logins.png` | Grafana: logins per protocol, failures, tokens per grant, SCIM latency |
| `phase1-local/screenshots/05-failed-login-alert.png` | Prometheus: the brute-force alert firing |

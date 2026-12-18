# SPECS.md: Kotlin Identity Federation Hub

## 1. Summary

An identity hub for a company with apps that speak different protocols. The Kotlin **hub** is the OIDC provider (Spring Authorization Server) and a SAML 2.0 service provider: users can log in with a SAML assertion from **OpenAM** and leave with OIDC tokens. It exposes SCIM 2.0 so a Go **sync CLI** can provision users, and writes them to **OpenDJ** through LDAP. **OpenIDM** reconciles an HR CSV into OpenDJ, so the directory follows HR. OpenTelemetry traces every login and provisioning call into Prometheus and Grafana.

**Demo story:**
1. Add `jdoe` to `hr/employees.csv`; OpenIDM reconciles it into OpenDJ.
2. Run `scimsync push`; the hub creates the SCIM user and group membership.
3. Open the sample app, log in through the hub using SAML at OpenAM; the app shows OIDC claims.
4. Get a client-credentials token for a service and call a protected API.
5. Remove `jdoe` from the CSV and reconcile; both logins fail and introspection says inactive.
6. Repeat on AKS and show the Grafana login dashboard.

## 2. Requirement coverage matrix

Each row is a requirement found in the mapped jobs, in generic words (no company names). `Covered by` points to code or config. `Proof` points to a file in `proof/`.

| Requirement | Covered by | Proof |
|---|---|---|
| JVM and Kotlin services | `hub/` | `tests/hub-*.xml` |
| OAuth 2.0 and OIDC | Spring Authorization Server config | `logs/oidc-discovery.json`, `logs/token-flows.txt` |
| SAML 2.0 | SAML SP in the hub, OpenAM IdP | `screenshots/02-saml-login.png` |
| SCIM 2.0 provisioning | `hub/scim`, `scimsync/` | `logs/scim-smoke.txt` |
| Domain model for organisations and identities | `docs/domain-model.md`, entities | `docs/domain-model.md` |
| Go | `scimsync/` | `tests/go-test.txt` |
| PostgreSQL | Flyway migrations, audit log | `logs/audit-sample.txt` |
| Kubernetes | Helm chart on kind and AKS | `logs/helm-status.txt` |
| OpenTelemetry and Grafana | OTel agent, Go SDK, dashboards | `screenshots/04-grafana-logins.png` |
| Security risk assessment and secure SDLC | `docs/threat-model.md`, Trivy, Dependency-Check | `logs/trivy.txt` |
| ForgeRock-style AM, DS and IDM | OpenAM, OpenDJ, OpenIDM pods | `logs/idm-recon.txt` |
| Docker, Kubernetes, Linux | images, chart | `logs/kubectl-pods.txt` |
| JVM scripting (Groovy) | OpenIDM mapping script, OpenAM script | `logs/idm-recon.txt` |
| CI/CD automation (GitLab or similar) | `.gitlab-ci.yml`, GitHub Actions | `logs/gitlab-ci-local.txt` |
| Monitoring and security frameworks | Prometheus alerts on failed logins | `screenshots/05-failed-login-alert.png` |

Mapped jobs (internal, kept out of the repo): 8, 37. Headline items: Kotlin, OIDC, SAML 2.0, SCIM 2.0, AM/DS/IDM, Kubernetes.

## 3. Architecture

```mermaid
flowchart LR
  HR[hr/employees.csv] --> IDM[OpenIDM]
  IDM -->|LDAP| DJ[(OpenDJ)]
  CLI[scimsync Go CLI] -->|SCIM 2.0| HUB[Kotlin hub]
  HUB -->|LDAP| DJ
  APP[sample app] -->|OIDC| HUB
  HUB -->|SAML AuthnRequest| AM[OpenAM IdP]
  AM -->|LDAP| DJ
  AM -->|SAML assertion| HUB
  SVC[service client] -->|client credentials| HUB
  HUB --> PG[(PostgreSQL)]
  HUB & CLI --> OT[OTel collector] --> PR[Prometheus] --> GR[Grafana]
```

## 4. Repository layout

```
hub/            Kotlin Spring Boot (oidc, saml, scim, ldap, audit)
scimsync/       Go CLI
sample-app/     small Kotlin or static OIDC client
identity/       openam/ opendj/ openidm/ (configs, Groovy scripts)
hr/             employees.csv
charts/  infra/  scripts/  tests/e2e  docs/  proof/  .gitlab-ci.yml
```

## 5. Features (end-to-end)

### F1: OIDC provider
- Discovery, JWKS, auth code with PKCE for the sample app, client credentials for services, introspection and revocation; two signing keys after one rotation.
- **Accept:** the sample app receives an ID token whose claims match the user.

### F2: SAML brokering
- The hub is a SAML SP; OpenAM is the IdP backed by OpenDJ; SAML attributes map to OIDC claims through one table.
- **Accept:** a SAML login ends with OIDC tokens in the sample app.

### F3: SCIM 2.0
- `/scim/v2/Users` and `/Groups`: create, get, filter `userName eq`, patch `active`, delete; users are written to OpenDJ.
- **Accept:** the SCIM smoke script passes all six calls.

### F4: Directory and reconciliation
- OpenIDM maps CSV rows to OpenDJ entries with a Groovy transform (display name, mail); a scheduled reconcile runs every minute.
- **Accept:** joiner and leaver both reach OpenDJ within one reconcile.

### F5: Go sync CLI
- `scimsync push|diff` reads OpenDJ and pushes differences to the hub over SCIM with an OAuth client-credentials token; OTel spans per call.
- **Accept:** `diff` is empty after `push`.

### F6: Observability and security
- Grafana dashboard: logins per protocol, failures, SCIM latency; alert on 5 failed logins in a minute. Threat model, Trivy and Dependency-Check in CI.
- **Accept:** the alert fires in a scripted brute-force test.

## 6. Data model

- `oauth2_registered_client`, `oauth2_authorization` (Spring Authorization Server schema)
- `audit_event(id, ts, actor, action, protocol, outcome, ip)`
- LDAP: `ou=people` (`uid`, `cn`, `mail`, `employeeNumber`), `ou=groups`

## 7. Interfaces

- **OIDC:** `/.well-known/openid-configuration`, `/oauth2/authorize`, `/oauth2/token`, `/oauth2/introspect`, `/oauth2/jwks`
- **SAML:** `/saml2/service-provider-metadata/openam`, `/login/saml2/sso/openam`
- **SCIM:** `/scim/v2/Users`, `/scim/v2/Groups`

## 8. Test plan

| Layer | Test |
|---|---|
| Unit | JUnit 5 and MockK: claim mapping, SCIM filter parser |
| Integration | Testcontainers: PostgreSQL and OpenDJ; SCIM create and delete |
| Go | `go test` for diff logic |
| End-to-end | Playwright: SAML login to OIDC claims page |
| Headline | `scripts/joiner-leaver.sh` |
| Security | Trivy, Dependency-Check (no critical findings, or documented) |

## 9. Phase 1: Local

Docker Compose runs PostgreSQL, OpenDJ, OpenAM, OpenIDM, the hub, the sample app, the OTel collector, Prometheus and Grafana; kind runs the Helm chart once.

- [ ] `tests/`: JUnit, Go, Playwright reports
- [ ] `logs/`: oidc-discovery.json, token-flows, scim-smoke, idm-recon, joiner-leaver, trivy, gitlab-ci-local
- [ ] `screenshots/01-sample-app-claims.png`, `02-saml-login.png`, `03-openam-console.png`, `04-grafana-logins.png`, `05-failed-login-alert.png`

## 10. Phase 2: Cloud (Azure)

| Local | Azure |
|---|---|
| PostgreSQL container | Azure Database for PostgreSQL Flexible Server |
| `.local/` secrets | Key Vault (CSI driver) |
| kind | AKS |
| local registry | ACR |

`scripts/deploy.sh`:
1. `terraform apply` creates the group, AKS, ACR, PostgreSQL, Key Vault and Log Analytics.
2. Build, push and `helm upgrade --install` (identity products as pods).
3. Load OpenAM and OpenIDM config, run Flyway.
4. Run the joiner-leaver script and the Playwright login against the public IP.

- [ ] `screenshots/01-cloud-claims.png`, `02-cloud-grafana.png`
- [ ] `logs/cloud-joiner-leaver.txt`, `resources.txt`

## 11. Phase 3: Destroy

`destroy.sh` uninstalls releases and LoadBalancer services, empties ACR, deletes the resource group and purges the Key Vault. `verify-destroyed.sh` checks for no resource group, AKS, PostgreSQL server, ACR or Key Vault in soft-delete.

## 12. Out of scope

No MFA, no social login, no SCIM bulk or complex filters, no HA for the identity products.

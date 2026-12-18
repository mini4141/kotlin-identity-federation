# Kotlin Identity Federation Hub

**One login across apps that speak different protocols, and access that follows HR, proven end to end on Docker, kind and Azure Kubernetes Service.**

## The problem

A company runs apps that expect OIDC, an access manager that speaks SAML 2.0, and a directory that HR changes every day. Two things go wrong in practice. Users log in differently per app, and a person who leaves keeps working sessions and tokens somewhere. This project builds the missing piece. It is a Kotlin hub that is the OIDC provider for every app, brokers SAML logins to the access manager, and is provisioned over SCIM, so an HR change reaches every login path within one reconcile.

The stack is the open-source lineage of a ForgeRock / Ping-style identity platform: **OpenAM** (access management, SAML IdP), **OpenDJ** (directory) and **OpenIDM** (identity management). All three come from the Open Identity Platform community images.

## The one provable behaviour

`scripts/joiner-leaver.sh` runs the same scenario on Docker Compose, on kind with the Helm chart, and on AKS:

1. A row for `jdoe` is added to `hr/employees.csv`. OpenIDM reconciles it into OpenDJ, using Groovy transforms for DN, display name and mail.
2. The Go CLI `scimsync push` reads HR-managed entries from OpenDJ and creates the account in the hub over **SCIM 2.0**, using a client-credentials token.
3. Playwright signs in to the sample app twice: by **SAML** (hub → OpenAM → signed assertion → hub → OIDC code to the app) and by **OIDC** with the hub's own form, which binds to OpenDJ. Both end with the same mapped claims.
4. curl runs **authorization code + PKCE**, and introspection says `active: true`.
5. The row is removed. The next reconcile deletes the entry, `scimsync` deletes the account, and the hub drops every authorization of that person. Introspection then says `active: false` and both logins are refused.

On AKS: `proof/phase2-cloud/logs/cloud-joiner-leaver.txt` ends with `RESULT: PASS (joiner and leaver)`.

## Architecture

```mermaid
flowchart LR
  HR[hr/employees.csv] --> IDM[OpenIDM<br/>CSV connector + Groovy mapping]
  IDM -->|LDAP| DJ[(OpenDJ)]
  CLI[scimsync Go CLI<br/>CronJob] -->|LDAP read| DJ
  CLI -->|SCIM 2.0 + client credentials| HUB[Kotlin hub<br/>Spring Authorization Server<br/>SAML SP, SCIM, Spring LDAP]
  HUB -->|Spring LDAP: ou=groups| DJ
  APP[Sample app<br/>Kotlin, OIDC client + resource server] -->|code + PKCE| HUB
  HUB -->|AuthnRequest| AM[OpenAM IdP<br/>Groovy auth script]
  AM -->|LDAP| DJ
  AM -->|signed assertion| HUB
  HUB --> PG[(PostgreSQL<br/>clients, authorizations, SCIM, audit)]
  HUB & CLI -->|OTLP| OT[OTel collector] --> PR[Prometheus<br/>brute-force alert] --> GR[Grafana]
  KV[Azure Key Vault] -. CSI driver .-> HUB
```

On Azure, Terraform creates a VNet, AKS (2 × Standard_FX2ms_v2, Azure CNI overlay, Key Vault CSI and Container Insights add-ons), ACR, PostgreSQL Flexible Server 16 with private access only (delegated subnet, private DNS), Key Vault and Log Analytics. Every secret (LDAP bind password, client secrets, both signing keys) comes from Key Vault through the CSI driver. Hub, sample app and OpenAM get public LoadBalancers on the same ports as locally, so issuer, SAML entity IDs and redirect URIs do not change between environments.

## Stack → requirement

| Requirement in the target roles | Where it is shown |
|---|---|
| JVM and Kotlin services | `hub/` (Spring Boot 3, Kotlin 2), `sample-app/` |
| OAuth 2.0 and OIDC | Spring Authorization Server: discovery, JWKS with two keys after a rotation, code + PKCE, client credentials, introspection, revocation (`logs/token-flows.txt`) |
| SAML 2.0 | Spring Security SAML SP and OpenAM hosted IdP, with the hub imported as remote SP by `ssoadm` (`screenshots/02-saml-login.png`, `03b-openam-saml-entities.png`) |
| SCIM 2.0 | `/scim/v2/Users` and `/Groups` (RFC 7643/7644 subset), smoke test of create, get, filter, patch, group and delete (`logs/scim-smoke.txt`) |
| Organisation and identity domain model | `docs/domain-model.md`, `docs/claim-mapping.md` |
| Go | `scimsync/` with Go tests, OTel Go SDK, CronJob on Kubernetes |
| PostgreSQL | Flyway migrations, authorization store, audit log; Azure Flexible Server in the cloud (`logs/audit-sample.txt`) |
| ForgeRock-style AM, DS, IDM | OpenAM, OpenDJ, OpenIDM in containers and pods, configured by script only (`identity/`) |
| JVM scripting (Groovy) | OpenIDM mapping transforms; the OpenAM Scripted auth module `hr-only` (`screenshots/03-openam-console.png`) |
| Kubernetes, Docker, Helm, Linux | `charts/idhub` on kind and AKS (`logs/helm-status.txt`, `phase2-cloud/resources.txt`) |
| OpenTelemetry, Prometheus, Grafana | Java agent + Go SDK → collector → Prometheus → Grafana: logins per protocol, SCIM latency (`screenshots/04-grafana-logins.png`) |
| Monitoring and security frameworks | Prometheus alert on 5 failed logins a minute, fired by a scripted brute force (`screenshots/05-failed-login-alert.png`) |
| Security risk assessment, secure SDLC | `docs/threat-model.md` (STRIDE, triage), Trivy and OWASP Dependency-Check in CI |
| CI/CD (GitLab or similar) | GitHub Actions (build, Testcontainers, Go, image scan, Dependency-Check, full e2e with joiner-leaver); `.gitlab-ci.yml` with the same stages run with gitlab-ci-local (`logs/gitlab-ci-local.txt`) |
| Azure, Terraform | `infra/` (azurerm), `scripts/deploy.sh`, `destroy.sh`, `verify-destroyed.sh` |

## Screenshots

| | |
|---|---|
| ![Hub sign-in](../proof/phase1-local/screenshots/00-hub-login-page.png) | ![Claims after SAML](../proof/phase2-cloud/screenshots/01-cloud-claims.png) |
| Hub sign-in: password (OpenDJ) or SAML at OpenAM | Claims in the sample app after a SAML login, on AKS |
| ![OpenAM Groovy script](../proof/phase1-local/screenshots/03-openam-console.png) | ![Grafana on AKS](../proof/phase2-cloud/screenshots/02-cloud-grafana.png) |
| OpenAM console: the Groovy `hr-only` auth script | Grafana on AKS: logins per protocol, tokens per grant, SCIM latency |
| ![Brute-force alert](../proof/phase1-local/screenshots/05-failed-login-alert.png) | ![SAML entities](../proof/phase1-local/screenshots/03b-openam-saml-entities.png) |
| Prometheus: brute-force alert firing | OpenAM: hosted IdP and the hub as remote SP |

## What was hard

- **A leaver who rejoins could not log in.** OpenAM's LDAP data store keeps a DN cache. After a delete, the re-created entry stayed invisible, and the Groovy script saw "user not found". The second joiner/leaver run found it; the first one passed. The fix: the data store DN cache is turned off in `configure.sh`, and the decision is logged.
- **Configuring OpenAM with no UI clicks.** The configurator tool and `ssoadm` (as in the project's own CI) install it, create the hosted IdP, create the Groovy-scripted chain and import the hub's SP metadata. Two traps: the installer creates `ou=people` itself, so the directory seed has to come after it; and `-g` is the *encryption* certificate alias, so the first IdP metadata had no signing key and the SP refused it.
- **One set of names everywhere.** Issuer, SAML entity IDs and redirect URIs must match what the browser sees. All apps answer on `*.example.test` with fixed ports. Playwright maps the names with Chromium `--host-resolver-rules`, curl uses `--resolve`, and pods map OpenAM to a fixed ClusterIP with `hostAliases`. The sample app calls the hub back-channel on the service name but still validates the public issuer.
- **Making provisioning matter.** A login needs valid credentials and an active SCIM account in the hub. Deleting or deactivating the account deletes the person's authorizations, so introspection turns inactive at once.
- **Smaller platform snags:** `kind load` fails on multi-platform images with Docker's containerd store (worked around with `docker save --platform | ctr import`); gitlab-ci-local needs rsync, so it runs in a container on Windows; Container Insights with managed identity needs an explicit data collection rule; the keyless NVD API rate-limits Dependency-Check.

## Cloud cost

The stack ran on Azure for about 47 minutes (10:00 to 10:47 UTC) (from the first `terraform apply` to a verified destroy): two FX2ms_v2 nodes, a GP_Standard_D2ds_v4 PostgreSQL server, a Standard load balancer with three public IPs, ACR Basic, Key Vault and Log Analytics. Estimated cost: **about USD 1** (compute, database and load balancer for under an hour). `scripts/verify-destroyed.sh` confirms nothing billable is left (`proof/phase3-destroy/verify-destroyed.txt`).

## Reproduce

```bash
bash scripts/dev-up.sh            # local stack, OpenAM configured, demo data loaded
bash scripts/test-all.sh          # every layer, including the joiner-leaver headline
bash scripts/kind-helm.sh         # the Helm chart on kind + headline
az login && bash scripts/deploy.sh && MODE=k8s bash scripts/capture-proof.sh phase2
bash scripts/destroy.sh && bash scripts/verify-destroyed.sh
```

Proof index: [`proof/README.md`](../proof/README.md). Decisions: [`docs/DECISIONS.md`](DECISIONS.md).

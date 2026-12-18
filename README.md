# Kotlin Identity Federation Hub

[![ci](https://github.com/mini4141/kotlin-identity-federation/actions/workflows/ci.yml/badge.svg)](https://github.com/mini4141/kotlin-identity-federation/actions/workflows/ci.yml)

A Kotlin identity hub for a company whose apps speak different protocols, and whose people must appear and disappear everywhere when HR says so.

- **Hub** (Kotlin, Spring Boot 3): the **OIDC provider** (Spring Authorization Server: discovery, JWKS with a rotated key, auth code + PKCE, client credentials, introspection, revocation), a **SAML 2.0 service provider** brokering to OpenAM, and a **SCIM 2.0** API (Users, Groups) that writes to OpenDJ through Spring LDAP. PostgreSQL holds clients, authorizations, SCIM accounts and an audit log (Flyway).
- **OpenAM** (SAML IdP, Groovy-scripted auth chain), **OpenDJ** (directory), **OpenIDM** (HR CSV to OpenDJ reconciliation with Groovy transforms): the Open Identity Platform forks of ForgeRock AM, DS and IDM.
- **scimsync** (Go): reads HR-managed people from OpenDJ and pushes the difference to the hub over SCIM with a client-credentials token.
- **Observability**: OpenTelemetry Java agent and Go SDK, OTLP collector, Prometheus (brute-force alert), Grafana (logins per protocol, SCIM latency).
- **Platform**: Docker Compose, a Helm chart on kind and AKS, Terraform for Azure (AKS, ACR, PostgreSQL Flexible Server, Key Vault with the CSI driver, Log Analytics), GitHub Actions and a matching `.gitlab-ci.yml`.

**Headline (joiner and leaver):** a row added to `hr/employees.csv` is reconciled into OpenDJ, provisioned into the hub over SCIM, and can sign in to the sample app by SAML (OpenAM) and by OIDC. When the row is removed, both logins fail after the next reconcile and the user's access token is inactive at introspection. `scripts/joiner-leaver.sh` proves it on Compose, kind and AKS.

## Architecture

```mermaid
flowchart LR
  HR[hr/employees.csv] --> IDM[OpenIDM<br/>Groovy mapping]
  IDM -->|LDAP| DJ[(OpenDJ)]
  CLI[scimsync Go CLI] -->|LDAP read| DJ
  CLI -->|SCIM 2.0 + client credentials| HUB[Kotlin hub]
  HUB -->|Spring LDAP| DJ
  APP[Sample app] -->|OIDC code + PKCE| HUB
  HUB -->|SAML AuthnRequest| AM[OpenAM IdP<br/>Groovy auth script]
  AM -->|LDAP| DJ
  AM -->|signed assertion| HUB
  SVC[service client] -->|client credentials| APP
  HUB --> PG[(PostgreSQL)]
  HUB & CLI --> OT[OTel collector] --> PR[Prometheus] --> GR[Grafana]
```

## Quickstart (Docker)

```bash
bash scripts/dev-up.sh          # secrets in .local/, build, compose up, OpenAM install + SAML, HR reconcile, SCIM push
bash scripts/test-all.sh        # Kotlin unit + Testcontainers, Go, SCIM smoke, Playwright SAML/OIDC, joiner-leaver
bash scripts/dev-down.sh        # PURGE=1 also removes volumes and images
```

The apps answer on `hub.example.test:9000`, `app.example.test:8081` and `openam.example.test:8080`, locally and in the cloud. Map `*.example.test` to `127.0.0.1` (Playwright does it with `--host-resolver-rules`). Grafana is at `http://127.0.0.1:3300` and Prometheus at `http://127.0.0.1:9090`.

Other entry points: `scripts/kind-helm.sh` (the chart on kind plus the headline), `scripts/scim-smoke.sh`, `scripts/token-flows.sh`, `scripts/brute-force.sh`, `scripts/rotate-key.sh`, `scripts/gitlab-ci-local.sh`, `scripts/capture-proof.sh phase1|phase2`.

## Deploy and destroy (Azure)

```bash
bash scripts/deploy.sh             # terraform apply, push to ACR, helm with Key Vault CSI, configure, seed
bash scripts/destroy.sh            # helm uninstall, empty ACR, terraform destroy, purge Key Vault
bash scripts/verify-destroyed.sh   # exits non-zero if anything billable is left
```

## Docs and proof

- [`docs/PORTFOLIO.md`](docs/PORTFOLIO.md): write-up
- [`proof/README.md`](proof/README.md): every artifact and what it proves
- [`docs/threat-model.md`](docs/threat-model.md), [`docs/domain-model.md`](docs/domain-model.md), [`docs/claim-mapping.md`](docs/claim-mapping.md), [`docs/DECISIONS.md`](docs/DECISIONS.md), [`docs/AI_USAGE.md`](docs/AI_USAGE.md)

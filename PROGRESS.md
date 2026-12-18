# Progress

## Baseline (operations guide, "Disk stays the same")

Recorded 2026-12-18 before any build, on drive C:

- Free space: **45.5 GB** (45.49 GB measured after project 1's cleanup; 43.11 GB after this project pulled the OpenAM, OpenDJ and OpenIDM images, 3.0 GB)
- `docker system df`: images 3 (2.842 GB: pgvector/pgvector:pg17, alpine/ollama:0.33.2, timescale/timescaledb), containers 3, local volumes 10 (655 MB), build cache 0 B
- Containers present: `roblox-trend-analytics-postgres-1`, `casebook-embeddings`, `casebook-vector-db` (not this project's; never touched)
- Networks present: `bridge`, `host`, `none`, `kind`, `casebook_default`, `roblox-trend-analytics_default`
- Volumes present: 10 (not this project's)
- kind clusters: none
- Caches: Gradle (`GRADLE_USER_HOME`), Go (`GOMODCACHE`, `GOCACHE`) and npm (`npm_config_cache`) point into the gitignored `.local/` folder, so the global caches do not grow. Playwright uses the already installed chromium-1255 (`@playwright/test` 1.65.1).

## Requirement coverage (SPECS §2)

- [ ] JVM and Kotlin services
- [ ] OAuth 2.0 and OIDC
- [ ] SAML 2.0
- [ ] SCIM 2.0 provisioning
- [ ] Domain model for organisations and identities
- [ ] Go
- [ ] PostgreSQL
- [ ] Kubernetes
- [ ] OpenTelemetry and Grafana
- [ ] Security risk assessment and secure SDLC
- [ ] ForgeRock-style AM, DS and IDM
- [ ] Docker, Kubernetes, Linux
- [ ] JVM scripting (Groovy)
- [ ] CI/CD automation (GitLab or similar)
- [ ] Monitoring and security frameworks

## Phase 0: scaffold

- [x] Repo layout (SPECS §4), README, PROGRESS, DECISIONS, .gitignore, .gitattributes, .env.example, CI workflow

## Phase 1: local (SPECS §9)

- [ ] `tests/`: JUnit, Go, Playwright reports
- [ ] `logs/`: oidc-discovery.json, token-flows, scim-smoke, idm-recon, joiner-leaver, trivy, gitlab-ci-local
- [ ] `screenshots/01-sample-app-claims.png`, `02-saml-login.png`, `03-openam-console.png`, `04-grafana-logins.png`, `05-failed-login-alert.png`
- [ ] Helm chart on kind, joiner-leaver on kind
- [ ] `scripts/test-all.sh` green, CI green on `main`

## Phase 2: cloud (SPECS §10)

- [ ] `screenshots/01-cloud-claims.png`, `02-cloud-grafana.png`
- [ ] `logs/cloud-joiner-leaver.txt`, `resources.txt`

## Phase 3: destroy (SPECS §11)

- [ ] `destroy.sh`, `verify-destroyed.sh` exit 0, `proof/phase3-destroy/verify-destroyed.txt`

## Phase 4: write-up

- [ ] `docs/PORTFOLIO.md`, `README.md`

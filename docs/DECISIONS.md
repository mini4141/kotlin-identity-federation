# Decisions

| Date | Decision | Reason |
|---|---|---|
| 2026-12-18 | Spring Boot 3.5.16 (Spring Security 6.5, Spring Authorization Server 1.5), Kotlin 2.2.21, Gradle 8.14.3 wrapper | SPECS asks for Spring Boot 3; 3.5 is the last 3.x line. Kotlin 2.2 is the newest line the Boot 3.5 Gradle plugin is tested with |
| 2026-12-18 | Go module declares `go 1.23`, built with the installed Go 1.27.4 (`GOTOOLCHAIN=local`) and in the `golang:1.23.12-alpine` image; OpenTelemetry Go 1.35.0, go-ldap 3.4.10, x/oauth2 0.27.0 | SPECS names Go 1.23; these are the newest library versions that still build with it |
| 2026-12-18 | Open Identity Platform images: OpenAM 16.1.4, OpenDJ 5.2.1, OpenIDM 7.2.0 (latest tags; all three start) | The open-source forks of ForgeRock AM, DS, IDM |
| 2026-12-18 | OpenAM is installed headlessly with its configurator tool and `ssoadm` (as in the project's own CI); `identity/openam/configure.sh` is idempotent and runs inside the container or pod | No UI clicks; the same script works on Docker and Kubernetes |
| 2026-12-18 | OpenAM must be configured before OpenDJ is seeded: its installer creates `ou=people` and `ou=groups` and fails if they exist | Found on the first run |
| 2026-12-18 | OpenAM default chain `hrChain` = DataStore + a Groovy Scripted module (`hr-only`) that allows only entries with an `employeeNumber`; admin logins use `authIndexValue=adminconsoleservice` | Groovy on the AM side with a real job: only HR-managed people get SAML assertions |
| 2026-12-18 | OpenIDM maps `system/hr/account` (CSV connector) straight to `system/ldap/account` (OpenDJ) with Groovy transforms; unlinked LDAP entries are ignored; leaver = `SOURCE_MISSING -> DELETE` | Simplest IDM setup that makes the directory follow HR |
| 2026-12-18 | The CSV folder is mounted read-write | The CSV connector refuses to start on a read-only file |
| 2026-12-18 | Every browser-facing name is `*.example.test` with the same ports locally and on AKS (`hub.example.test:9000`, `app.example.test:8081`, `openam.example.test:8080`); Playwright maps the names with Chromium `--host-resolver-rules`, curl with `--resolve` | Issuer, SAML entity IDs and redirect URIs are identical everywhere; no hosts-file edits, no DNS |
| 2026-12-18 | The sample app sends the browser to the public authorize URL but calls token, JWKS and userinfo on the internal service URL; the ID token issuer is still checked against the public issuer | No hairpin through the load balancer from inside the cluster |
| 2026-12-18 | Logins need an active hub (SCIM) account as well as valid credentials; SCIM delete or `active=false` deletes the person's `oauth2_authorization` rows | Makes provisioning meaningful and turns introspection inactive for a leaver |
| 2026-12-18 | The hub's SAML registration is loaded lazily from OpenAM's metadata URL; the hub has its own login page (`/login`) with the password form and a "Sign in with OpenAM" link | The hub starts before OpenAM is configured; Spring's generated page lists IdPs only once, at start |
| 2026-12-18 | Signing keys: `signing-key-N.pem` files; JWKS publishes all, the highest N signs (kid in the header) | Shows one rotation with both keys in JWKS |
| 2026-12-18 | Metrics through the OpenTelemetry API (`hub.logins`, `hub.tokens.issued`, `hub.scim.duration`; `scimsync.operations` from Go) -> OTLP collector -> Prometheus exporter -> Grafana | One pipeline for Java agent and Go SDK |
| 2026-12-18 | Grafana host port 3300 locally (3000 is taken on this PC) | Port clash |
| 2026-12-18 | Playwright 1.65.1 | Matches the chromium-1255 build already installed, so no browser download |
| 2026-12-18 | OpenAM data store DN cache off (`sun-idrepo-ldapv3-dncache-enabled=false`) and the identity caches off by JVM options | A leaver who rejoined could not sign in: OpenAM kept the deleted DN as missing (found on the second joiner-leaver run) |
| 2026-12-18 | Dependency-Check runs in CI with `NVD_API_KEY` when the secret exists, otherwise with a 16 s NVD delay and a cached data folder; the job is `continue-on-error` | The keyless NVD API refused the first run (rate limit); no public mirror exists |
| 2026-12-18 | Images go into kind with `docker save --platform linux/amd64 | ctr images import` | `kind load docker-image` fails on multi-platform images with Docker's containerd image store |
| 2026-12-18 | OpenAM gets a fixed ClusterIP (`openamClusterIP`: 10.96.100.100 on kind, 10.0.100.100 on AKS); pods map `openam.example.test` to it with `hostAliases` | The hub fetches IdP metadata by the public name without DNS records or hairpin traffic |
| 2026-12-18 | Secrets on AKS: Key Vault + Secrets Store CSI driver (AKS add-on identity, access policy `Get`), synced to the `idhub-secrets` Secret; signing keys mounted as files | Same env names as locally; Terraform copies `.local/.env` and `.local/keys` into Key Vault |
| 2026-12-18 | Log Analytics retention 30 days (the minimum for PerGB2018), daily cap 1 GB; the workspace is deleted with the resource group | The 1-day retention in the guardrails is not possible on this SKU |
| 2026-12-18 | gitlab-ci-local 4.78.0 runs in a `node:24-bookworm` container with the Docker socket (`scripts/gitlab-ci-local.sh`) | It needs rsync, which Git Bash lacks |
| 2026-12-18 | Terraform adds the Container Insights data collection rule and its association | With managed-identity auth the monitoring add-on ingests nothing without a DCR (found when Log Analytics stayed empty) |

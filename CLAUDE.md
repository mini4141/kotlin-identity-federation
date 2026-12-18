# CLAUDE.md — kotlin-identity-federation

These are the engineering rules for Claude Code on this repository. You work **fully autonomously**. Don't stop to ask the user questions. When something is ambiguous, pick the simplest option that keeps every stack item in §2 covered. Record it in `docs/DECISIONS.md` (one line: date, decision, reason) and keep going. Read `SPECS.md` end to end before writing any code. It is the source of truth for features, architecture and proof.

## 1. Project at a glance

| | |
|---|---|
| Project | Kotlin Identity Federation Hub: a Kotlin identity hub on AKS that issues OIDC tokens, brokers SAML 2.0 logins, provisions users over SCIM 2.0 and runs the open-source ForgeRock-lineage stack (OpenAM, OpenDJ, OpenIDM) |
| Repo | public GitHub repo `kotlin-identity-federation`. `origin` is already configured and the default branch is `main` |
| Target role | Staff backend developer for identity and access management (JVM and Kotlin, OAuth 2.0, OIDC, SAML 2.0, SCIM 2.0, Go, PostgreSQL, Kubernetes, OpenTelemetry, Grafana, secure development), and a DevOps engineer for a ForgeRock or Ping-style identity platform (AM, DS, IDM on containers and Kubernetes, JVM scripting, GitLab CI) |
| Pitch | Companies need one login across apps that speak different protocols, and users must appear and disappear everywhere when HR says so. A Kotlin hub acts as the OIDC provider, accepts SAML assertions from OpenAM, exposes SCIM 2.0 for provisioning into OpenDJ, and OpenIDM reconciles an HR feed. The one provable behaviour is a user created in the HR file who can log in to a sample app by SAML and OIDC within one reconcile, and is locked out everywhere after removal. |
| Cloud | Azure |
| Priority | **Breadth of the tech stack beats depth of business logic.** Every technology in §2 must appear in running code and be visible in the proof. Full validation, edge cases and complete domain rules are out of scope. |

## 2. Mandatory tech stack

| Area | Technology |
|---|---|
| Languages | Kotlin 2 on JVM 21, Go 1.23 (SCIM sync CLI), Groovy (OpenIDM mapping and OpenAM scripts), Bash |
| Framework | Spring Boot 3: Spring Authorization Server (OIDC provider), Spring Security SAML 2.0 service provider, Spring LDAP, Gradle |
| Identity standards | OAuth 2.0 (auth code with PKCE, client credentials), OIDC (discovery, JWKS, ID tokens), SAML 2.0, SCIM 2.0 (Users and Groups) |
| Identity platform | OpenAM (access management, SAML IdP), OpenDJ (LDAP directory service), OpenIDM (identity management, CSV reconciliation) from the Open Identity Platform community images, the open-source forks of ForgeRock AM, DS and IDM |
| Data | PostgreSQL 16 (clients, sessions, audit log), Flyway |
| Observability | OpenTelemetry (Java agent and Go SDK, OTLP collector), Prometheus, Grafana (logins per protocol, provisioning latency) |
| Security checks | Threat model in `docs/`, Trivy image scan and OWASP Dependency-Check in CI |
| Platform | Docker, Kubernetes (kind locally, AKS in the cloud), Helm |
| Cloud services | AKS, ACR, Azure Database for PostgreSQL Flexible Server, Key Vault, Log Analytics |
| IaC and CI | Terraform (azurerm), GitHub Actions, a `.gitlab-ci.yml` with the same stages run locally with gitlab-ci-local |
| Docs | Markdown, Mermaid |

Don't swap an item for an alternative. If a library is unavailable or broken, use the closest equivalent and log the swap in `docs/DECISIONS.md`.

## 3. Environment

- The host is a **Windows 11 PC**. Claude Code's shell is Git Bash, and the container runtime is Docker Desktop (WSL2 backend). Write automation as POSIX `bash` scripts under `scripts/` and use forward-slash paths. Add a `.gitattributes` with `* text=auto eol=lf` so scripts keep LF line endings.
- Prerequisites: JDK 21 with Gradle (wrapper), Go 1.23, Docker Desktop, kind, kubectl, Helm, Terraform, Azure CLI, gitlab-ci-local (npm). If one is missing, install it with `winget` or the official installer and record the version in `docs/DECISIONS.md`.
- The `gh` CLI is logged in to the owner's GitHub account. The AWS CLI v2 and Azure CLI are installed.
- Don't use Bitnami charts or images (their free catalogue has been retired). Use official upstream images and charts.

## 4. Cloud account rules

- Subscription: the one shown by `az account show`. Start Phase 2 with `az account show`. If it fails or shows no subscription, stop and write the reason at the top of `PROGRESS.md` (the owner must run `az login`). Pass `--subscription <id>` explicitly in every script.
- Region: **`southeastasia`**. Everything lives in one resource group **`rg-kotlin-identity-federation`**, created by IaC.
- Tag the group and every resource with `Project=kotlin-identity-federation`, `Ephemeral=true`, `ManagedBy=<tool>` and `Owner=alvieirvansyah`.
- Use Azure only. Where a requirement names another hyperscaler, use the equivalent stated in `SPECS.md`.
- IaC: Terraform (`infra/`). Don't create resources by hand in the console: every cloud resource comes from code in `infra/`. Keep IaC state local and gitignored.
- Deployment runs **from this PC via scripts** (`scripts/deploy.sh`, `scripts/destroy.sh`). GitHub Actions only builds and tests, and never holds cloud credentials.

## 5. Phases and gates

Work strictly in order. A phase is done only when its proof exists (§8) and its items are ticked in `PROGRESS.md`. Commit and push at the end of every phase.

1. **Phase 0, scaffold.** Set up the repo layout from `SPECS.md` §4. Create `README.md`, `PROGRESS.md` (copy every checklist item from `SPECS.md` §2 and §9–§11 into it), `docs/DECISIONS.md`, `.gitignore`, `.gitattributes`, `.env.example` and the CI workflow.
2. **Phase 1, local.** Build every feature in `SPECS.md` §5. Everything runs on this PC with Docker and local tooling, and makes **no cloud calls**: use the local stand-ins listed in `SPECS.md`. Run the full test suite, then capture proof into `proof/phase1-local/`. Phase 1 counts as "ready for next" only when `scripts/test-all.sh` is green, the CI run on `main` is green, and the proof index is complete.
3. **Phase 2, cloud showcase.** Deploy with `scripts/deploy.sh`, run the smoke/e2e tests against the cloud endpoints and capture proof into `proof/phase2-cloud/`. Keep the stack alive only as long as capturing takes, with a target of **under 2 hours**.
4. **Phase 3, destroy.** Right after capturing, run `scripts/destroy.sh` and then `scripts/verify-destroyed.sh`, and save the output to `proof/phase3-destroy/`. This phase is **mandatory even if Phase 2 partly failed**. Never end a session with cloud resources running.
5. **Phase 4, write-up.** Write `docs/PORTFOLIO.md`. It needs the problem, an architecture diagram (Mermaid), a stack → requirement table, the key screenshots (relative links into `proof/`), what was hard, the approximate cloud cost and how to reproduce. This file becomes a technical page on alvieirvansyah.com.

## 6. Engineering rules

- Keep it simple and conventional: idiomatic layout for each language, small modules, no premature abstraction, no dead code.
- Configure through environment variables, with a committed `.env.example`. Real `.env` files are gitignored.
- **Never commit secrets.** That includes credentials, IaC state, `.terraform/`, `cdk.out/`, kubeconfigs, private keys and certificates. Generate local dev keys and certs into a gitignored `.local/` folder.
- Every HTTP service exposes a health endpoint (`/healthz` or the framework idiom) and logs structured JSON to stdout.
- Pin versions: commit lockfiles and pin container images to at least a minor tag.
- Use one command for each job:
  - `scripts/dev-up.sh` starts everything locally and `scripts/dev-down.sh` stops it.
  - `scripts/seed.sh` loads demo data. Start-up may run it automatically so that demos never start empty.
  - `scripts/test-all.sh` runs every test layer.
  - `scripts/capture-proof.sh <phase>` captures the proof for a phase.
- Keep `README.md` current. It covers what the project is, the architecture diagram, a quickstart, deploy/destroy, a link to `proof/README.md` and `docs/PORTFOLIO.md`, and the CI badge.
- Leave the machine as you found it: when the work ends, remove this project's containers, volumes, images, kind clusters, build output and the cache growth, as in `guide/OPERATIONS-GUIDE.md` ("Disk stays the same"). Keep source, `proof/` and `docs/`.
- Don't put any hiring company's name anywhere in the repo. Describe the target role generically.
- `docs/AI_USAGE.md`: briefly note how AI coding tools were used and how their output was reviewed and tested.

## 7. Testing rules

- Tests are **shallow by design**: one happy-path test per feature or flow is enough. Don't write exhaustive validation or edge-case tests.
- Required layers: Kotlin unit tests (JUnit 5, MockK), Spring Boot integration tests with Testcontainers (PostgreSQL, OpenDJ), a SCIM 2.0 conformance smoke (create, patch, filter, delete), Go tests for the sync CLI, and a Playwright end-to-end login through SAML and OIDC; the headline joiner-leaver test runs on kind and on AKS.
- `scripts/test-all.sh` runs every local layer and exits non-zero on failure. CI runs every layer that doesn't need the cloud.
- Save test output as files (JUnit XML, an HTML report or a plain log) under the current phase's `proof/.../tests/`.

## 8. Proof rules

Proof is the deliverable. Use this folder layout:

```
proof/
  README.md                 # index: each artifact on one line, with what it proves
  phase1-local/
    screenshots/            # PNG, named NN-what-it-shows.png
    logs/                   # captured service logs and CLI output
    tests/                  # test reports
  phase2-cloud/
    screenshots/  logs/  tests/
    resources.txt           # deployed cloud resources (from IaC outputs / describe calls)
  phase3-destroy/
    verify-destroyed.txt
```

- Capture screenshots with a script (`scripts/capture-proof.sh`, driving Playwright headless), never by hand, so they can be reproduced. The screenshots listed in `SPECS.md` are the minimum.
- There is no cloud console login, so render cloud-side visuals from the CLI (metric graph images where the CLI offers them, otherwise `describe`/`list` output saved as logs).
- Before saving logs or CLI output, redact account/subscription/project IDs, access keys, tokens, passwords and the deployer's public IP.
- Proof must show the system **working**, with real data flowing through it, and not just "deployed".

## 9. Cost and safety guardrails

- Use the smallest viable sizes: AKS with two Standard_FX2ms_v2 nodes (the only AKS size this subscription allows in southeastasia), PostgreSQL Flexible Server GP_Standard_D2ds_v4 (smaller SKUs are refused here), ACR Basic, Key Vault standard; OpenAM, OpenDJ and OpenIDM run as single pods.
- **No NAT gateways or firewall appliances.** Also no HA or multi-zone databases, provisioned IOPS, reserved capacity, domains, or Marketplace subscriptions.
- Databases: delete protection off, skip the final snapshot, minimal backup retention. Buckets and registries are force-destroyable. Log retention 1 day, created by IaC so it is destroyed with it.
- Public app endpoints are fine for the showcase. Keep databases private. Don't open SSH or database ports to the internet and don't use SSH at all.
- Don't send real emails or SMS, and don't call paid third-party APIs. Anything external is mocked unless `SPECS.md` says otherwise.
- `scripts/destroy.sh` must be idempotent and safe to re-run. It first removes anything that would block the destroy (uninstall Helm releases and LoadBalancer services, scale to 0, empty ACR, purge the Key Vault after the group is deleted).
- `scripts/verify-destroyed.sh` checks `az group exists -n rg-kotlin-identity-federation` is false and runs the specific checks in `SPECS.md` §11. It exits non-zero if anything billable remains. Tag/label indexes can lag by minutes, so confirm each hit with a direct describe call before failing.

## 10. Git and CI

- Use Conventional Commits (`feat:`, `fix:`, `test:`, `docs:`, `infra:`, `chore:`). Commit small and often, and push to `origin main` at least at the end of every phase.
- `.github/workflows/ci.yml` runs build, lint and the cloud-free tests on every push and pull request. Keep it green.
- Never force-push `main`. Never commit build output, dependency folders (`node_modules`, `target`, `bin`, `obj`, `.venv`) or state files.

## 11. Project-specific rules

- Headline (joiner and leaver): add a row to `hr/employees.csv`; OpenIDM reconciles it into OpenDJ, the Go CLI provisions it into the hub over SCIM, and the user logs in to the sample app by SAML (OpenAM IdP) and by OIDC. Remove the row; after the next reconcile both logins fail and the access token is rejected at introspection.
- The hub is the only OIDC provider; OpenAM is the SAML IdP. The hub maps SAML attributes to OIDC claims with one documented mapping table.
- SCIM endpoints follow RFC 7643/7644 for the operations in the spec only; filters support `userName eq` and nothing more.
- Secrets (signing keys, LDAP bind password, client secrets) come from Key Vault in the cloud and from a gitignored `.local/` folder locally; rotate the signing key once and show both keys in JWKS.
- If an Open Identity Platform image does not start, pin an older tag; if one product cannot run at all, keep the other two and log the gap in `docs/DECISIONS.md` and `PROGRESS.md`.
- This subscription only offers FX-series VMs for AKS and refuses small PostgreSQL SKUs in southeastasia; use the sizes in §9 first.

## 12. Definition of done

- [ ] Every stack item in §2 is used in running code. Cross-check with the coverage matrix in `SPECS.md` §2 and tick each row in `PROGRESS.md`.
- [ ] Phase 1 proof is complete, and all tests are green locally and in CI.
- [ ] Phase 2 proof is complete: cloud screenshots, a cloud test run and the resource list.
- [ ] Phase 3: everything is destroyed and `verify-destroyed.txt` shows nothing billable left.
- [ ] `docs/PORTFOLIO.md` and `README.md` are written, and everything is committed and pushed.

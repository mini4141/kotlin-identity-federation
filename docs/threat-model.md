# Threat model and secure development

Scope: the hub (OIDC provider, SAML SP, SCIM API), the sample app, scimsync, OpenAM, OpenDJ, OpenIDM, PostgreSQL, on Docker and AKS. Method: STRIDE per trust boundary, then the controls in the code and the pipeline.

## Trust boundaries

```mermaid
flowchart LR
  B[Browser] -- "HTTP: login, SAML POST, OIDC redirects" --> HUB[Hub]
  B --> AM[OpenAM]
  APP[Sample app] -- back channel --> HUB
  CLI[scimsync] -- "SCIM + client credentials" --> HUB
  HUB -- LDAP --> DJ[(OpenDJ)]
  AM -- LDAP --> DJ
  IDM[OpenIDM] -- LDAP --> DJ
  HUB --> PG[(PostgreSQL)]
  KV[Key Vault] -. CSI .-> HUB
```

## STRIDE

| Threat | Where | Control in this repo | Gap / next step |
|---|---|---|---|
| Spoofing: forged SAML assertion | SAML ACS | OpenSAML verifies the IdP signature against the certificate in OpenAM metadata; principal from the signed `uid` attribute | Metadata is fetched over plain HTTP inside the cluster; pin the IdP certificate or use HTTPS in production |
| Spoofing: stolen client secret | token endpoint | Secrets random per environment, from `.local/` or Key Vault, stored bcrypt-hashed in `oauth2_registered_client` | Use `private_key_jwt` for service clients |
| Spoofing: authorization code interception | `/oauth2/authorize` | PKCE required for `sample-app` (`requireProofKey`), exact redirect URI | |
| Tampering: token forgery | JWT | RS256, keys in Key Vault, `kid` header, rotation with both keys in JWKS | Automate rotation and retire old keys |
| Tampering: CSRF on login | `/login` | Spring Security CSRF token on the form; only the SAML ACS is exempt (signed POST from the IdP) | |
| Repudiation | logins, tokens, SCIM | `audit_event` row for every login (protocol, outcome, IP), token issue and SCIM change | Ship audit rows to Log Analytics |
| Information disclosure | transport | Public endpoints are plain HTTP for the showcase | TLS on every public endpoint (cert-manager or Application Gateway) |
| Information disclosure | secrets | Nothing secret in git; `.local/` gitignored; Key Vault + CSI on AKS; proof redacted (tokens, passwords) | |
| Denial of service / brute force | `/login`, OpenAM | Prometheus alert `BruteForceLoginFailures` (5 failures a minute) proven with `scripts/brute-force.sh` | Add lockout or rate limiting at the edge |
| Elevation: leaver keeps access | all | Login needs an active SCIM account; deleting it removes every authorization (introspection inactive); OpenAM Groovy `hr-only` refuses entries without `employeeNumber` | JWT access tokens stay valid at resource servers that do not introspect until they expire (15 min); keep lifetimes short |
| Elevation: SCIM abuse | `/scim/v2` | Bearer token with scope `scim` only from the `scimsync` client | |

## Pipeline controls

- **Trivy** scans every image in CI (`images-and-scan` job) and locally (`proof/phase1-local/logs/trivy.txt`).
- **OWASP Dependency-Check** runs in CI (`dependency-check` job). Without an NVD API key, the NVD download is rate-limited, so the job reports but does not block.
- Tests in every layer run on each push. Images run as non-root users and are pinned to minor tags.

## Triage of open findings (2026-12-18)

| Finding | Component | Decision |
|---|---|---|
| CVE-2026-47884, CVE-2026-47890 (CRITICAL) | `spring-webmvc` 6.2.19 in hub and sample app | Fixed only in Spring Framework 7 (Spring Boot 4). The spec pins Spring Boot 3, so they are accepted for this demo. Upgrading to Boot 4 is the fix |
| Tomcat CVEs | `tomcat-embed-core` | Fixed: overridden to 10.1.59 |
| BouncyCastle CVEs | `bcprov-jdk18on` 1.72 (via OpenSAML) | Fixed: constrained to 1.85; SAML login re-tested |
| Alpine OS packages | base image | Fixed: `apk upgrade` at build |
| CVE-2025-68121 (stdlib), CVE-2026-33186 (grpc) | scimsync | The spec pins Go 1.23, and the fixes need Go 1.24+. scimsync is an internal CLI with no listening port. Accepted; moving to Go 1.25 is the fix |
| Dependency-Check (CI, `logs/dependency-check-ci.txt`) | first run scanned every Gradle configuration, including the Kotlin compiler | Now limited to `runtimeClasspath`; BouncyCastle `bcpkix`/`bcutil` also constrained to 1.85; remaining matches overlap the Trivy list above |
| OpenAM, OpenDJ, OpenIDM images | upstream | Not rebuilt here; watched through upstream releases |

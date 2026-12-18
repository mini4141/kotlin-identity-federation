# Claim mapping

The hub turns directory attributes into OIDC claims with one table (`hub/src/main/kotlin/dev/alvie/idhub/claims/ClaimMapping.kt`). The same table serves both login paths: SAML assertions from OpenAM carry OpenDJ attributes (the IdP `attributeMap` in `identity/openam/configure.sh`), and LDAP logins read the same attributes from OpenDJ.

| OpenDJ / SAML attribute | OIDC claim | Notes |
|---|---|---|
| `uid` | `preferred_username` | Also the `sub` and the SAML principal name (taken from the `uid` attribute, not the transient NameID) |
| `cn` | `name` | Built by the OpenIDM Groovy transform `displayName.groovy` |
| `mail` | `email` | Lower-cased by `mail.groovy` |
| `employeeNumber` | `employee_number` | Marks an HR-managed person; the OpenAM Groovy script `hr-only` refuses entries without it |
| (login path) | `idp` | `openam-saml` or `opendj-ldap` |

Claims go into both the ID token and the access token, so introspection shows them too.

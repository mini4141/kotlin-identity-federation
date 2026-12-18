# Domain model: organisations and identities

```mermaid
erDiagram
  HR_RECORD ||--o| DIRECTORY_ENTRY : "reconciled by OpenIDM (hr_ldap)"
  DIRECTORY_ENTRY ||--o| HUB_ACCOUNT : "provisioned by scimsync (SCIM 2.0)"
  HUB_ACCOUNT }o--o{ HUB_GROUP : member
  HUB_GROUP ||--|| DIRECTORY_GROUP : "mirrored to ou=groups"
  HUB_ACCOUNT ||--o{ AUTHORIZATION : "tokens (revoked on leave)"
  CLIENT ||--o{ AUTHORIZATION : "issued to"
  HUB_ACCOUNT ||--o{ AUDIT_EVENT : actor
```

| Concept | Where it lives | Owner (system of record) |
|---|---|---|
| HR record | `hr/employees.csv` (uid, names, email, employeeNumber, department) | HR |
| Directory entry | OpenDJ `uid=<uid>,ou=people,dc=example,dc=com` (`inetOrgPerson`) | OpenIDM, from HR; the hub only creates entries for SCIM users HR does not know (`description: hub-provisioned`) |
| Hub account | PostgreSQL `scim_user` (`externalId` = employeeNumber) | The hub; created and deleted over SCIM |
| Group | PostgreSQL `scim_group` and `scim_group_member`; OpenDJ `cn=<name>,ou=groups` (`groupOfUniqueNames`); every active account is in `hub-users` | The hub |
| Client | `oauth2_registered_client`: `sample-app` (code + PKCE), `scimsync` (scope `scim`), `reporting-service` (scope `reports.read`) | The hub |
| Authorization | `oauth2_authorization` (codes, access, refresh and ID tokens) | The hub; deleted when the account is deleted or deactivated |
| Audit event | `audit_event(ts, actor, action, protocol, outcome, ip)` | The hub |

Lifecycle: **joiner** = new HR row, reconcile creates the entry, `scimsync push` creates the account, both logins work. **Leaver** = row removed, reconcile deletes the entry (`SOURCE_MISSING -> DELETE`), `scimsync push` deletes the account and its authorizations, logins fail and introspection says `active: false`. A login needs both valid credentials and an active hub account.

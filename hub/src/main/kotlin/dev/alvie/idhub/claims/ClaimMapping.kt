package dev.alvie.idhub.claims

/**
 * The one mapping table from directory / SAML attribute names to OIDC claims (documented in docs/claim-mapping.md).
 * SAML assertions from OpenAM and LDAP entries from OpenDJ carry the same attribute names, so both protocols
 * end in the same ID token.
 */
object ClaimMapping {
    val TABLE: Map<String, String> = linkedMapOf(
        "uid" to "preferred_username",
        "cn" to "name",
        "mail" to "email",
        "employeeNumber" to "employee_number",
    )

    fun map(attributes: Map<String, List<Any?>>): Map<String, Any> =
        TABLE.mapNotNull { (attr, claim) ->
            attributes[attr]?.firstOrNull()?.toString()?.takeIf { it.isNotBlank() }?.let { claim to it }
        }.toMap()
}

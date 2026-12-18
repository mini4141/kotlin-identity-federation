package dev.alvie.idhub

import dev.alvie.idhub.claims.ClaimMapping
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class ClaimMappingTest {
    @Test
    fun `SAML or LDAP attributes map to OIDC claims through the one table`() {
        val claims = ClaimMapping.map(
            mapOf("uid" to listOf("asmith"), "cn" to listOf("Alice Smith"), "mail" to listOf("alice@example.test"),
                "employeeNumber" to listOf("1001"), "unrelated" to listOf("x")),
        )
        assertEquals(
            mapOf("preferred_username" to "asmith", "name" to "Alice Smith", "email" to "alice@example.test", "employee_number" to "1001"),
            claims,
        )
    }
}

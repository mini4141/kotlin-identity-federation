package dev.alvie.idhub

import dev.alvie.idhub.scim.ScimException
import dev.alvie.idhub.scim.ScimFilter
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows

class ScimFilterTest {
    @Test
    fun `parses userName eq and rejects anything else`() {
        assertEquals("jdoe", ScimFilter.userNameEq("""userName eq "jdoe""""))
        assertEquals(400, assertThrows<ScimException> { ScimFilter.userNameEq("""emails co "x"""") }.status)
    }
}

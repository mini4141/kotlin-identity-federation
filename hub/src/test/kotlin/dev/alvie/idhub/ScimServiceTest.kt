package dev.alvie.idhub

import dev.alvie.idhub.directory.Directory
import dev.alvie.idhub.scim.ScimService
import dev.alvie.idhub.scim.ScimStore
import dev.alvie.idhub.scim.UserRow
import io.mockk.every
import io.mockk.mockk
import io.mockk.verify
import org.junit.jupiter.api.Test
import java.util.UUID

class ScimServiceTest {
    private val store = mockk<ScimStore>(relaxed = true)
    private val directory = mockk<Directory>(relaxed = true)
    private val service = ScimService(store, directory)

    @Test
    fun `deleting a user revokes its tokens and removes it from the directory group`() {
        val id = UUID.randomUUID()
        every { store.user(id) } returns UserRow(id, "jdoe", "1003", "Jane Doe", null, true)
        every { store.groupsOf(id) } returns emptyList()

        service.deleteUser(id)

        verify { store.revokeAuthorizations("jdoe") }
        verify { directory.removeMember(ScimService.HUB_USERS, "jdoe") }
        verify { directory.deletePersonIfHubOwned("jdoe") }
    }
}

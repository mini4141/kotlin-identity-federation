package dev.alvie.idhub.scim

import dev.alvie.idhub.directory.Directory
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.util.UUID

/** SCIM operations; every change is mirrored to OpenDJ (people and ou=groups) through Spring LDAP. */
@Service
class ScimService(private val store: ScimStore, private val directory: Directory) {

    @Transactional
    fun createUser(u: ScimUser): UserRow {
        if (store.userByName(u.userName) != null) throw ScimException(409, "userName ${u.userName} exists", "uniqueness")
        val row = UserRow(UUID.randomUUID(), u.userName, u.externalId, u.displayName, u.emails?.firstOrNull()?.value, u.active)
        store.insertUser(row)
        directory.ensurePerson(row.userName, row.displayName, row.email)
        if (row.active) directory.addMember(HUB_USERS, row.userName)
        return row
    }

    fun user(id: UUID): UserRow = store.user(id) ?: throw ScimException(404, "User $id not found")

    @Transactional
    fun patchUser(id: UUID, patch: PatchRequest): UserRow {
        val row = user(id)
        patch.operations.forEach { op ->
            val active = when {
                op.path.equals("active", true) -> op.value?.asBoolean()
                op.path == null && op.value?.has("active") == true -> op.value.get("active").asBoolean()
                else -> throw ScimException(400, "only 'active' can be patched", "invalidPath")
            }
            if (active != null) setActive(row, active)
        }
        return user(id)
    }

    private fun setActive(row: UserRow, active: Boolean) {
        store.setActive(row.id, active)
        if (active) directory.addMember(HUB_USERS, row.userName) else {
            directory.removeMember(HUB_USERS, row.userName)
            store.revokeAuthorizations(row.userName)
        }
    }

    @Transactional
    fun deleteUser(id: UUID) {
        val row = user(id)
        store.groupsOf(id).forEach { directory.removeMember(it.displayName, row.userName) }
        store.deleteUser(id)
        store.revokeAuthorizations(row.userName)
        directory.removeMember(HUB_USERS, row.userName)
        directory.deletePersonIfHubOwned(row.userName)
    }

    @Transactional
    fun createGroup(g: ScimGroup): GroupRow {
        val row = GroupRow(UUID.randomUUID(), g.displayName)
        store.insertGroup(row)
        directory.ensureGroup(row.displayName)
        g.members.orEmpty().forEach { addMember(row, UUID.fromString(it.value)) }
        return row
    }

    fun group(id: UUID): GroupRow = store.group(id) ?: throw ScimException(404, "Group $id not found")

    @Transactional
    fun patchGroup(id: UUID, patch: PatchRequest): GroupRow {
        val g = group(id)
        patch.operations.forEach { op ->
            when (op.op.lowercase()) {
                "add" -> op.value?.forEach { addMember(g, UUID.fromString(it.get("value").asText())) }
                "remove" -> memberIds(op).forEach { uid ->
                    store.user(uid)?.let { directory.removeMember(g.displayName, it.userName) }
                    store.removeMember(g.id, uid)
                }
                else -> throw ScimException(400, "unsupported op ${op.op}", "invalidSyntax")
            }
        }
        return g
    }

    private fun memberIds(op: PatchOperation): List<UUID> {
        Regex("""members\[value eq "([^"]+)"]""").find(op.path ?: "")?.let { return listOf(UUID.fromString(it.groupValues[1])) }
        return op.value?.map { UUID.fromString(it.get("value").asText()) } ?: emptyList()
    }

    private fun addMember(g: GroupRow, userId: UUID) {
        val u = store.user(userId) ?: throw ScimException(400, "member $userId not found", "invalidValue")
        store.addMember(g.id, u.id)
        directory.addMember(g.displayName, u.userName)
    }

    @Transactional
    fun deleteGroup(id: UUID) {
        val g = group(id)
        store.deleteGroup(id)
        directory.deleteGroup(g.displayName)
    }

    companion object { const val HUB_USERS = "hub-users" }
}

package dev.alvie.idhub.scim

import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.jdbc.core.RowMapper
import org.springframework.stereotype.Repository
import java.util.UUID

data class UserRow(val id: UUID, val userName: String, val externalId: String?, val displayName: String?, val email: String?, val active: Boolean)
data class GroupRow(val id: UUID, val displayName: String)

@Repository
class ScimStore(private val jdbc: JdbcTemplate) {
    private val userMapper = RowMapper { rs, _ ->
        UserRow(rs.getObject("id", UUID::class.java), rs.getString("user_name"), rs.getString("external_id"),
            rs.getString("display_name"), rs.getString("email"), rs.getBoolean("active"))
    }
    private val groupMapper = RowMapper { rs, _ -> GroupRow(rs.getObject("id", UUID::class.java), rs.getString("display_name")) }

    fun insertUser(u: UserRow) = jdbc.update(
        "insert into scim_user(id, user_name, external_id, display_name, email, active) values (?,?,?,?,?,?)",
        u.id, u.userName, u.externalId, u.displayName, u.email, u.active,
    )
    fun user(id: UUID): UserRow? = jdbc.query("select * from scim_user where id = ?", userMapper, id).firstOrNull()
    fun userByName(name: String): UserRow? = jdbc.query("select * from scim_user where lower(user_name) = lower(?)", userMapper, name).firstOrNull()
    fun users(): List<UserRow> = jdbc.query("select * from scim_user order by user_name", userMapper)
    fun setActive(id: UUID, active: Boolean) = jdbc.update("update scim_user set active = ?, last_modified = now() where id = ?", active, id)
    fun deleteUser(id: UUID) = jdbc.update("delete from scim_user where id = ?", id)

    fun insertGroup(g: GroupRow) = jdbc.update("insert into scim_group(id, display_name) values (?,?)", g.id, g.displayName)
    fun group(id: UUID): GroupRow? = jdbc.query("select * from scim_group where id = ?", groupMapper, id).firstOrNull()
    fun groups(): List<GroupRow> = jdbc.query("select * from scim_group order by display_name", groupMapper)
    fun deleteGroup(id: UUID) = jdbc.update("delete from scim_group where id = ?", id)
    fun addMember(group: UUID, user: UUID) = jdbc.update("insert into scim_group_member values (?,?) on conflict do nothing", group, user)
    fun removeMember(group: UUID, user: UUID) = jdbc.update("delete from scim_group_member where group_id = ? and user_id = ?", group, user)
    fun members(group: UUID): List<UserRow> = jdbc.query(
        "select u.* from scim_user u join scim_group_member m on m.user_id = u.id where m.group_id = ?", userMapper, group)
    fun groupsOf(user: UUID): List<GroupRow> = jdbc.query(
        "select g.* from scim_group g join scim_group_member m on m.group_id = g.id where m.user_id = ?", groupMapper, user)

    /** Leaver / deactivation: every authorization of the person disappears, so introspection answers inactive. */
    fun revokeAuthorizations(principal: String): Int =
        jdbc.update("delete from oauth2_authorization where lower(principal_name) = lower(?)", principal)

    fun isActiveUser(userName: String): Boolean = userByName(userName)?.active == true
}

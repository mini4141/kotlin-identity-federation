package dev.alvie.idhub.directory

import org.springframework.ldap.NameAlreadyBoundException
import org.springframework.ldap.core.AttributesMapper
import org.springframework.ldap.core.DirContextAdapter
import org.springframework.ldap.core.LdapTemplate
import org.springframework.ldap.query.LdapQueryBuilder.query
import org.springframework.ldap.support.LdapNameBuilder
import org.springframework.stereotype.Component
import javax.naming.directory.Attributes
import javax.naming.directory.BasicAttribute
import javax.naming.directory.DirContext
import javax.naming.directory.ModificationItem
import javax.naming.ldap.LdapName

/** OpenDJ access through Spring LDAP: people under ou=people, groups (groupOfUniqueNames) under ou=groups. */
@Component
class Directory(private val ldap: LdapTemplate) {
    private val base = "dc=example,dc=com"

    fun personDn(uid: String): LdapName = LdapNameBuilder.newInstance().add("ou", "people").add("uid", uid).build()
    private fun groupDn(cn: String): LdapName = LdapNameBuilder.newInstance().add("ou", "groups").add("cn", cn).build()
    private fun absolute(dn: LdapName) = "$dn,$base"

    fun findPerson(uid: String): Map<String, List<Any?>>? =
        ldap.search(
            query().base("ou=people").where("uid").`is`(uid),
            AttributesMapper { attrs: Attributes ->
                listOf("uid", "cn", "mail", "employeeNumber", "description").associateWith { name ->
                    attrs.get(name)?.all?.toList() ?: emptyList()
                }
            },
        ).firstOrNull()

    /** Users provisioned over SCIM that HR does not know get a directory entry marked as hub-provisioned. */
    fun ensurePerson(uid: String, displayName: String?, email: String?) {
        if (findPerson(uid) != null) return
        val ctx = DirContextAdapter(personDn(uid))
        ctx.setAttributeValues("objectClass", arrayOf("top", "person", "organizationalPerson", "inetOrgPerson"))
        ctx.setAttributeValue("uid", uid)
        ctx.setAttributeValue("cn", displayName ?: uid)
        ctx.setAttributeValue("sn", displayName?.substringAfterLast(' ') ?: uid)
        email?.let { ctx.setAttributeValue("mail", it) }
        ctx.setAttributeValue("description", HUB_OWNED)
        ldap.bind(ctx)
    }

    fun deletePersonIfHubOwned(uid: String) {
        val p = findPerson(uid) ?: return
        if (p["description"]?.contains(HUB_OWNED) == true) ldap.unbind(personDn(uid))
    }

    fun ensureGroup(cn: String) {
        val ctx = DirContextAdapter(groupDn(cn))
        ctx.setAttributeValues("objectClass", arrayOf("top", "groupOfUniqueNames"))
        ctx.setAttributeValue("cn", cn)
        try { ldap.bind(ctx) } catch (_: NameAlreadyBoundException) { }
    }

    fun deleteGroup(cn: String) = runCatching { ldap.unbind(groupDn(cn)) }

    fun addMember(group: String, uid: String) = modifyMember(group, uid, DirContext.ADD_ATTRIBUTE)
    fun removeMember(group: String, uid: String) = modifyMember(group, uid, DirContext.REMOVE_ATTRIBUTE)

    private fun modifyMember(group: String, uid: String, op: Int) {
        ensureGroup(group)
        runCatching {
            ldap.modifyAttributes(groupDn(group), arrayOf(ModificationItem(op, BasicAttribute("uniqueMember", absolute(personDn(uid))))))
        } // already a member / not a member: nothing to do
    }

    fun groupMembers(cn: String): List<String> =
        ldap.search(query().base("ou=groups").where("cn").`is`(cn), AttributesMapper { a: Attributes ->
            a.get("uniqueMember")?.all?.toList()?.map { it.toString() } ?: emptyList()
        }).flatten()

    companion object { const val HUB_OWNED = "hub-provisioned" }
}

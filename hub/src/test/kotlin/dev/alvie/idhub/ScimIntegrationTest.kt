package dev.alvie.idhub

import dev.alvie.idhub.directory.Directory
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.testcontainers.service.connection.ServiceConnection
import org.springframework.security.core.authority.SimpleGrantedAuthority
import org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt
import org.springframework.test.context.DynamicPropertyRegistry
import org.springframework.test.context.DynamicPropertySource
import org.springframework.test.web.servlet.MockMvc
import org.springframework.test.web.servlet.delete
import org.springframework.test.web.servlet.get
import org.springframework.test.web.servlet.post
import org.testcontainers.containers.GenericContainer
import org.testcontainers.containers.PostgreSQLContainer
import org.testcontainers.containers.wait.strategy.Wait
import org.testcontainers.junit.jupiter.Container
import org.testcontainers.junit.jupiter.Testcontainers
import java.nio.file.Files
import java.security.KeyPairGenerator
import java.time.Duration
import java.util.Base64

/** SCIM create and delete against real PostgreSQL and OpenDJ containers. */
@SpringBootTest
@AutoConfigureMockMvc
@Testcontainers
class ScimIntegrationTest(@Autowired val mvc: MockMvc, @Autowired val directory: Directory) {

    companion object {
        private const val LDAP_PASSWORD = "it-password"

        @Container @ServiceConnection
        val postgres = PostgreSQLContainer("postgres:16.11-alpine")

        @Container
        val opendj: GenericContainer<*> = GenericContainer("openidentityplatform/opendj:5.2.1")
            .withEnv(mapOf("ROOT_PASSWORD" to LDAP_PASSWORD, "ADD_BASE_ENTRY" to "--addBaseEntry", "BASE_DN" to "dc=example,dc=com"))
            .withExposedPorts(1389)
            .waitingFor(Wait.forHealthcheck().withStartupTimeout(Duration.ofMinutes(4)))

        @JvmStatic
        @DynamicPropertySource
        fun props(r: DynamicPropertyRegistry) {
            val ldif = "dn: ou=people,dc=example,dc=com\nobjectClass: organizationalUnit\nou: people\n\n" +
                "dn: ou=groups,dc=example,dc=com\nobjectClass: organizationalUnit\nou: groups\n"
            opendj.execInContainer("sh", "-c",
                "printf '$ldif' | /opt/opendj/bin/ldapmodify -h localhost -p 1389 -D 'cn=Directory Manager' -w $LDAP_PASSWORD -a")
            r.add("spring.ldap.urls") { "ldap://${opendj.host}:${opendj.getMappedPort(1389)}" }
            r.add("spring.ldap.password") { LDAP_PASSWORD }
            r.add("hub.signing-keys-dir") { keysDir() }
            r.add("hub.clients.sample-app.secret") { "s1" }
            r.add("hub.clients.scimsync.secret") { "s2" }
            r.add("hub.clients.reporting-service.secret") { "s3" }
        }

        private fun keysDir(): String {
            val dir = Files.createTempDirectory("keys")
            val key = KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair().private
            val pem = "-----BEGIN PRIVATE KEY-----\n" + Base64.getMimeEncoder().encodeToString(key.encoded) + "\n-----END PRIVATE KEY-----\n"
            Files.writeString(dir.resolve("signing-key-1.pem"), pem)
            return dir.toString()
        }
    }

    private val scim = jwt().authorities(SimpleGrantedAuthority("SCOPE_scim")).jwt { it.subject("scimsync") }

    @Test
    fun `SCIM create writes the person to OpenDJ and delete removes it`() {
        val body = """{"schemas":["urn:ietf:params:scim:schemas:core:2.0:User"],"userName":"itest","displayName":"Ivy Test"}"""
        val created = mvc.post("/scim/v2/Users") { with(scim); contentType = org.springframework.http.MediaType.parseMediaType("application/scim+json"); content = body }
            .andExpect { status { isCreated() } }.andReturn().response.contentAsString
        val id = Regex(""""id":"([^"]+)"""").find(created)!!.groupValues[1]

        assertNotNull(directory.findPerson("itest"))
        assertEquals(listOf("uid=itest,ou=people,dc=example,dc=com"), directory.groupMembers("hub-users"))
        mvc.get("/scim/v2/Users?filter=userName eq \"itest\"") { with(scim) }.andExpect { jsonPath("$.totalResults") { value(1) } }

        mvc.delete("/scim/v2/Users/$id") { with(scim) }.andExpect { status { isNoContent() } }
        assertNull(directory.findPerson("itest"))
    }
}

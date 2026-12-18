package dev.alvie.idhub.scim

import dev.alvie.idhub.HubProperties
import dev.alvie.idhub.audit.Telemetry
import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.security.core.annotation.AuthenticationPrincipal
import org.springframework.security.oauth2.jwt.Jwt
import org.springframework.web.bind.annotation.*
import java.util.UUID

/** SCIM 2.0 Users and Groups (RFC 7643/7644 subset). Callers need an access token with scope "scim". */
@RestController
@RequestMapping("/scim/v2", produces = [SCIM_JSON, "application/json"])
class ScimController(
    private val service: ScimService,
    private val store: ScimStore,
    private val telemetry: Telemetry,
    props: HubProperties,
) {
    private val base = "${props.issuer}/scim/v2"

    @PostMapping("/Users")
    fun createUser(@RequestBody u: ScimUser, @AuthenticationPrincipal jwt: Jwt) =
        timed(jwt, "create_user") { ResponseEntity.status(HttpStatus.CREATED).body(toScim(service.createUser(u))) }

    @GetMapping("/Users/{id}")
    fun getUser(@PathVariable id: UUID, @AuthenticationPrincipal jwt: Jwt) = timed(jwt, "get_user") { toScim(service.user(id)) }

    @GetMapping("/Users")
    fun listUsers(@RequestParam(required = false) filter: String?, @AuthenticationPrincipal jwt: Jwt) = timed(jwt, "list_users") {
        val rows = if (filter == null) store.users() else listOfNotNull(store.userByName(ScimFilter.userNameEq(filter)))
        ListResponse(totalResults = rows.size, itemsPerPage = rows.size, resources = rows.map(::toScim))
    }

    @PatchMapping("/Users/{id}")
    fun patchUser(@PathVariable id: UUID, @RequestBody p: PatchRequest, @AuthenticationPrincipal jwt: Jwt) =
        timed(jwt, "patch_user") { toScim(service.patchUser(id, p)) }

    @DeleteMapping("/Users/{id}")
    fun deleteUser(@PathVariable id: UUID, @AuthenticationPrincipal jwt: Jwt) =
        timed(jwt, "delete_user") { service.deleteUser(id); ResponseEntity.noContent().build<Unit>() }

    @PostMapping("/Groups")
    fun createGroup(@RequestBody g: ScimGroup, @AuthenticationPrincipal jwt: Jwt) =
        timed(jwt, "create_group") { ResponseEntity.status(HttpStatus.CREATED).body(toScim(service.createGroup(g))) }

    @GetMapping("/Groups/{id}")
    fun getGroup(@PathVariable id: UUID, @AuthenticationPrincipal jwt: Jwt) = timed(jwt, "get_group") { toScim(service.group(id)) }

    @GetMapping("/Groups")
    fun listGroups(@AuthenticationPrincipal jwt: Jwt) = timed(jwt, "list_groups") {
        val rows = store.groups()
        ListResponse(totalResults = rows.size, itemsPerPage = rows.size, resources = rows.map(::toScim))
    }

    @PatchMapping("/Groups/{id}")
    fun patchGroup(@PathVariable id: UUID, @RequestBody p: PatchRequest, @AuthenticationPrincipal jwt: Jwt) =
        timed(jwt, "patch_group") { toScim(service.patchGroup(id, p)) }

    @DeleteMapping("/Groups/{id}")
    fun deleteGroup(@PathVariable id: UUID, @AuthenticationPrincipal jwt: Jwt) =
        timed(jwt, "delete_group") { service.deleteGroup(id); ResponseEntity.noContent().build<Unit>() }

    @ExceptionHandler(ScimException::class)
    fun error(e: ScimException) = ResponseEntity.status(e.status).header("Content-Type", SCIM_JSON)
        .body(ScimError(e.status.toString(), e.message, e.scimType))

    private fun <T> timed(jwt: Jwt, op: String, block: () -> T): T {
        val start = System.nanoTime()
        var outcome = "success"
        try { return block() } catch (e: Exception) { outcome = "failure"; throw e } finally {
            telemetry.scim(jwt.subject, op, (System.nanoTime() - start) / 1e6, outcome)
        }
    }

    private fun toScim(u: UserRow) = ScimUser(
        id = u.id, externalId = u.externalId, userName = u.userName, displayName = u.displayName,
        emails = u.email?.let { listOf(Email(it)) }, active = u.active,
        groups = store.groupsOf(u.id).map { MemberRef(it.id.toString(), it.displayName) },
        meta = Meta("User", null, null, "$base/Users/${u.id}"),
    )

    private fun toScim(g: GroupRow) = ScimGroup(
        id = g.id, displayName = g.displayName,
        members = store.members(g.id).map { MemberRef(it.id.toString(), it.userName) },
        meta = Meta("Group", null, null, "$base/Groups/${g.id}"),
    )
}

const val SCIM_JSON = "application/scim+json"

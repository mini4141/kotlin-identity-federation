package dev.alvie.idhub.scim

import com.fasterxml.jackson.annotation.JsonInclude
import com.fasterxml.jackson.annotation.JsonProperty
import com.fasterxml.jackson.databind.JsonNode
import java.time.Instant
import java.util.UUID

const val USER_SCHEMA = "urn:ietf:params:scim:schemas:core:2.0:User"
const val GROUP_SCHEMA = "urn:ietf:params:scim:schemas:core:2.0:Group"
const val LIST_SCHEMA = "urn:ietf:params:scim:api:messages:2.0:ListResponse"
const val PATCH_SCHEMA = "urn:ietf:params:scim:api:messages:2.0:PatchOp"
const val ERROR_SCHEMA = "urn:ietf:params:scim:api:messages:2.0:Error"

@JsonInclude(JsonInclude.Include.NON_NULL)
data class Meta(val resourceType: String, val created: Instant?, val lastModified: Instant?, val location: String?)

data class Email(val value: String, val primary: Boolean = true)
data class MemberRef(val value: String, val display: String? = null)

@JsonInclude(JsonInclude.Include.NON_NULL)
data class ScimUser(
    val schemas: List<String> = listOf(USER_SCHEMA),
    val id: UUID? = null,
    val externalId: String? = null,
    val userName: String,
    val displayName: String? = null,
    val emails: List<Email>? = null,
    val active: Boolean = true,
    val groups: List<MemberRef>? = null,
    val meta: Meta? = null,
)

@JsonInclude(JsonInclude.Include.NON_NULL)
data class ScimGroup(
    val schemas: List<String> = listOf(GROUP_SCHEMA),
    val id: UUID? = null,
    val displayName: String,
    val members: List<MemberRef>? = null,
    val meta: Meta? = null,
)

data class ListResponse<T>(
    val schemas: List<String> = listOf(LIST_SCHEMA),
    val totalResults: Int,
    val startIndex: Int = 1,
    val itemsPerPage: Int,
    @get:JsonProperty("Resources") val resources: List<T>,
)

data class PatchOperation(val op: String, val path: String? = null, val value: JsonNode? = null)
data class PatchRequest(
    val schemas: List<String> = listOf(PATCH_SCHEMA),
    @JsonProperty("Operations") val operations: List<PatchOperation>,
)

data class ScimError(val status: String, val detail: String, val scimType: String? = null, val schemas: List<String> = listOf(ERROR_SCHEMA))

class ScimException(val status: Int, override val message: String, val scimType: String? = null) : RuntimeException(message)

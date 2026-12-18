package dev.alvie.idhub.scim

/** The only filter this hub supports (RFC 7644 §3.4.2.2 subset): userName eq "value". */
object ScimFilter {
    private val USER_NAME_EQ = Regex("""^\s*userName\s+eq\s+"((?:[^"\\]|\\.)*)"\s*$""", RegexOption.IGNORE_CASE)

    fun userNameEq(filter: String): String =
        USER_NAME_EQ.find(filter)?.groupValues?.get(1)?.replace("\\\"", "\"")
            ?: throw ScimException(400, "only 'userName eq \"value\"' filters are supported", "invalidFilter")
}

package dev.alvie.sampleapp

import org.springframework.http.MediaType
import org.springframework.security.core.annotation.AuthenticationPrincipal
import org.springframework.security.oauth2.core.oidc.user.OidcUser
import org.springframework.security.oauth2.jwt.Jwt
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.RestController
import org.springframework.web.util.HtmlUtils.htmlEscape

@RestController
class Pages {
    @GetMapping("/healthz")
    fun health() = mapOf("status" to "UP")

    /** Shows the ID token claims the hub issued (mapped from SAML or LDAP attributes). */
    @GetMapping("/", produces = [MediaType.TEXT_HTML_VALUE])
    fun claims(@AuthenticationPrincipal user: OidcUser): String {
        val rows = user.idToken.claims.toSortedMap().entries.joinToString("") { (k, v) ->
            "<tr><td>${htmlEscape(k)}</td><td>${htmlEscape(v.toString())}</td></tr>"
        }
        return """
            <!doctype html><html><head><title>Sample app</title><style>
            body{font-family:system-ui,sans-serif;margin:2rem;color:#1f2933} table{border-collapse:collapse}
            td{border:1px solid #cbd2d9;padding:.35rem .7rem;font-family:ui-monospace,monospace;font-size:.9rem}
            .badge{display:inline-block;padding:.2rem .6rem;border-radius:1rem;background:#e3f8ff;color:#035388}
            </style></head><body>
            <h1>Signed in as ${htmlEscape(user.preferredUsername ?: user.subject)}</h1>
            <p><span class="badge">idp: ${htmlEscape(user.getClaimAsString("idp") ?: "?")}</span>
               <span class="badge">issuer: ${htmlEscape(user.issuer.toString())}</span></p>
            <h2>ID token claims</h2><table id="claims">$rows</table>
            </body></html>
        """.trimIndent()
    }

    /** Protected service API: reached with a client-credentials token. */
    @GetMapping("/api/report")
    fun report(@AuthenticationPrincipal jwt: Jwt) =
        mapOf("client" to jwt.subject, "scopes" to jwt.getClaimAsStringList("scope"), "report" to "headcount-ok")
}

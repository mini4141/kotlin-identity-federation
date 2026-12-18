package dev.alvie.idhub.claims

import dev.alvie.idhub.audit.Telemetry
import dev.alvie.idhub.directory.Directory
import org.springframework.security.core.Authentication
import org.springframework.security.ldap.userdetails.LdapUserDetails
import org.springframework.security.oauth2.core.oidc.endpoint.OidcParameterNames
import org.springframework.security.oauth2.server.authorization.OAuth2TokenType
import org.springframework.security.oauth2.server.authorization.token.JwtEncodingContext
import org.springframework.security.oauth2.server.authorization.token.OAuth2TokenCustomizer
import org.springframework.security.saml2.provider.service.authentication.Saml2AuthenticatedPrincipal

/**
 * Signs with the newest key (kid in the header) and maps directory or SAML attributes to claims through ClaimMapping,
 * so a SAML login and an LDAP login end in the same ID token. "idp" tells which path was used.
 */
class TokenCustomizer(
    private val activeKid: () -> String,
    private val directory: Directory,
    private val telemetry: Telemetry,
) : OAuth2TokenCustomizer<JwtEncodingContext> {

    override fun customize(context: JwtEncodingContext) {
        context.jwsHeader.keyId(activeKid())
        val type = context.tokenType
        if (type == OAuth2TokenType.ACCESS_TOKEN) {
            telemetry.tokenIssued(context.getPrincipal<Authentication>().name, context.authorizationGrantType.value)
        }
        if (type.value != OidcParameterNames.ID_TOKEN && type != OAuth2TokenType.ACCESS_TOKEN) return
        val (idp, attributes) = attributesOf(context.getPrincipal()) ?: return
        context.claims.claims { claims ->
            claims.putAll(ClaimMapping.map(attributes))
            claims["idp"] = idp
        }
    }

    private fun attributesOf(auth: Authentication): Pair<String, Map<String, List<Any?>>>? =
        when (val p = auth.principal) {
            is Saml2AuthenticatedPrincipal -> "openam-saml" to p.attributes
            is LdapUserDetails -> "opendj-ldap" to (directory.findPerson(p.username) ?: emptyMap())
            else -> null
        }
}

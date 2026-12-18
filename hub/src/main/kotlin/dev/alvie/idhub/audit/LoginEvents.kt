package dev.alvie.idhub.audit

import org.springframework.context.event.EventListener
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken
import org.springframework.security.authentication.event.AbstractAuthenticationFailureEvent
import org.springframework.security.authentication.event.AuthenticationSuccessEvent
import org.springframework.security.core.Authentication
import org.springframework.security.saml2.provider.service.authentication.Saml2Authentication
import org.springframework.security.saml2.provider.service.authentication.Saml2AuthenticationToken
import org.springframework.stereotype.Component

/** Counts interactive logins per protocol: "saml" (brokered from OpenAM) and "ldap" (hub form, bind to OpenDJ). */
@Component
class LoginEvents(private val telemetry: Telemetry) {
    @EventListener
    fun success(e: AuthenticationSuccessEvent) {
        protocol(e.authentication)?.let { telemetry.login(e.authentication.name, it, true) }
    }

    @EventListener
    fun failure(e: AbstractAuthenticationFailureEvent) {
        val name = (e.authentication as? UsernamePasswordAuthenticationToken)?.name ?: "unknown"
        protocol(e.authentication)?.let { telemetry.login(name, it, false) }
    }

    private fun protocol(a: Authentication): String? = when (a) {
        is Saml2Authentication, is Saml2AuthenticationToken -> "saml"
        is UsernamePasswordAuthenticationToken -> "ldap"
        else -> null
    }
}

package dev.alvie.sampleapp

import org.springframework.beans.factory.annotation.Value
import org.springframework.boot.autoconfigure.SpringBootApplication
import org.springframework.boot.runApplication
import org.springframework.context.annotation.Bean
import org.springframework.core.annotation.Order
import org.springframework.security.config.Customizer.withDefaults
import org.springframework.security.config.annotation.web.builders.HttpSecurity
import org.springframework.security.config.http.SessionCreationPolicy
import org.springframework.security.oauth2.client.registration.ClientRegistrationRepository
import org.springframework.security.oauth2.client.web.DefaultOAuth2AuthorizationRequestResolver
import org.springframework.security.oauth2.client.web.OAuth2AuthorizationRequestCustomizers
import org.springframework.security.oauth2.core.DelegatingOAuth2TokenValidator
import org.springframework.security.oauth2.jwt.JwtDecoder
import org.springframework.security.oauth2.jwt.JwtValidators
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder
import org.springframework.security.web.SecurityFilterChain

@SpringBootApplication
class SampleApp {
    /** A protected API for service clients: hub-issued JWT with scope reports.read. */
    @Bean
    @Order(1)
    fun apiChain(http: HttpSecurity): SecurityFilterChain {
        http.securityMatcher("/api/**")
            .authorizeHttpRequests { it.anyRequest().hasAuthority("SCOPE_reports.read") }
            .oauth2ResourceServer { it.jwt(withDefaults()) }
            .sessionManagement { it.sessionCreationPolicy(SessionCreationPolicy.STATELESS) }
            .csrf { it.disable() }
        return http.build()
    }

    /** The browser app: OIDC login at the hub with authorization code + PKCE. */
    @Bean
    @Order(2)
    fun webChain(http: HttpSecurity, clients: ClientRegistrationRepository): SecurityFilterChain {
        val resolver = DefaultOAuth2AuthorizationRequestResolver(clients, "/oauth2/authorization").apply {
            setAuthorizationRequestCustomizer(OAuth2AuthorizationRequestCustomizers.withPkce())
        }
        http.authorizeHttpRequests { it.requestMatchers("/actuator/health/**", "/healthz", "/error").permitAll().anyRequest().authenticated() }
            .oauth2Login { it.authorizationEndpoint { e -> e.authorizationRequestResolver(resolver) } }
            .logout { it.logoutSuccessUrl("/") }
        return http.build()
    }

    @Bean
    fun jwtDecoder(@Value("\${app.hub-internal-url}") internal: String, @Value("\${app.hub-public-url}") issuer: String): JwtDecoder =
        NimbusJwtDecoder.withJwkSetUri("$internal/oauth2/jwks").build().apply {
            setJwtValidator(DelegatingOAuth2TokenValidator(JwtValidators.createDefaultWithIssuer(issuer)))
        }
}

fun main(args: Array<String>) {
    runApplication<SampleApp>(*args)
}

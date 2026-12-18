package dev.alvie.idhub.config

import dev.alvie.idhub.HubProperties
import dev.alvie.idhub.audit.Telemetry
import dev.alvie.idhub.claims.TokenCustomizer
import dev.alvie.idhub.directory.Directory
import dev.alvie.idhub.keys.SigningKeys
import dev.alvie.idhub.scim.ScimStore
import com.nimbusds.jose.jwk.source.JWKSource
import com.nimbusds.jose.proc.SecurityContext
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration
import org.springframework.core.annotation.Order
import org.springframework.http.MediaType
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.ldap.core.support.LdapContextSource
import org.springframework.security.authentication.AuthenticationProvider
import org.springframework.security.authentication.DisabledException
import org.springframework.security.config.Customizer.withDefaults
import org.springframework.security.config.annotation.web.builders.HttpSecurity
import org.springframework.security.config.http.SessionCreationPolicy
import org.springframework.security.core.Authentication
import org.springframework.security.crypto.factory.PasswordEncoderFactories
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.security.ldap.authentication.BindAuthenticator
import org.springframework.security.ldap.authentication.LdapAuthenticationProvider
import org.springframework.security.oauth2.jwt.JwtDecoder
import org.springframework.security.oauth2.server.authorization.JdbcOAuth2AuthorizationConsentService
import org.springframework.security.oauth2.server.authorization.JdbcOAuth2AuthorizationService
import org.springframework.security.oauth2.server.authorization.client.JdbcRegisteredClientRepository
import org.springframework.security.oauth2.server.authorization.client.RegisteredClientRepository
import org.springframework.security.oauth2.server.authorization.config.annotation.web.configuration.OAuth2AuthorizationServerConfiguration
import org.springframework.security.oauth2.server.authorization.config.annotation.web.configurers.OAuth2AuthorizationServerConfigurer
import org.springframework.security.oauth2.server.authorization.settings.AuthorizationServerSettings
import org.springframework.security.saml2.core.Saml2Error
import org.springframework.security.saml2.provider.service.authentication.DefaultSaml2AuthenticatedPrincipal
import org.springframework.security.saml2.provider.service.authentication.OpenSaml4AuthenticationProvider
import org.springframework.security.saml2.provider.service.authentication.Saml2AuthenticatedPrincipal
import org.springframework.security.saml2.provider.service.authentication.Saml2Authentication
import org.springframework.security.saml2.provider.service.authentication.Saml2AuthenticationException
import org.springframework.security.web.SecurityFilterChain
import org.springframework.security.web.authentication.LoginUrlAuthenticationEntryPoint
import org.springframework.security.web.util.matcher.MediaTypeRequestMatcher
import java.nio.file.Path

@Configuration
class SecurityConfig(private val props: HubProperties) {

    /** OAuth 2.0 / OIDC endpoints: discovery, authorize, token, introspect, revoke, JWKS, userinfo. */
    @Bean
    @Order(1)
    fun authorizationServerChain(http: HttpSecurity): SecurityFilterChain {
        val authorizationServer = OAuth2AuthorizationServerConfigurer.authorizationServer()
        http.securityMatcher(authorizationServer.endpointsMatcher)
            .with(authorizationServer) { it.oidc(withDefaults()) }
            .authorizeHttpRequests { it.anyRequest().authenticated() }
            .exceptionHandling {
                it.defaultAuthenticationEntryPointFor(LoginUrlAuthenticationEntryPoint("/login"), MediaTypeRequestMatcher(MediaType.TEXT_HTML))
            }
            .oauth2ResourceServer { it.jwt(withDefaults()) }
        return http.build()
    }

    /** SCIM 2.0: bearer tokens with scope "scim" (client credentials of the Go sync CLI). */
    @Bean
    @Order(2)
    fun scimChain(http: HttpSecurity): SecurityFilterChain {
        http.securityMatcher("/scim/**")
            .authorizeHttpRequests { it.anyRequest().hasAuthority("SCOPE_scim") }
            .oauth2ResourceServer { it.jwt(withDefaults()) }
            .sessionManagement { it.sessionCreationPolicy(SessionCreationPolicy.STATELESS) }
            .csrf { it.disable() }
        return http.build()
    }

    /** Interactive login: form login bound to OpenDJ, or SAML 2.0 brokered to OpenAM. */
    @Bean
    @Order(3)
    fun loginChain(http: HttpSecurity, saml: SamlRegistrations, ldapLogin: AuthenticationProvider, scim: ScimStore): SecurityFilterChain {
        val samlProvider = OpenSaml4AuthenticationProvider().apply {
            val default = OpenSaml4AuthenticationProvider.createDefaultResponseAuthenticationConverter()
            setResponseAuthenticationConverter { token ->
                val auth = default.convert(token)!!
                val p = auth.principal as Saml2AuthenticatedPrincipal
                val uid = p.getFirstAttribute<Any>("uid")?.toString() ?: p.name
                if (!scim.isActiveUser(uid)) {
                    throw Saml2AuthenticationException(Saml2Error("not_provisioned", "$uid has no active hub account"))
                }
                val principal = DefaultSaml2AuthenticatedPrincipal(uid, p.attributes, p.sessionIndexes)
                    .apply { relyingPartyRegistrationId = p.relyingPartyRegistrationId }
                Saml2Authentication(principal, auth.saml2Response, auth.authorities)
            }
        }
        http.authorizeHttpRequests {
            it.requestMatchers("/healthz", "/actuator/health/**", "/login", "/error", "/saml2/service-provider-metadata/**").permitAll()
                .anyRequest().authenticated()
        }
            .authenticationProvider(ldapLogin)
            .authenticationProvider(samlProvider)
            .formLogin { it.loginPage("/login").permitAll() }
            .saml2Login { it.relyingPartyRegistrationRepository(saml).loginPage("/login") }
            .saml2Metadata(withDefaults())
            .csrf { it.ignoringRequestMatchers("/login/saml2/sso/**") }
        return http.build()
    }

    @Bean
    fun samlRegistrations() = SamlRegistrations(props)

    /** Bind as uid={0},ou=people in OpenDJ; the person also needs an active SCIM account in the hub. */
    @Bean
    fun ldapLogin(contextSource: LdapContextSource, scim: ScimStore): AuthenticationProvider {
        val bind = BindAuthenticator(contextSource).apply { setUserDnPatterns(arrayOf("uid={0},ou=people")) }
        val ldap = LdapAuthenticationProvider(bind)
        return object : AuthenticationProvider by ldap {
            override fun authenticate(authentication: Authentication): Authentication {
                val result = ldap.authenticate(authentication)
                if (!scim.isActiveUser(result.name)) throw DisabledException("${result.name} has no active hub account")
                return result
            }
        }
    }

    @Bean
    fun signingKeys() = SigningKeys(Path.of(props.signingKeysDir))

    @Bean
    fun jwkSource(keys: SigningKeys): JWKSource<SecurityContext> = keys.jwkSource()

    @Bean
    fun jwtDecoder(jwkSource: JWKSource<SecurityContext>): JwtDecoder = OAuth2AuthorizationServerConfiguration.jwtDecoder(jwkSource)

    @Bean
    fun tokenCustomizer(keys: SigningKeys, directory: Directory, telemetry: Telemetry) =
        TokenCustomizer({ keys.activeKid }, directory, telemetry)

    @Bean
    fun authorizationServerSettings(): AuthorizationServerSettings = AuthorizationServerSettings.builder().issuer(props.issuer).build()

    @Bean
    fun registeredClientRepository(jdbc: JdbcTemplate): RegisteredClientRepository = JdbcRegisteredClientRepository(jdbc)

    @Bean
    fun authorizationService(jdbc: JdbcTemplate, clients: RegisteredClientRepository) = JdbcOAuth2AuthorizationService(jdbc, clients)

    @Bean
    fun authorizationConsentService(jdbc: JdbcTemplate, clients: RegisteredClientRepository) = JdbcOAuth2AuthorizationConsentService(jdbc, clients)

    @Bean
    fun passwordEncoder(): PasswordEncoder = PasswordEncoderFactories.createDelegatingPasswordEncoder()
}

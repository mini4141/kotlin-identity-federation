package dev.alvie.idhub.config

import dev.alvie.idhub.HubProperties
import org.springframework.boot.ApplicationRunner
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.security.oauth2.core.AuthorizationGrantType
import org.springframework.security.oauth2.core.ClientAuthenticationMethod
import org.springframework.security.oauth2.core.oidc.OidcScopes
import org.springframework.security.oauth2.server.authorization.client.RegisteredClient
import org.springframework.security.oauth2.server.authorization.client.RegisteredClientRepository
import org.springframework.security.oauth2.server.authorization.settings.ClientSettings
import org.springframework.security.oauth2.server.authorization.settings.TokenSettings
import java.time.Duration

/** Registers (or refreshes) the three clients on start-up; secrets come from the environment. */
@Configuration
class Clients {
    @Bean
    fun registerClients(repo: RegisteredClientRepository, props: HubProperties, encoder: PasswordEncoder) = ApplicationRunner {
        val app = props.clients.getValue("sample-app")
        repo.save(
            RegisteredClient.withId("sample-app").clientId("sample-app").clientName("Sample app")
                .clientSecret(encoder.encode(app.secret))
                .clientAuthenticationMethod(ClientAuthenticationMethod.CLIENT_SECRET_BASIC)
                .authorizationGrantType(AuthorizationGrantType.AUTHORIZATION_CODE)
                .authorizationGrantType(AuthorizationGrantType.REFRESH_TOKEN)
                .redirectUri(app.redirectUri!!)
                .scopes { it.addAll(listOf(OidcScopes.OPENID, OidcScopes.PROFILE, OidcScopes.EMAIL)) }
                .clientSettings(ClientSettings.builder().requireProofKey(true).requireAuthorizationConsent(false).build())
                .tokenSettings(TokenSettings.builder().accessTokenTimeToLive(Duration.ofMinutes(15)).build())
                .build(),
        )
        listOf("scimsync" to "scim", "reporting-service" to "reports.read").forEach { (id, scope) ->
            repo.save(
                RegisteredClient.withId(id).clientId(id).clientName(id)
                    .clientSecret(encoder.encode(props.clients.getValue(id).secret))
                    .clientAuthenticationMethod(ClientAuthenticationMethod.CLIENT_SECRET_BASIC)
                    .authorizationGrantType(AuthorizationGrantType.CLIENT_CREDENTIALS)
                    .scope(scope)
                    .tokenSettings(TokenSettings.builder().accessTokenTimeToLive(Duration.ofMinutes(10)).build())
                    .build(),
            )
        }
    }
}

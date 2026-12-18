package dev.alvie.idhub

import org.springframework.boot.context.properties.ConfigurationProperties

@ConfigurationProperties("hub")
data class HubProperties(
    val issuer: String,
    val signingKeysDir: String,
    val saml: Saml,
    val clients: Map<String, Client>,
) {
    data class Saml(val idpMetadataUrl: String)
    data class Client(val secret: String = "", val redirectUri: String? = null)
}

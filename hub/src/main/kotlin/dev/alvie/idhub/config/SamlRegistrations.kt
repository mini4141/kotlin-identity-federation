package dev.alvie.idhub.config

import dev.alvie.idhub.HubProperties
import org.slf4j.LoggerFactory
import org.springframework.security.saml2.provider.service.registration.RelyingPartyRegistration
import org.springframework.security.saml2.provider.service.registration.RelyingPartyRegistrationRepository
import org.springframework.security.saml2.provider.service.registration.RelyingPartyRegistrations
import java.util.concurrent.atomic.AtomicReference

/**
 * The OpenAM IdP registration, loaded lazily from OpenAM's metadata URL: the hub starts before OpenAM is configured,
 * so the first request after the IdP exists builds and caches the registration.
 * Entity ID and ACS use the public issuer URL so they match what the browser and OpenAM see.
 */
class SamlRegistrations(private val props: HubProperties) : RelyingPartyRegistrationRepository, Iterable<RelyingPartyRegistration> {
    private val log = LoggerFactory.getLogger(javaClass)
    private val cached = AtomicReference<RelyingPartyRegistration?>()

    override fun findByRegistrationId(registrationId: String): RelyingPartyRegistration? =
        if (registrationId == ID) load() else null

    override fun iterator(): Iterator<RelyingPartyRegistration> = listOfNotNull(load()).iterator()

    private fun load(): RelyingPartyRegistration? = cached.get() ?: runCatching {
        RelyingPartyRegistrations.fromMetadataLocation(props.saml.idpMetadataUrl)
            .registrationId(ID)
            .entityId("${props.issuer}/saml2/service-provider-metadata/$ID")
            .assertionConsumerServiceLocation("${props.issuer}/login/saml2/sso/$ID")
            .build()
    }.onSuccess { cached.set(it); log.info("SAML IdP registration loaded: {}", it.assertingPartyMetadata.entityId) }
        .onFailure { log.warn("SAML IdP metadata not available yet: {}", it.message) }
        .getOrNull()

    companion object { const val ID = "openam" }
}

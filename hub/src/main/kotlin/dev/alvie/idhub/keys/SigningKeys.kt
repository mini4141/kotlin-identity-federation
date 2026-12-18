package dev.alvie.idhub.keys

import com.nimbusds.jose.jwk.JWKSet
import com.nimbusds.jose.jwk.KeyUse
import com.nimbusds.jose.jwk.RSAKey
import com.nimbusds.jose.jwk.source.ImmutableJWKSet
import com.nimbusds.jose.jwk.source.JWKSource
import com.nimbusds.jose.proc.SecurityContext
import java.nio.file.Files
import java.nio.file.Path
import java.security.KeyFactory
import java.security.interfaces.RSAPrivateCrtKey
import java.security.interfaces.RSAPublicKey
import java.security.spec.PKCS8EncodedKeySpec
import java.security.spec.RSAPublicKeySpec
import java.util.Base64

/**
 * RSA signing keys read from PEM files named signing-key-N.pem (a gitignored .local/ folder locally,
 * Key Vault secrets mounted by the CSI driver on AKS). Every key is published in JWKS; the highest N signs.
 */
class SigningKeys(dir: Path) {
    val keys: List<RSAKey>

    init {
        val files = Files.list(dir).use { s ->
            s.filter { it.fileName.toString().matches(Regex("signing-key-\\d+(\\.pem)?")) }.toList()
        }.sortedBy { it.fileName.toString().filter(Char::isDigit).toInt() }
        require(files.isNotEmpty()) { "no signing-key-N.pem in $dir" }
        keys = files.map { toJwk(it.fileName.toString().substringBefore('.'), Files.readString(it)) }
    }

    val activeKid: String get() = keys.last().keyID

    fun jwkSource(): JWKSource<SecurityContext> = ImmutableJWKSet(JWKSet(keys))

    companion object {
        fun toJwk(kid: String, pem: String): RSAKey {
            val der = Base64.getMimeDecoder().decode(
                pem.lines().filterNot { it.startsWith("-----") }.joinToString(""),
            )
            val kf = KeyFactory.getInstance("RSA")
            val private = kf.generatePrivate(PKCS8EncodedKeySpec(der)) as RSAPrivateCrtKey
            val public = kf.generatePublic(RSAPublicKeySpec(private.modulus, private.publicExponent)) as RSAPublicKey
            return RSAKey.Builder(public).privateKey(private).keyID(kid).keyUse(KeyUse.SIGNATURE).build()
        }
    }
}

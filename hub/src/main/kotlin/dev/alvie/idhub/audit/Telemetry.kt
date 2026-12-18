package dev.alvie.idhub.audit

import io.opentelemetry.api.GlobalOpenTelemetry
import io.opentelemetry.api.common.AttributeKey
import io.opentelemetry.api.common.Attributes
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.stereotype.Component
import org.springframework.web.context.request.RequestContextHolder
import org.springframework.web.context.request.ServletRequestAttributes

/** Audit rows in PostgreSQL plus OpenTelemetry metrics (exported by the Java agent over OTLP). */
@Component
class Telemetry(private val jdbc: JdbcTemplate) {
    private val meter = GlobalOpenTelemetry.getMeter("dev.alvie.idhub")
    private val logins = meter.counterBuilder("hub.logins").setDescription("Interactive logins").build()
    private val tokens = meter.counterBuilder("hub.tokens.issued").setDescription("Access tokens issued").build()
    private val scimDuration = meter.histogramBuilder("hub.scim.duration").setUnit("ms")
        .setDescription("SCIM request latency").build()

    fun login(user: String, protocol: String, success: Boolean) {
        val outcome = if (success) "success" else "failure"
        logins.add(1, Attributes.of(PROTOCOL, protocol, OUTCOME, outcome))
        audit(user, "login", protocol, outcome)
    }

    fun tokenIssued(principal: String, grantType: String) {
        tokens.add(1, Attributes.of(GRANT, grantType))
        audit(principal, "token", grantType, "success")
    }

    fun scim(actor: String, operation: String, millis: Double, outcome: String) {
        scimDuration.record(millis, Attributes.of(OPERATION, operation))
        audit(actor, "scim.$operation", "scim", outcome)
    }

    fun audit(actor: String, action: String, protocol: String, outcome: String) {
        val ip = (RequestContextHolder.getRequestAttributes() as? ServletRequestAttributes)?.request?.remoteAddr
        jdbc.update(
            "insert into audit_event(actor, action, protocol, outcome, ip) values (?,?,?,?,?)",
            actor.take(200), action, protocol, outcome, ip,
        )
    }

    companion object {
        private val PROTOCOL = AttributeKey.stringKey("protocol")
        private val OUTCOME = AttributeKey.stringKey("outcome")
        private val GRANT = AttributeKey.stringKey("grant_type")
        private val OPERATION = AttributeKey.stringKey("operation")
    }
}

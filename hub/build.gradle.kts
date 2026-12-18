plugins {
    kotlin("jvm")
    kotlin("plugin.spring")
    id("org.springframework.boot")
    id("io.spring.dependency-management")
    id("org.owasp.dependencycheck")
}

kotlin { jvmToolchain(21) }

extra["kotlin.version"] = "2.2.21"
extra["tomcat.version"] = "10.1.59" // CVE fixes (Trivy)

dependencies {
    implementation("org.springframework.boot:spring-boot-starter-web")
    implementation("org.springframework.boot:spring-boot-starter-oauth2-authorization-server")
    implementation("org.springframework.boot:spring-boot-starter-oauth2-resource-server")
    implementation("org.springframework.boot:spring-boot-starter-jdbc")
    implementation("org.springframework.boot:spring-boot-starter-actuator")
    implementation("org.springframework.security:spring-security-saml2-service-provider")
    implementation("org.springframework.security:spring-security-ldap")
    implementation("org.springframework.ldap:spring-ldap-core")
    implementation("org.flywaydb:flyway-core")
    implementation("org.flywaydb:flyway-database-postgresql")
    implementation("com.fasterxml.jackson.module:jackson-module-kotlin")
    implementation("org.jetbrains.kotlin:kotlin-reflect")
    implementation("io.opentelemetry:opentelemetry-api:1.56.0")
    runtimeOnly("org.postgresql:postgresql")
    constraints {
        listOf("bcprov", "bcpkix", "bcutil").forEach { implementation("org.bouncycastle:$it-jdk18on:1.85") { because("CVE fixes; 1.72 comes with OpenSAML") } }
    }

    testImplementation("org.springframework.boot:spring-boot-starter-test")
    testImplementation("org.springframework.boot:spring-boot-testcontainers")
    testImplementation("org.springframework.security:spring-security-test")
    testImplementation("org.testcontainers:junit-jupiter")
    testImplementation("org.testcontainers:postgresql")
    testImplementation("io.mockk:mockk:1.14.7")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

tasks.withType<Test> { useJUnitPlatform() }

dependencyCheck {
    formats = listOf("HTML", "JSON")
    scanConfigurations = listOf("runtimeClasspath") // what ships in the image, not the Kotlin compiler
    failBuildOnCVSS = 11.0f // report only; findings are triaged in docs/threat-model.md
    nvd {
        apiKey = System.getenv("NVD_API_KEY") ?: ""
        delay = if (System.getenv("NVD_API_KEY").isNullOrBlank()) 16000 else 3500 // the keyless NVD API rate-limits hard
        maxRetryCount = 30
    }
}

tasks.bootJar { archiveFileName.set("hub.jar") }
tasks.jar { enabled = false }

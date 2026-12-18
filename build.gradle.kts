plugins {
    kotlin("jvm") version "2.2.21" apply false
    kotlin("plugin.spring") version "2.2.21" apply false
    id("org.springframework.boot") version "3.5.16" apply false
    id("io.spring.dependency-management") version "1.1.7" apply false
    id("org.owasp.dependencycheck") version "13.1.0" apply false
}

subprojects {
    repositories {
        mavenCentral()
        // OpenSAML (used by the Spring Security SAML 2.0 service provider) is published only here
        maven("https://build.shibboleth.net/maven/releases/") { content { includeGroupByRegex("org\\.opensaml.*|net\\.shibboleth.*") } }
    }
}

package dev.alvie.idhub

import org.springframework.boot.autoconfigure.SpringBootApplication
import org.springframework.boot.context.properties.ConfigurationPropertiesScan
import org.springframework.boot.runApplication

@SpringBootApplication
@ConfigurationPropertiesScan
class HubApplication

fun main(args: Array<String>) {
    runApplication<HubApplication>(*args)
}

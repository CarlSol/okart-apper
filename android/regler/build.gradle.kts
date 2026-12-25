import org.gradle.api.tasks.testing.logging.TestExceptionFormat

plugins {
    // Den samme som Android-byggingen i android/ bruker. En nyere kan gi en pakke appen ikke kan lese
    kotlin("jvm") version "2.2.10"
}

group = "no.stromberg.okart"

kotlin {
    jvmToolchain(17)
}

dependencies {
    // Ingen andres kode i reglene, bare i prøvene
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20250517")
}

tasks.test {
    // Prøvene leser disse. Da kjøres de på nytt når fasiten er ny
    inputs.dir("../../felles")
    testLogging {
        events("passed", "skipped", "failed")
        exceptionFormat = TestExceptionFormat.FULL
    }
}

import org.gradle.api.tasks.testing.logging.TestExceptionFormat

plugins {
    // Den samme som i android/regler
    kotlin("jvm") version "2.2.10"
}

group = "no.stromberg.okart"

kotlin {
    jvmToolchain(17)
}

dependencies {
    // Ingen andres kode her, bare i prøvene
    testImplementation("junit:junit:4.13.2")
}

tasks.test {
    testLogging {
        events("passed", "skipped", "failed")
        exceptionFormat = TestExceptionFormat.FULL
    }
}

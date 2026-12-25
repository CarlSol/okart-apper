plugins {
    id("com.android.application")
}

val navn = providers.gradleProperty("okart.navn").get()
val fastId = providers.gradleProperty("okart.id").get()

android {
    // Navnet på pakken i koden. Det er ikke det samme som id-en på telefonen, og trenger ikke byttes med den
    namespace = "no.stromberg.okart"
    compileSdk = 36

    defaultConfig {
        minSdk = 26
        targetSdk = 36
        versionCode = System.getenv("GITHUB_RUN_NUMBER")?.toIntOrNull() ?: 1
        versionName = "0.1.$versionCode"
    }

    flavorDimensions += "utgave"
    productFlavors {
        // Måleappen. Den ligger ved siden av den ekte appen på telefonen, og har egen id og eget navn
        create("maal") {
            dimension = "utgave"
            applicationId = "$fastId.maaling"
            manifestPlaceholders["appNavn"] = "$navn måling"
        }
    }

    buildTypes {
        // Slippes med prøvenøkkelen som lages på byggemaskinen. Den er ikke hemmelig, og ny for hvert bygg: en ny utgave av måleappen kan ikke legges over den gamle
        release {
            isMinifyEnabled = false
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    lint {
        // Vi velger selv hvilken Android vi bygger mot, og når
        disable += listOf("OldTargetApi", "GradleDependency", "AndroidGradlePluginVersion")
    }
}

dependencies {
    // Ingen andres kode i appen, bare i prøvene
    testImplementation("junit:junit:4.13.2")
}

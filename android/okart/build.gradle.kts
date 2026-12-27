plugins {
    id("com.android.application")
}

val navn = providers.gradleProperty("okart.navn").get()
val fastId = providers.gradleProperty("okart.id").get()

/** Legger det appene deler, i appen når den bygges: lydene, ordene og, bare i prøveutgaven, broen med prøvesidene. */
abstract class Felles : DefaultTask() {
    @get:InputDirectory
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val fra: DirectoryProperty

    @get:Input
    abstract val medBroen: Property<Boolean>

    @get:OutputDirectory
    abstract val til: DirectoryProperty

    @TaskAction
    fun legg() {
        val ut = til.get().asFile
        val felles = fra.get().asFile
        ut.deleteRecursively()
        for (fil in listOf("varsling.json", "hjelp.json")) felles.resolve("lyd/$fil").copyTo(ut.resolve("lyd/$fil"))
        felles.resolve("tekster/nb.json").copyTo(ut.resolve("tekster/nb.json"))
        if (medBroen.get()) {
            felles.resolve("bro/bro.json").copyTo(ut.resolve("bro/bro.json"))
            felles.resolve("bro/prove").copyRecursively(ut.resolve("bro/prove"))
        }
    }
}

android {
    // Navnet på pakken i koden. Det er ikke det samme som id-en på telefonen, og trenger ikke byttes med den
    namespace = "no.stromberg.okart.app"
    compileSdk = 36

    defaultConfig {
        minSdk = 26
        targetSdk = 36
        versionCode = System.getenv("GITHUB_RUN_NUMBER")?.toIntOrNull() ?: 1
        versionName = "1.0.$versionCode"
    }

    buildFeatures {
        buildConfig = true
    }

    flavorDimensions += "utgave"
    productFlavors {
        // Den ekte appen, til Google Play
        create("ekte") {
            dimension = "utgave"
            applicationId = fastId
            manifestPlaceholders["appNavn"] = navn
            buildConfigField("boolean", "PROVE", "false")
        }
        // Til den som prøver appen før den slippes. Den ligger ved siden av den ekte på telefonen, og har prøvesidene i seg
        create("prove") {
            dimension = "utgave"
            applicationId = "$fastId.prove"
            manifestPlaceholders["appNavn"] = "$navn prøve"
            buildConfigField("boolean", "PROVE", "true")
        }
    }

    buildTypes {
        // Slippes med prøvenøkkelen som lages på byggemaskinen. Den er ikke hemmelig, og ny for hvert bygg: en ny prøveutgave kan ikke legges over den gamle. Den ekte nøkkelen kommer først når appen skal til Google Play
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

androidComponents {
    onVariants { utgave ->
        val felles = tasks.register<Felles>("felles${utgave.name.replaceFirstChar { it.uppercase() }}") {
            fra.set(rootProject.layout.projectDirectory.dir("../felles"))
            medBroen.set(utgave.flavorName == "prove")
        }
        utgave.sources.assets?.addGeneratedSourceDirectory(felles, Felles::til)
    }
}

dependencies {
    implementation("no.stromberg.okart:regler")
    // Den eneste koden fra andre: Googles egen, som låser broen til vår adresse
    implementation("androidx.webkit:webkit:1.18.0")
    // Bare i prøveutgaven: «Mål nøyaktighet». ARCore er Googles egen, på deres egne vilkår (developers.google.com/ar/develop/terms), og ikke åpen kildekode
    "proveImplementation"("no.stromberg.okart:posisjon")
    "proveImplementation"("com.google.ar:core:1.58.0")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20250517")
}

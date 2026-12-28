import groovy.json.JsonOutput
import groovy.json.JsonSlurper

plugins {
    id("com.android.application")
}

val navn = providers.gradleProperty("okart.navn").get()
val fastId = providers.gradleProperty("okart.id").get()

// Nøkkelen til Google Play (opplastingsnøkkelen). Den leses bare herfra, og skal aldri inn i prosjektet
val nokkelnavn = listOf("OKART_PLAY_NOKKEL", "OKART_PLAY_ALIAS", "OKART_PLAY_PASSORD")
val nokkel = nokkelnavn.map { System.getenv(it).orEmpty() }
val harNokkel = nokkel.all { it.isNotEmpty() } && file(nokkel[0]).isFile

// Med -Pokart.usignert blir filen til Google Play uten signatur. Den signeres etterpå på egen PC med android/signer.mjs
val usignert = providers.gradleProperty("okart.usignert").isPresent

/** Legger det appene deler, i appen når den bygges: lydene og ordene, og bare i prøveutgaven broen med prøvesidene og det som hører til Trygg trening. */
abstract class Felles : DefaultTask() {
    @get:InputDirectory
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val fra: DirectoryProperty

    @get:Input
    abstract val erProve: Property<Boolean>

    @get:OutputDirectory
    abstract val til: DirectoryProperty

    @TaskAction
    fun legg() {
        val ut = til.get().asFile
        val felles = fra.get().asFile
        ut.deleteRecursively()
        for (fil in if (erProve.get()) listOf("varsling.json", "hjelp.json") else listOf("varsling.json")) felles.resolve("lyd/$fil").copyTo(ut.resolve("lyd/$fil"))
        val ord = felles.resolve("tekster/nb.json")
        val tilOrd = ut.resolve("tekster/nb.json").apply { parentFile.mkdirs() }
        if (erProve.get()) ord.copyTo(tilOrd) else tilOrd.writeText(JsonOutput.toJson((JsonSlurper().parse(ord) as Map<*, *>).filterKeys { !it.toString().startsWith("trygg_") }))
        felles.resolve("bro/android.js").copyTo(ut.resolve("telefon/android.js"))
        if (erProve.get()) {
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
        versionCode = (System.getenv("OKART_VERSJON") ?: System.getenv("GITHUB_RUN_NUMBER"))?.toIntOrNull() ?: 1 // må være høyere for hver utgave hos Google Play
        versionName = "1.0.$versionCode"
    }

    buildFeatures {
        buildConfig = true
    }

    signingConfigs {
        if (harNokkel) {
            create("play") {
                val (fil, alias, passord) = nokkel
                storeFile = file(fil)
                storePassword = passord
                keyAlias = alias
                keyPassword = passord
            }
        }
    }

    flavorDimensions += "utgave"
    productFlavors {
        // Den ekte appen, til Google Play
        create("ekte") {
            dimension = "utgave"
            applicationId = fastId
            manifestPlaceholders["appNavn"] = navn
            buildConfigField("boolean", "PROVE", "false")
            buildConfigField("boolean", "TRYGG", "false") // koden til Trygg trening ligger i src/prove, og er ikke med her
            signingConfig = if (usignert) null else signingConfigs.getByName(if (harNokkel) "play" else "debug")
        }
        // Til den som prøver appen før den slippes. Den ligger ved siden av den ekte på telefonen, og har prøvesidene i seg
        create("prove") {
            dimension = "utgave"
            applicationId = "$fastId.prove"
            manifestPlaceholders["appNavn"] = "$navn prøve"
            buildConfigField("boolean", "PROVE", "true")
            buildConfigField("boolean", "TRYGG", "true")
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    buildTypes {
        // Apk-ene slippes med prøvenøkkelen som lages på byggemaskinen. Den er ikke hemmelig, og ny for hvert bygg: en ny prøveutgave kan ikke legges over den gamle. Nøkkelen velges i utgavene over
        release {
            isMinifyEnabled = false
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
            erProve.set(utgave.flavorName == "prove")
        }
        utgave.sources.assets?.addGeneratedSourceDirectory(felles, Felles::til)
    }
}

// Google Play tar ikke imot en fil med prøvenøkkelen. Da er det bedre å si fra her
val sjekkNokkel = tasks.register("sjekkPlayNokkel") {
    val feil = when {
        usignert || harNokkel -> null
        nokkel.any { it.isEmpty() } -> "Nøkkelen til Google Play mangler. Sett ${nokkelnavn.filterIndexed { i, _ -> nokkel[i].isEmpty() }.joinToString(" og ")}, eller bygg med -Pokart.usignert og signer med android/signer.mjs."
        else -> "Fant ikke nøkkelfilen. OKART_PLAY_NOKKEL skal være hele stien til den."
    }
    doLast { if (feil != null) throw GradleException(feil) }
}
tasks.matching { it.name == "bundleEkteRelease" || it.name == "signEkteReleaseBundle" }.configureEach { dependsOn(sjekkNokkel) }

dependencies {
    implementation("no.stromberg.okart:regler")
    // Den eneste koden fra andre: Googles egen, som låser broen til vår adresse
    implementation("androidx.webkit:webkit:1.18.0")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20250517")
}

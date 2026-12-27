pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode = RepositoriesMode.FAIL_ON_PROJECT_REPOS
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = "okart"
include(":app")       // måleappen
include(":okart")     // den ekte appen, og prøveutgaven av den
includeBuild("regler") // reglene for når en post er tatt
includeBuild("posisjon") // filteret og «Mål nøyaktighet». Bare i prøveutgaven

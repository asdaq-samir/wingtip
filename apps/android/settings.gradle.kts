// The native Android app (docs/NATIVE-ANDROID.md): the app, and the
// Baseline Profile's generator, which drives the release build on a device.
pluginManagement {
    repositories {
        google()
        // Maven Central through Google's public mirror first: Central answers
        // a burst from GitHub's shared runner addresses with 429 (CI run
        // 46928446528, 2026-12-02, and PR #591's guards), and a cold cache
        // fetches hundreds of files at once. Central stays as the fallback
        // for anything the mirror has not copied yet.
        maven("https://maven-central.storage-download.googleapis.com/maven2/")
        mavenCentral()
        gradlePluginPortal()
    }
}
// The JDK the build runs on and compiles with (gradle/gradle-daemon-jvm.properties,
// Java 25, the gateway's LTS), fetched by Gradle from foojay's list where
// the machine has none of its own.
plugins {
    id("org.gradle.toolchains.foojay-resolver-convention") version "1.0.0"
}
dependencyResolutionManagement {
    // Every dependency from these two, declared here once: a module that
    // named a repository of its own would fail the build.
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        maven("https://maven-central.storage-download.googleapis.com/maven2/")
        mavenCentral()
    }
}
rootProject.name = "WingtipMaps"
include(":app")
include(":baselineprofile")

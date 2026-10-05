import java.util.Properties

pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "crick-routes-android"

// Plain Kotlin/JVM: no Android SDK needed, runs anywhere (Linux CI, any laptop).
include(":core-scoring")

// The Android app needs an Android SDK. It is included only when one is configured, so
// `./gradlew :core-scoring:test` works on a machine without the SDK (see README.md).
val localSdk: String? = file("local.properties").takeIf { it.exists() }?.let { f ->
    Properties().apply { f.inputStream().use { load(it) } }.getProperty("sdk.dir")
}
val sdkDir: String? = localSdk ?: System.getenv("ANDROID_HOME") ?: System.getenv("ANDROID_SDK_ROOT")
val skipApp = providers.gradleProperty("skipApp").orNull == "true"
if (!skipApp && sdkDir != null && file(sdkDir).isDirectory) {
    include(":app")
} else {
    logger.lifecycle("Crick Routes: no Android SDK found (ANDROID_HOME or local.properties sdk.dir), so :app is left out of this build.")
}

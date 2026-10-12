// The Android app (Phase 0: a placeholder screen). AGP 9 compiles Kotlin itself (built-in
// Kotlin), using the Kotlin Gradle plugin version pinned in the root build.
plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "app.crickroutes.android"
    compileSdk = 36

    defaultConfig {
        applicationId = "app.crickroutes.android"
        // Android 8.0+. See android/README.md ("minSdk") for why.
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"
    }

    buildFeatures {
        compose = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    implementation(project(":core-scoring"))
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.activity.compose)
}

// Plugins are declared here once (apply false) so every module shares one classloader for
// them: the Kotlin Gradle plugin must see the Android Gradle plugin's classes (AGP 9 compiles
// Kotlin itself, "built-in Kotlin"), and every module uses the same Kotlin version.
plugins {
    alias(libs.plugins.kotlin.jvm) apply false
    alias(libs.plugins.kotlin.compose) apply false
    alias(libs.plugins.android.application) apply false
}

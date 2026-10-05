import org.gradle.api.tasks.testing.logging.TestExceptionFormat
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

// The scoring core: plain Kotlin, no Android imports, so it runs on the JVM in Linux CI and
// could later become a Kotlin Multiplatform `commonMain` module (see android/README.md).
plugins {
    alias(libs.plugins.kotlin.jvm)
}

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
    explicitApi()
}

dependencies {
    // JSON tree API only (no compiler plugin): the contract's null/omitted/unknown-value rules
    // are written out by hand in ContractJson.kt, exactly as the Swift Codable code does them.
    api(libs.kotlinx.serialization.json)
    testImplementation(libs.kotlin.test.junit5)
}

val contractDir = rootProject.layout.projectDirectory.dir("../contract")

tasks.test {
    useJUnitPlatform()
    // The two replay fuzz suites dominate the run; test classes in two JVMs keep it ~10 s.
    maxParallelForks = 2
    // The golden fixtures are read straight from the shared contract (no copies).
    systemProperty("crickroutes.contractDir", contractDir.asFile.absolutePath)
    inputs.dir(contractDir.dir("scoring")).withPropertyName("scoringContract")
    // Scale the replay fuzz locally: CR_FUZZ_MATCHES=5000 CR_FUZZ_SEED=<n> ./gradlew :core-scoring:test
    listOf("CR_FUZZ_MATCHES", "CR_FUZZ_SEED").forEach { key ->
        System.getenv(key)?.let { environment(key, it) }
        inputs.property(key, System.getenv(key) ?: "")
    }
    testLogging {
        events("failed")
        exceptionFormat = TestExceptionFormat.FULL
    }
}

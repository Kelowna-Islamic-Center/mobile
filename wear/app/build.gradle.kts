import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.roborazzi)
}

val signingFile = rootProject.file("key.properties")

android {
    namespace = "com.kelownamasjid.wear"
    compileSdk = 36
    buildToolsVersion = "36.0.0"

    defaultConfig {
        applicationId = "com.kelownamasjid.kelowna_islamic_center.wear"
        minSdk = 30
        targetSdk = 36
        versionCode = providers.gradleProperty("versionCode").getOrElse("1").toInt()
        versionName = "1.0"
    }

    androidResources {
        localeFilters += listOf("en", "ar")
    }

    // The language can be changed in the app, so every watch needs both
    bundle.language.enableSplit = false

    signingConfigs {
        if (signingFile.exists()) {
            val key = Properties().apply { signingFile.inputStream().use(::load) }
            create("release") {
                storeFile = rootProject.file(key.getProperty("storeFile"))
                storePassword = key.getProperty("storePassword")
                keyAlias = key.getProperty("keyAlias")
                keyPassword = key.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Code shrinking can break an app in ways that only show on a real watch
            isMinifyEnabled = false
            signingConfig = signingConfigs.findByName("release")
        }
    }

    buildFeatures {
        compose = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    testOptions {
        unitTests.isIncludeAndroidResources = true
    }
}

kotlin {
    compilerOptions {
        jvmTarget = JvmTarget.JVM_17
    }
}

roborazzi {
    outputDir = layout.projectDirectory.dir("src/test/screenshots")
    compare {
        outputDir = layout.buildDirectory.dir("outputs/roborazzi")
    }
}

dependencies {
    implementation(libs.wear.compose.material3)
    implementation(libs.wear.compose.foundation)
    implementation(libs.wear.compose.navigation)
    implementation(libs.activity.compose)
    implementation(libs.work.runtime)
    implementation(libs.tiles)
    implementation(libs.protolayout)
    implementation(libs.concurrent.futures)
    implementation(libs.complications.data.source.ktx)

    // Draws the tile in tests. Its resources are only found if it's part of the debug app, the release app is without it
    debugImplementation(libs.tiles.renderer)

    testImplementation(libs.compose.ui.test)
    testImplementation(libs.junit)
    testImplementation(libs.robolectric)
    testImplementation(libs.roborazzi)
    testImplementation(libs.roborazzi.compose)
    testImplementation(libs.coroutines.test)
    testImplementation(libs.work.testing)
    testImplementation(libs.tiles.testing)
}

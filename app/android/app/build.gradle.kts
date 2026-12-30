plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.kevin_the_llm.kevinmaps"
    // permission_handler needs a newer Android SDK than Flutter's own.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Ferrostar asks for it.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "io.github.kevin_the_llm.kevinmaps"
        // Android 8. Ferrostar needs 25, one more than Flutter.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // No signing here, on purpose: scripts/build-apk.sh signs the
            // release with the release key.
            signingConfig = null
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Turn-by-turn navigation. It gets no way to reach the internet: see TripGuide.kt.
    implementation("com.stadiamaps.ferrostar:core:0.61.0")
    // The map library, as maplibre_gl brings it. TripMap.kt saves the map with it.
    compileOnly("org.maplibre.gl:android-sdk-opengl:13.7.1")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

flutter {
    source = "../.."
}

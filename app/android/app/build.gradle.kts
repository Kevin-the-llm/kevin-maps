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
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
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
    // The trip on the car's screen, with Android Auto.
    implementation("androidx.car.app:app:1.7.0")
    implementation("androidx.car.app:app-projected:1.7.0")
    implementation("com.stadiamaps.ferrostar:car-app:0.61.0")
    // The map library, as maplibre_gl brings it. TripMap.kt saves the map with it.
    compileOnly("org.maplibre.gl:android-sdk-opengl:13.7.1")
    // Reports where the person is while they share it: see PlaceWorker.kt.
    implementation("androidx.work:work-runtime:2.12.0")
    // For the test of the car's screen, which scripts/qa-phone.sh runs.
    androidTestImplementation("androidx.car.app:app-testing:1.7.0") {
        // It is for tests without a phone. On one, it takes over the permission rule and breaks it.
        exclude(group = "org.robolectric")
    }
    androidTestImplementation("androidx.test.ext:junit:1.3.0")
    // Flutter's integration_test puts very old ones into the debug app, and the test has to use the same.
    debugImplementation("androidx.test:runner:1.7.0")
    debugImplementation("androidx.test:rules:1.7.0")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

flutter {
    source = "../.."
}

// App-level Gradle config applied over the `flutter create` scaffold.
// Key additions vs. the default: core-library desugaring (required by
// flutter_local_notifications 17) and the Google Services plugin for Firebase.
// Compatible with AGP 8.x and AGP 9 (no deprecated kotlinOptions block).
plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

android {
    namespace = "com.vidya.vidya_trackit"
    compileSdk = flutter.compileSdkVersion
    // Plugins (firebase_*, geolocator, etc.) require NDK 27; Flutter 3.29 defaults to 26.x.
    ndkVersion = "27.0.12077973"

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.vidya.vidya_trackit"
        minSdk = 23
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    buildTypes {
        release {
            // Debug signing keeps CI simple; swap in a real keystore to ship.
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

fun readEnvValue(key: String): String? {
    val envFile = rootProject.file("../.env")
    if (!envFile.exists()) {
        return null
    }
    return envFile.readLines()
        .map { it.trim() }
        .firstOrNull { it.isNotEmpty() && !it.startsWith("#") && it.startsWith("$key=") }
        ?.substringAfter("=")
        ?.trim()
}

android {
    namespace = "com.renierexpress.renier_express"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.renierexpress.renier_express"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["googleMapsApiKey"] =
            providers.environmentVariable("GOOGLE_MAPS_API_KEY").orNull
                ?: readEnvValue("GOOGLE_MAPS_API_KEY")
                ?: "maps-key"
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

import java.util.Properties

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

// Release signing credentials live in android/key.properties, which is
// gitignored. When it is absent (fresh clone, or CI without secrets) release
// builds fall back to the debug key so `flutter build apk` still works — but
// such an APK must never be distributed. See docs/workflow/APK-DISTRIBUTION.md.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        keystorePropertiesFile.inputStream().use { load(it) }
    }
}
val hasReleaseSigning = keystoreProperties.getProperty("storeFile") != null

// Visual-refresh experiment: RESKIN_BUILD=1 builds the app as a separate
// package ("Renier Reskin") so it installs beside the real app instead of
// replacing it. Without the variable the build is unchanged.
val reskinBuild = providers.environmentVariable("RESKIN_BUILD").orNull == "1"

android {
    namespace = "com.renierexpress.renier_express"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications schedules against java.time, which needs
        // desugaring to run on the API levels below 26 that minSdk still allows.
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = if (reskinBuild) {
            "com.renierexpress.renier_express.reskin"
        } else {
            "com.renierexpress.renier_express"
        }
        resValue(
            "string",
            "app_name",
            if (reskinBuild) "Renier Reskin" else "Renier Express",
        )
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

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                logger.warn(
                    "WARNING: android/key.properties not found - signing release " +
                        "with the DEBUG key. Do not distribute this APK."
                )
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

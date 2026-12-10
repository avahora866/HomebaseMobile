import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing — see README → Release signing. android/key.properties points at the permanent
// keystore; both are gitignored (android/.gitignore) and live only on the machine that builds
// releases. Every release APK has to be signed with the same key, or Android refuses to install it
// over the copy already on the phone.
val keyPropertiesFile = rootProject.file("key.properties")
val hasReleaseKey = keyPropertiesFile.isFile
val keyProperties = Properties().apply {
    if (hasReleaseKey) keyPropertiesFile.inputStream().use { load(it) }
}

fun keyProperty(name: String): String =
    keyProperties.getProperty(name)?.trim()?.takeIf { it.isNotEmpty() }
        ?: throw GradleException("android/key.properties is missing \"$name\" — see README → Release signing")

android {
    namespace = "com.example.homebase_mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.homebase_mobile"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                // Relative paths resolve against android/, where key.properties lives.
                val keystore = rootProject.file(keyProperty("storeFile"))
                if (!keystore.isFile) {
                    throw GradleException("Keystore not found at $keystore (storeFile in android/key.properties)")
                }
                storeFile = keystore
                storePassword = keyProperty("storePassword")
                keyAlias = keyProperty("keyAlias")
                keyPassword = keyProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Left unsigned without the key — the check below stops the build before that matters.
            signingConfig = if (hasReleaseKey) signingConfigs.getByName("release") else null
        }
    }
}

// Fail a release build without the key rather than produce an APK that won't install over the app
// already on the phone. Debug and profile builds don't need it.
tasks.configureEach {
    if (name == "preReleaseBuild" && !hasReleaseKey) {
        doFirst {
            throw GradleException(
                "Release builds must be signed with the Homebase release key, but android/key.properties " +
                    "wasn't found — see README → Release signing. For a throwaway test build, use " +
                    "`flutter build apk --debug`."
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

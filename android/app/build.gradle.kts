import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing. `android/key.properties` (not in git) points at the upload keystore for
// Play. Without it, release builds fall back to this machine's debug key, which is what the
// sideloaded builds from scripts/build-apk.sh have always used.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
val hasUploadKey = keyProperties.getProperty("storeFile") != null

android {
    namespace = "dev.hazelton.knightly"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "dev.hazelton.knightly"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasUploadKey) {
            create("upload") {
                storeFile = file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // CHESS_SIGN_WITH_DEBUG_KEY keeps sideloaded APKs on the debug key even when an
            // upload key is present, so they still install over the copy already on the phone.
            val sideload = System.getenv("CHESS_SIGN_WITH_DEBUG_KEY") == "1"
            signingConfig = signingConfigs.getByName(if (hasUploadKey && !sideload) "upload" else "debug")
        }
    }

    // Sideloaded APKs compress their native libraries to stay under the 30 MiB limit for
    // sending them in chat. Store builds leave them uncompressed, as Play prefers.
    packaging {
        jniLibs {
            useLegacyPackaging = System.getenv("CHESS_COMPRESS_NATIVE_LIBS") == "1"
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

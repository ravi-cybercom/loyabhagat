import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing (M15). The upload key comes from android/key.properties
// (storeFile, storePassword, keyAlias, keyPassword; storeFile is relative to
// android/app) or from the LB_KEYSTORE_PATH, LB_KEYSTORE_PASSWORD,
// LB_KEY_ALIAS and LB_KEY_PASSWORD environment variables. Neither is ever
// committed: key.properties, *.jks and *.keystore are in android/.gitignore.
// Without a key the release build falls back to the debug key so
// `flutter run --release` still works, unless LB_REQUIRE_RELEASE_SIGNING=true,
// which the Play Store build and CI set so an unsigned upload cannot happen.
// See docs/06-deployment-runbook.md.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) FileInputStream(file).use { load(it) }
}

fun signingValue(property: String, environment: String): String? =
    keyProperties.getProperty(property)?.takeIf { it.isNotBlank() }
        ?: System.getenv(environment)?.takeIf { it.isNotBlank() }

val releaseStoreFile = signingValue("storeFile", "LB_KEYSTORE_PATH")
val requireReleaseSigning = System.getenv("LB_REQUIRE_RELEASE_SIGNING") == "true"

android {
    namespace = "org.loyabhagat.loya_bhagat"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The Play Store listing is tied to this id for good: change it only
        // before the first upload.
        applicationId = "org.loyabhagat.loya_bhagat"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // MapLibre needs Android 7 (API 24) or later.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseStoreFile != null) {
            create("release") {
                storeFile = file(releaseStoreFile)
                storePassword = signingValue("storePassword", "LB_KEYSTORE_PASSWORD")
                keyAlias = signingValue("keyAlias", "LB_KEY_ALIAS")
                keyPassword = signingValue("keyPassword", "LB_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = when {
                releaseStoreFile != null -> signingConfigs.getByName("release")
                requireReleaseSigning -> throw GradleException(
                    "LB_REQUIRE_RELEASE_SIGNING is set but no upload key was " +
                        "given. See docs/06-deployment-runbook.md.",
                )
                else -> {
                    logger.warn(
                        "No upload key: signing the release build with the " +
                            "debug key. It cannot be uploaded to the Play Store.",
                    )
                    signingConfigs.getByName("debug")
                }
            }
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

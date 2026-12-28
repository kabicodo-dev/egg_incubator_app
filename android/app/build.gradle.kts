plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Opt in locally with ORG_GRADLE_PROJECT_smarthatchTestBuild=true.
// Never install a test build over the ordinary application's private data.
val smarthatchTestBuild = providers.gradleProperty("smarthatchTestBuild")
    .map { it.toBooleanStrict() }
    .getOrElse(false)

android {
    namespace = "com.example.egg_incubator_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.egg_incubator_app"
        manifestPlaceholders["appLabel"] = "SmartHatch"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        // Owner decision 2026-12-10: embed the build code in the version name so
        // every APK is distinguishable on the device. pubspec stays 1.0.0+1;
        // --build-number=20 renders as 1.0.20 (and 1.0.21-TEST for the test build).
        // Android still upgrades by versionCode, so this changes the label only.
        run {
            val baseName = flutter.versionName ?: "1.0.0"
            val parts = baseName.split(".")
            versionName = if (parts.size >= 2) {
                "${parts[0]}.${parts[1]}.${flutter.versionCode}"
            } else {
                "$baseName.${flutter.versionCode}"
            }
        }
    }

    buildTypes {
        configureEach {
            if (smarthatchTestBuild) {
                applicationIdSuffix = ".test"
                versionNameSuffix = "-TEST"
                manifestPlaceholders["appLabel"] = "SmartHatch TEST"
            }
        }
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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

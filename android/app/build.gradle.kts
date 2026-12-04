plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseSigning = listOf(
    "PETAL_ANDROID_KEYSTORE_PATH",
    "PETAL_ANDROID_KEYSTORE_PASSWORD",
    "PETAL_ANDROID_KEY_ALIAS",
).associateWith { providers.environmentVariable(it).orNull?.takeIf { value -> value.isNotBlank() } }
val hasReleaseSigning = releaseSigning.values.any { it != null }
if (hasReleaseSigning) {
    val missing = releaseSigning.filterValues { it == null }.keys
    require(missing.isEmpty()) { "Incomplete Android release signing configuration: missing ${missing.joinToString()}" }
}

android {
    namespace = "com.example.petal"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_25
        targetCompatibility = JavaVersion.VERSION_25
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.blossomvale.petal"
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

    if (hasReleaseSigning) {
        signingConfigs.create("release") {
            storeFile = file(releaseSigning.getValue("PETAL_ANDROID_KEYSTORE_PATH")!!)
            storeType = "PKCS12"
            storePassword = releaseSigning.getValue("PETAL_ANDROID_KEYSTORE_PASSWORD")!!
            keyAlias = releaseSigning.getValue("PETAL_ANDROID_KEY_ALIAS")!!
            keyPassword = storePassword
        }
    }

    buildTypes {
        release {
            // Keep local and PR release-mode testing available without production credentials.
            signingConfig = signingConfigs.getByName(if (hasReleaseSigning) "release" else "debug")
        }
    }
}

kotlin {
    jvmToolchain(25)
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_25
    }
}

flutter {
    source = "../.."
}

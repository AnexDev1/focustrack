import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Where the release key is; android/key.properties is never committed.
val key = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

android {
    namespace = "com.focustrack.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    defaultConfig {
        applicationId = "com.focustrack.app"
        minSdk = 26 // notification channels and background services
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // `flutter build apk --release --split-per-abi` makes a small file for each
    // kind of processor, and this adds one for all of them.
    if (project.hasProperty("split-per-abi")) splits.abi.isUniversalApk = true
    packaging.jniLibs {
        // Compressed, for a far smaller download; Android unpacks it on install.
        useLegacyPackaging = true
        // Flutter doesn't run on 32-bit x86, so don't look as if we did.
        excludes += "lib/x86/**"
    }

    signingConfigs {
        if (!key.isEmpty) create("release") {
            storeFile = file(key.getProperty("storeFile"))
            storePassword = key.getProperty("storePassword")
            keyAlias = key.getProperty("keyAlias")
            keyPassword = key.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            // Without the key, `flutter run --release` still works, but the
            // result can't update a published FocusTrack.
            signingConfig = signingConfigs.getByName(if (key.isEmpty) "debug" else "release")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.health.connect:connect-client:1.1.0")
}







plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val crySoundResources = layout.buildDirectory.dir("generated/crySoundResources")
val copyCrySounds by tasks.registering(Sync::class) {
    from("../../assets/sound") {
        include("belly_pain.wav", "hungry.wav", "lonely_scared.wav", "tired_discomfort.wav")
        into("raw")
    }
    into(crySoundResources)
}

android {
    namespace = "com.example.esp32_setup"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion
    sourceSets.getByName("main").res.srcDir(crySoundResources)

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    packaging {
        jniLibs.pickFirsts.add("**/libonnxruntime.so")
        jniLibs.pickFirsts.add("**/libc++_shared.so")
    }

    kotlinOptions { jvmTarget = JavaVersion.VERSION_17.toString() }

    defaultConfig {
        // TODO: Specify your own unique Application ID
        // (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.esp32_setup"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

tasks.named("preBuild") {
    dependsOn(copyCrySounds)
}

flutter { 
    source = "../.." 
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

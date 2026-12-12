pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
    // Firebase config from app/google-services.json (Capacitor: classpath com.google.gms:google-services:4.4.4;
    // 4.5.0 is the first release paired with AGP 9 in Capacitor's own upgrade guide).
    id("com.google.gms.google-services") version "4.5.0" apply false
    // Crashlytics: build id + R8 mapping upload for release builds (Capacitor used 3.0.6 on AGP 8).
    id("com.google.firebase.crashlytics") version "3.0.8" apply false
}

include(":app")

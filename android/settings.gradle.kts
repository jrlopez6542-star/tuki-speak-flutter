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
    // F2-2: plugin de Google Services (lee google-services.json del
    // flavor activo). Pin exacto 4.6.0, verificado en Maven Central
    // (dl.google.com) 2026-12-01; AGP 9.3.1 / Gradle 9.5.0.
    id("com.google.gms.google-services") version "4.6.0" apply false
}

include(":app")

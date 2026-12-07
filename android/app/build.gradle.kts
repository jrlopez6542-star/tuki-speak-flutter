import java.util.Properties

plugins {
    id("com.android.application")
    // F2-2: plugin de Google Services (Firebase). Lee el
    // google-services.json del source-set del flavor activo.
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.tuki.tukispeak"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.tuki.tukispeak"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 28
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // F2-2: flavors dev/prod (PLAN-001 §B.7). El flavor dev añade el
    // sufijo '.dev' (com.tuki.tukispeak.dev, nombre «Tuki Dev», icono
    // distinto) y usa android/app/src/dev/google-services.json
    // (proyecto tuki-speak-dev). El flavor prod conserva el
    // applicationId; su google-services.json no existe hasta F6, así
    // que un build --flavor prod falla explícito en el plugin de
    // Google Services (F2-T49). Dev y prod se instalan a la vez sin
    // pisarse (applicationId distinto).
    flavorDimensions += "env"
    productFlavors {
        create("dev") {
            dimension = "env"
            applicationIdSuffix = ".dev"
            versionNameSuffix = "-dev"
        }
        create("prod") {
            dimension = "env"
        }
    }

    // F2-2 (F2-D-03): el debug keystore COMPARTIDO y determinista
    // (SHA-1 registrada en el proyecto dev). Si local.properties define
    // debug.keystore.path, se usa ese keystore; si no, se usa el debug
    // keystore por defecto (~/.android/debug.keystore). En CI el
    // workflow restaura el keystore desde el secreto
    // DEBUG_KEYSTORE_BASE64 y escribe la ruta en local.properties.
    // Credenciales por defecto del debug keystore: android/android,
    // alias androiddebugkey.
    signingConfigs {
        getByName("debug") {
            val keystoreProps = Properties()
            val localPropsFile = rootProject.file("local.properties")
            if (localPropsFile.exists()) {
                localPropsFile.inputStream().use { keystoreProps.load(it) }
            }
            val sharedPath = keystoreProps.getProperty("debug.keystore.path")
            if (sharedPath != null) {
                storeFile = file(sharedPath)
                storePassword =
                    keystoreProps.getProperty("debug.keystore.password", "android")
                keyAlias = keystoreProps.getProperty("debug.key.alias", "androiddebugkey")
                keyPassword =
                    keystoreProps.getProperty("debug.key.password", "android")
            }
        }
    }

    buildTypes {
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

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.flutter_ad_plugin_example"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.flutter_ad_plugin_example"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // CloudX core (io.cloudx:sdk 4.13.0) is pulled by the flutter_ad_cloudx
    // plugin. CloudX ad-network adapters are host-owned and intentionally not
    // declared here; adding them alongside the Pangle adapters below requires
    // aligning each partner SDK version. See docs/CLOUDX_INTEGRATION.md.

    implementation("com.pangle.global:mintegral-adapter:17.2.21.0")
    implementation("com.pangle.global:moloco-adapter:4.14.0.0")
    implementation("com.pangle.global:unity-adapter:4.21.0.0")
    implementation("com.pangle.global:vungle-adapter:7.8.0.0")
    implementation("com.pangle.global:admob-adapter:25.5.0.0")
    implementation("com.pangle.global:applovin-adapter:13.6.3.0")
    implementation("com.pangle.global:ironsource-adapter:9.6.0.0")
    implementation("com.pangle.global:inmobi-adapter:11.5.1.0")
    implementation("com.pangle.global:dtexchange-adapter:8.5.1.0")
    implementation("com.pangle.global:bigo-adapter:6.1.0.0")

    debugImplementation("com.pangle.global:test-suite:0.2.22")
}

configurations.all {
    resolutionStrategy.eachDependency {
        if (requested.group == "androidx.lifecycle") {
            useVersion("2.10.0")
            because("google_mobile_ads 9.2.0 pulls lifecycle 2.11.0 which requires compileSdk 37 / AGP 9.1.0")
        }
    }
}

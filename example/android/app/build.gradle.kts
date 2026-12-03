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
        applicationId = "io.cloudx.sample"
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

repositories {
    maven("https://jfrog.anythinktech.com/artifactory/overseas_sdk") {
        content { includeModuleByRegex("com\\.anythink\\.sdk", "adapter-tpn-.*") }
    }
    maven("https://dl-maven-android.mintegral.com/repository/mbridge_android_sdk_oversea") {
        content { includeGroup("com.mbridge.msdk.oversea") }
    }
    maven("https://repo.fyber.com/marketplace") {
        content { includeGroupByRegex("com\\.fyber(\\..*)?") }
    }
    maven("https://android-sdk.is.com/") {
        content { includeGroup("com.ironsource.sdk") }
    }
    maven("https://artifactory.bidmachine.io/bidmachine") {
        content {
            includeGroupByRegex("io\\.bidmachine(\\..*)?")
            includeGroup("com.explorestack")
        }
    }
}

dependencies {
    constraints {
        implementation("androidx.lifecycle:lifecycle-runtime-compose:2.10.0") {
            version { strictly("2.10.0") }
            because("Lifecycle 2.11 requires compileSdk 37 and AGP 9.1")
        }
    }

    // AdMob
    implementation("com.google.ads.mediation:applovin:13.6.3.0")
    implementation("com.google.ads.mediation:facebook:6.22.0.1")
    implementation("com.google.ads.mediation:pangle:8.4.0.5.0")
    implementation("com.google.ads.mediation:vungle:7.8.0.0")
    implementation("com.google.ads.mediation:mintegral:17.2.21.0")
    implementation("com.google.ads.mediation:unity:4.21.0.0")
    implementation("com.google.ads.mediation:ironsource:9.7.0.0")
    implementation("com.google.ads.mediation:inmobi:11.5.1.0")
    implementation("com.google.ads.mediation:fyber:8.5.1.0")
    implementation("com.google.ads.mediation:moloco:4.14.0.0")
    implementation("com.google.ads.mediation:bidmachine:3.8.0.1")
    implementation("com.google.ads.mediation:bigo:6.1.0.0")

    // MAX
    implementation("com.applovin.mediation:google-adapter:25.5.0.0")
    implementation("com.applovin.mediation:facebook-adapter:6.22.0.1")
    implementation("com.applovin.mediation:bytedance-adapter:8.4.0.5.0")
    implementation("com.applovin.mediation:vungle-adapter:7.8.0.0")
    implementation("com.applovin.mediation:mintegral-adapter:17.2.21.0")
    implementation("com.applovin.mediation:unityads-adapter:4.21.0.1")
    implementation("com.applovin.mediation:ironsource-adapter:9.7.0.0.0")
    implementation("com.applovin.mediation:inmobi-adapter:11.5.1.0")
    implementation("com.applovin.mediation:fyber-adapter:8.5.1.0")
    implementation("com.applovin.mediation:moloco-adapter:4.14.0.0")
    implementation("com.applovin.mediation:bidmachine-adapter:3.8.0.1")
    implementation("com.applovin.mediation:bigoads-adapter:6.1.0.0")

    // TopOn（含自家 ADX 必选模块；iOS 端 TPNiOS 已内置 ADX）
    implementation("com.anythink.sdk:adapter-tpn-sdm:6.5.80.1.0")
    implementation("com.smartdigimkttech.sdk:smartdigimkttech-sdk:6.5.80")
    implementation("com.anythink.sdk:adapter-tpn-admob:25.5.0.1.2")
    implementation("com.anythink.sdk:adapter-tpn-applovin:13.6.3.1.0")
    implementation("com.anythink.sdk:adapter-tpn-facebook:6.22.0.1.1")
    implementation("com.anythink.sdk:adapter-tpn-pangle:8.3.0.4.1.1")
    implementation("com.anythink.sdk:adapter-tpn-vungle:7.8.0.1.0")
    implementation("com.anythink.sdk:adapter-tpn-mintegral:17.2.21.1.2")
    implementation("com.anythink.sdk:adapter-tpn-unityads:4.21.0.1.1")
    implementation("com.anythink.sdk:adapter-tpn-ironsource:9.6.0.1.1")
    implementation("com.anythink.sdk:adapter-tpn-inmobi:11.5.1.1.1")
    implementation("com.anythink.sdk:adapter-tpn-fyber:8.5.0.1.1")
    implementation("com.anythink.sdk:adapter-tpn-moloco:4.13.0.1.1")
    implementation("com.anythink.sdk:adapter-tpn-bidmachine:3.8.0.1.2")
    implementation("com.anythink.sdk:adapter-tpn-bigo:6.1.0.1.1")

    // Pangle Mediation (Meta & BidMachine unavailable officially)
    implementation("com.pangle.global:admob-adapter:25.5.0.0")
    implementation("com.pangle.global:applovin-adapter:13.6.3.0")
    implementation("com.pangle.global:vungle-adapter:7.8.0.0")
    implementation("com.pangle.global:mintegral-adapter:17.2.21.0")
    implementation("com.pangle.global:unity-adapter:4.21.0.0")
    implementation("com.pangle.global:ironsource-adapter:9.6.0.0")
    implementation("com.pangle.global:inmobi-adapter:11.5.1.0")
    implementation("com.pangle.global:dtexchange-adapter:8.5.1.0")
    implementation("com.pangle.global:moloco-adapter:4.14.0.0")
    implementation("com.pangle.global:bigo-adapter:6.1.0.0")

    // CloudX
    implementation("io.cloudx:adapter-googlewaterfall:25.5.0.0")
    implementation("io.cloudx:adapter-applovin:13.6.3.2")
    implementation("io.cloudx:adapter-meta:6.22.0.2")
    implementation("io.cloudx:adapter-pangle:8.4.0.5.0")
    implementation("io.cloudx:adapter-vungle:7.7.9.1")
    implementation("io.cloudx:adapter-mintegral:17.1.91.0")
    implementation("io.cloudx:adapter-unityads:4.21.0.2")
    implementation("io.cloudx:adapter-levelplay:9.7.0.0")
    implementation("io.cloudx:adapter-inmobi:11.5.1.0")
    implementation("io.cloudx:adapter-digitalturbine:8.5.0.0")
    implementation("io.cloudx:adapter-moloco:4.13.0.2")
    implementation("io.cloudx:adapter-bidmachine:3.8.0.1")
    implementation("io.cloudx:adapter-bigo:6.1.0.0")
}

// The Pangle mediation SDK already ships the Pangle ad classes via pag-sdk-ad.
// Keep it as the sole Pangle runtime for the inbound mediation adapters.
configurations.configureEach {
    exclude(group = "com.pangle.global", module = "pag-sdk")
}

flutter {
    source = "../.."
}

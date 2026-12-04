# 🚀 flutter_ad_plugin

![Version](https://img.shields.io/badge/version-0.4.1-blue.svg)
![Dart](https://img.shields.io/badge/Dart-%5E3.10.0-0175C2.svg)
![Flutter](https://img.shields.io/badge/Flutter-%3E%3D3.24.0-02569B.svg)
![Platforms](https://img.shields.io/badge/Platforms-Android%20%7C%20iOS-success.svg)
![Matrix](https://img.shields.io/badge/Mediation-5%20Platforms%20%C3%97%2013%20Networks-orange.svg)

一组由 JSON 配置驱动的模块化 Flutter 广告编排插件，支持 **AdMob、AppLovin MAX、TopOn、Pangle Mediation 和 CloudX**。Core 负责广告加载、缓存、瀑布流、全屏展示互斥、冷却控制（`ad_cd`）、全链路事件归因与资源释放；宿主应用按需引入平台分包，并在原生层配置所需聚合广告源、凭据、归因与 Native UI。

> [!TIP]
> **🤖 AI 一句话集成入口**：如果要让 AI Coding Agent 为新项目或已有项目全量/按需集成平台、广告源、iOS 归因与冲突消解，请直接将 [AI 辅助全流程集成指南](AI_INTEGRATION_GUIDE.md) 连同一句需求发给 AI。
>
> **🔄 旧版本升级迁移**：已接入 `0.1.x`–`0.3.x` 的宿主工程可直接参考 [迁移指南](MIGRATION.md) 或使用其中的 AI 升级 Prompt 完成迁移。
>
> **🧪 Demo 快速体验**：查看 [Demo 运行说明](example/README.md)，运行 `cd example && flutter run` 即可体验单平台测试、混合业务瀑布流及五大原生 Debug UI。

> [!IMPORTANT]
> **🔬 iOS 启用 Pangle 测试套件 / TopOn Debug UI（联调必看）**：
> Android Debug 默认自带调试工具；**iOS 必须在执行 `pod install` 与 `flutter run` 时传入环境变量**（否则界面点击 Pangle / TopOn 调试器会提示缺少调试套件）：
> ```bash
> (cd example/ios && ENABLE_PANGLE_TEST_SUITE=1 pod install)
> # 如需同时启用 TopOn Debug UI：
> (cd example/ios && ENABLE_PANGLE_TEST_SUITE=1 ENABLE_TOPON_DEBUG_UI=1 pod install)
>
> cd example && ENABLE_PANGLE_TEST_SUITE=1 ENABLE_TOPON_DEBUG_UI=1 flutter run --debug
> ```
> 发版前请在不带上述环境变量的情况下重新运行 `pod install`，将调试套件从工程中移除。

---

## 📋 环境与平台能力概览

| 聚合平台 | 分包名称 | 绑定的原生核心 SDK | 支持的广告格式 | 原生调试工具 |
| --- | --- | --- | --- | --- |
| **AdMob** | `flutter_ad_admob` | `google_mobile_ads ^9.2.0`<br>(Android `play-services-ads:25.5.0` / iOS `13.11.0`) | 开屏、插屏、激励、激励插屏、Native、双 Native、Banner | `openAdInspector()` |
| **AppLovin MAX** | `flutter_ad_max` | `applovin_max ^4.6.4`<br>(Android & iOS `13.6.3`) | 开屏、插屏、激励、Native、Banner（MREC 见原生视图） | `await showMediationDebugger()` |
| **TopOn** | `flutter_ad_topon` | `secmtp_sdk 1.0.18`<br>(Android `core-tpn:6.6.41` / iOS `TPNiOS 6.5.82`) | 开屏、插屏、激励、Native、Banner | `await showDebugger()` |
| **Pangle Mediation** | `flutter_ad_pangle` | Android `pag-sdk-m:8.4.6.6`<br>iOS `Ads-Global-M 8.4.7.0` | 开屏、插屏、激励 | `await showDebugger()` |
| **CloudX** | `flutter_ad_cloudx` | `cloudx_flutter ^3.13.0`<br>(Android `io.cloudx:sdk:4.13.0` / iOS `CloudXCore 3.13.0`) | 插屏、激励 | `await showDebugger()` |

### 🗺️ 集成路线图（5 步完成从 0 到 1 接入）

```mermaid
flowchart LR
  S1["📦 Step 1<br/>pubspec 按需加分包<br/>关闭 iOS SwiftPM"] --> S2["🌐 Step 2<br/>Android Gradle<br/>iOS Podfile & 去冲突"]
  S2 --> S3["🛡️ Step 3<br/>双端凭据 / 混淆<br/>ATT & SKAN 归因"]
  S3 --> S4["💻 Step 4<br/>AdPlugin 初始化<br/>JSON & Native UI"]
  S4 --> S5["🧪 Step 5<br/>5 平台 Debug UI<br/>双端构建门禁验证"]
```

### 🧭 目录导航

- [📦 Step 1：安装 Flutter 分包](#-step-1安装-flutter-分包)
- [🌐 Step 2：集成聚合广告源（Mediation Networks）](#-step-2集成聚合广告源mediation-networks)
  - [2.1 全平台 5 × 13 广告源版本矩阵](#21-全平台-5--13-广告源版本矩阵)
  - [🤖 2.2 Android 广告源集成](#-22-android-广告源集成)
  - [🍎 2.3 iOS 广告源集成与冲突消解](#-23-ios-广告源集成与冲突消解)
- [🛡️ Step 3：双端凭据、混淆与 iOS 归因隐私](#-step-3双端凭据混淆与-ios-归因隐私)
- [💻 Step 4：Flutter 业务初始化与广告调用](#-step-4flutter-业务初始化与广告调用)
- [🧪 Step 5：Debug UI 联调、验证与排错速查](#-step-5debug-ui-联调验证与排错速查)
- [🏗️ 附录：架构设计、API 契约与测试 ID](#-附录架构设计api-契约与测试-id)

---

## 📦 Step 1：安装 Flutter 分包

本仓库采用**解耦子包 + Dart Pub Workspace** 架构（根目录 [pubspec.yaml](pubspec.yaml) 声明 Workspace，全仓统一 `flutter_lints: ^6.0.0` 及严格静态分析规则）。宿主工程按需引入所需聚合平台即可（例如只用 AdMob + MAX 时，无需打包 TopOn、Pangle 或 CloudX 的原生 SDK）。

> [!NOTE]
> **包边界与导出规范**：`0.4.0` 起所有子包均严格遵循 Flutter 官方 `lib/` + `lib/src/` 目录约定并彻底收口公开 API（不保留旧版顶层兼容入口）：外部代码一律只通过对应平台包主入口（如 `package:flutter_ad_admob/flutter_ad_admob.dart`）或 `package:flutter_ad_core/flutter_ad_core.dart` 导入。旧项目升级对照详见 [MIGRATION.md](MIGRATION.md)。

| 分包 | 路径 | 说明 |
| --- | --- | --- |
| `flutter_ad_core` | `packages/flutter_ad_core` | 核心编排引擎（零广告 SDK 依赖） |
| `flutter_ad_admob` | `packages/flutter_ad_admob` | AdMob 适配器（自动间接依赖并导出 `flutter_ad_core`） |
| `flutter_ad_max` | `packages/flutter_ad_max` | AppLovin MAX 适配器（自动间接依赖并导出 `flutter_ad_core`） |
| `flutter_ad_topon` | `packages/flutter_ad_topon` | TopOn 适配器（Kotlin + Swift 原生调试桥接，自动间接依赖并导出 `flutter_ad_core`） |
| `flutter_ad_pangle` | `packages/flutter_ad_pangle` | Pangle 聚合适配器（Kotlin + Swift 原生桥接，自动间接依赖并导出 `flutter_ad_core`） |
| `flutter_ad_cloudx` | `packages/flutter_ad_cloudx` | CloudX 适配器（自动间接依赖并导出 `flutter_ad_core`） |

### 在 `pubspec.yaml` 中按需引入

> [!IMPORTANT]
> **必须关闭 iOS SwiftPM**：只要 iOS 端需要通过 CocoaPods 接入任何第三方广告源适配器（包含 AdMob 的 Mediation Adapter），**必须在 `pubspec.yaml` 中配置 `enable-swift-package-manager: false`**，否则 `google_mobile_ads` 会与 CocoaPods 中的 Adapter 各自拉取一份 `Google-Mobile-Ads-SDK` 造成重复冲突。

```yaml
dependencies:
  flutter:
    sdk: flutter

  # 按宿主需要保留或删减以下平台分包（保持同一 Git tag）：
  flutter_ad_admob:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_admob
      ref: v0.4.3

  flutter_ad_max:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_max
      ref: v0.4.3

  # 如需 TopOn / Pangle Mediation / CloudX，按需取消注释：
  # flutter_ad_topon:
  #   git:
  #     url: https://github.com/yanmingLiu/flutter_ad_plugin.git
  #     path: packages/flutter_ad_topon
  #     ref: v0.4.3
  # flutter_ad_pangle:
  #   git:
  #     url: https://github.com/yanmingLiu/flutter_ad_plugin.git
  #     path: packages/flutter_ad_pangle
  #     ref: v0.4.3
  # flutter_ad_cloudx:
  #   git:
  #     url: https://github.com/yanmingLiu/flutter_ad_plugin.git
  #     path: packages/flutter_ad_cloudx
  #     ref: v0.4.3

flutter:
  config:
    enable-swift-package-manager: false
  uses-material-design: true
```

<details>
<summary>补充：显式导入 flutter_ad_core 与旧版宿主迁移</summary>

1. 平台分包已重导出 `flutter_ad_core`，默认无需单独声明。如确实需要与平台分包同时显式声明 `flutter_ad_core`（直接 `import 'package:flutter_ad_core/flutter_ad_core.dart';`），请使用相同 `git.url` 与 `git.path: packages/flutter_ad_core`，且**必须把 `git.ref` 设为 `v0.4.3` 对应的完整 40 位 commit SHA**（不能填 `ref: v0.4.3`，因为平台包的 `path: ../flutter_ad_core` 相对依赖会被 Dart pub 解析为 commit SHA，填 tag 名会触发 `flutter pub get` 依赖冲突）：
   ```shell
   git ls-remote --tags https://github.com/yanmingLiu/flutter_ad_plugin.git refs/tags/v0.4.3 'refs/tags/v0.4.3^{}' | tail -n 1 | awk '{print $1}'
   ```
2. **从旧版本迁移**：移除旧的 `flutter_ad_plugin` 根包或已删除的 `flutter_ad_core/{ad_plugin,engine,models,platform}.dart` 导入，按 [MIGRATION.md](MIGRATION.md) 统一收口到平台包主入口与 `AdPlugin`。

</details>

---

## 🌐 Step 2：集成聚合广告源（Mediation Networks）

> [!NOTE]
> **核心设计原则**：第三方广告源（Meta、Pangle、Mintegral、Liftoff、Unity、ironSource、InMobi、DT Exchange、Moloco、BidMachine、BIGO 等）属于原生层依赖，**全部在宿主 App 的 Android Gradle 与 iOS CocoaPods 中按需配置**，插件包本身不捆绑任何第三方源，避免未使用的项目背负包体积和隐私合规负担。
>
> **跨平台共存原则**：当宿主同时使用多个聚合平台时，**所有平台必须共享同一套底层原生广告源 SDK 版本**（例如全工程只能有一份 Pangle 运行时、一份 `AppLovinSDK`、一份 `BidMachine`、一份 `MolocoSDKiOS`）。下方版本表已在 [example](example/README.md#-全平台广告源接入矩阵5--13) 完成双端实测对齐。

### 2.1 全平台 5 × 13 广告源版本矩阵

> 图例：`✅` 官方仓库标准接入或内置；`🧩` 通过本地 `.xcframework` / `LocalPodspecs` / `exclude` 去冲突接入；`❌` 官方未提供；`A:` Android Gradle 依赖版本，`I:` iOS Pod / 本地 Framework 版本。

| 广告源 | AdMob | AppLovin MAX | TopOn | Pangle Mediation | CloudX |
| --- | --- | --- | --- | --- | --- |
| **AdMob** | ✅ 内置 (`play-services-ads:25.5.0` / `13.11.0`) | ✅ A: `25.5.0.0`<br>✅ I: `13.11.0.0` | ✅ A: `25.5.0.1.2`<br>✅ I: `13.11.0.2.0` | ✅ A: `25.5.0.0`<br>🧩 I: 本地 `PAGMAdmobAdapter.xcframework` | ✅ A: `25.5.0.0`<br>✅ I: `13.11.0.0` |
| **AppLovin** | ✅ A: `13.6.3.0`<br>✅ I: `13.6.3.0` | ✅ 内置 (`applovin-sdk:13.6.3` / `13.6.3`) | ✅ A: `13.6.3.1.0`<br>🧩 I: 本地 Podspec `13.6.4.2.1` | ✅ A: `13.6.3.0`<br>✅ I: `13.6.3.0` | ✅ A: `13.6.3.2`<br>✅ I: `13.6.3.1` |
| **Meta** | ✅ A: `6.22.0.1`<br>✅ I: `6.22.0.0` | ✅ A: `6.22.0.1`<br>✅ I: `6.22.0.4` | ✅ A: `6.22.0.1.1`<br>✅ I: `6.22.0.2.1` | ❌ 官方未提供 | ✅ A: `6.22.0.2`<br>✅ I: `6.22.0.1` |
| **Pangle** | 🧩 A: `8.4.0.5.0` (excl `pag-sdk`)<br>🧩 I: 本地 Podspec `8.4.0.8.0` | 🧩 A: `8.4.0.5.0` (excl `pag-sdk`)<br>🧩 I: 本地 Podspec `8.4.0.9.0` | 🧩 A: `8.3.0.4.1.1` (excl `pag-sdk`)<br>🧩 I: 本地 Podspec `8.4.0.9.2.0` | ✅ 内置 (`pag-sdk-m:8.4.6.6` / `Ads-Global-M 8.4.7.0`) | 🧩 A: `8.4.0.5.0` (excl `pag-sdk`)<br>🧩 I: 本地 Podspec `8.3.0.9.0` |
| **Liftoff (Vungle)** | ✅ A: `7.8.0.0`<br>✅ I: `7.7.8.0` | ✅ A: `7.8.0.0`<br>✅ I: `7.7.8.0` | ✅ A: `7.8.0.1.0`<br>✅ I: `7.7.8.2.0` | ✅ A: `7.8.0.0`<br>✅ I: `7.7.8.0` | ✅ A: `7.7.9.1`<br>✅ I: `7.7.8.0` |
| **Mintegral** | ✅ A: `17.2.21.0`<br>✅ I: `8.1.6.0` | ✅ A: `17.2.21.0`<br>✅ I: `8.1.6.0.0` | ✅ A: `17.2.21.1.2`<br>✅ I: `8.1.6.2.0` | ✅ A: `17.2.21.0`<br>✅ I: `8.1.6.0` | ✅ A: `17.1.91.0`<br>✅ I: `8.1.6.1` |
| **Unity** | ✅ A: `4.21.0.0`<br>✅ I: `4.20.1.0` | ✅ A: `4.21.0.1`<br>✅ I: `4.20.1.0` | ✅ A: `4.21.0.1.1`<br>✅ I: `4.20.1.2.0` | ✅ A: `4.21.0.0`<br>✅ I: `4.20.1.0` | ✅ A: `4.21.0.2`<br>✅ I: `4.20.1.1` |
| **ironSource (LevelPlay)** | ✅ A: `9.7.0.0`<br>✅ I: `9.6.1.0.0` | ✅ A: `9.7.0.0.0`<br>✅ I: `9.6.1.0.0` | ✅ A: `9.6.0.1.1`<br>✅ I: `9.6.1.0.2.0` | ✅ A: `9.6.0.0`<br>✅ I: `9.6.1.0` | ✅ A: `9.7.0.0`<br>❌ I: 官方未发布 Pod |
| **InMobi** | ✅ A: `11.5.1.0`<br>✅ I: `11.5.0.0` | ✅ A: `11.5.1.0`<br>✅ I: `11.5.0.0` | ✅ A: `11.5.1.1.1`<br>✅ I: `11.5.0.2.0` | ✅ A: `11.5.1.0`<br>✅ I: `11.5.0.0` | ✅ A: `11.5.1.0`<br>✅ I: `11.5.0.0` |
| **DT Exchange (Fyber)** | ✅ A: `8.5.1.0`<br>✅ I: `8.5.1.0` | ✅ A: `8.5.1.0`<br>✅ I: `8.5.1.0` | ✅ A: `8.5.0.1.1`<br>✅ I: `8.5.1.2.1` | ✅ A: `8.5.1.0`<br>✅ I: `/Custom 8.5.0.0` | ✅ A: `8.5.0.0`<br>✅ I: `8.5.1.0` |
| **Moloco** | ✅ A: `4.14.0.0`<br>✅ I: `4.11.1.0` | ✅ A: `4.14.0.0`<br>✅ I: `4.11.1.1` | ✅ A: `4.13.0.1.1`<br>✅ I: `4.11.1.2.0` | ✅ A: `4.14.0.0`<br>✅ I: `/Custom 4.12.0.0` | ✅ A: `4.13.0.2`<br>✅ I: `4.11.1.1` |
| **BidMachine** | ✅ A: `3.8.0.1`<br>✅ I: `3.8.2.0` | ✅ A: `3.8.0.1`<br>✅ I: `3.8.2.0.0` | ✅ A: `3.8.0.1.2`<br>✅ I: `3.8.2.2.1` | ❌ 官方未提供 | ✅ A: `3.8.0.1`<br>✅ I: `3.8.2.1` |
| **BIGO** | ✅ A: `6.1.0.0`<br>✅ I: `6.1.0.0` | ✅ A: `6.1.0.0`<br>✅ I: `6.1.0.1` | ✅ A: `6.1.0.1.1`<br>✅ I: `6.1.0.2.0` | ✅ A: `6.1.0.0`<br>✅ I: `6.1.0.0` | ✅ A: `6.1.0.0`<br>✅ I: `6.1.0.0` |

---

### 🤖 2.2 Android 广告源集成

在宿主 `android/app/build.gradle.kts` 中完成以下 4 项配置（按实际选用的平台与广告源裁剪）：

#### ① 基础构建参数
- `compileSdk = 36`、`minSdk = maxOf(flutter.minSdkVersion, 24)`、`JavaVersion.VERSION_17`、`multiDexEnabled = true`。

#### ② 按需添加 Maven 仓库（`app/build.gradle.kts`）
```kotlin
repositories {
    // 接入 TopOn 源时需要：
    maven("https://jfrog.anythinktech.com/artifactory/overseas_sdk") {
        content { includeModuleByRegex("com\\.anythink\\.sdk", "adapter-tpn-.*") }
    }
    // 接入 Mintegral 源时需要：
    maven("https://dl-maven-android.mintegral.com/repository/mbridge_android_sdk_oversea") {
        content { includeGroup("com.mbridge.msdk.oversea") }
    }
    // 接入 DT Exchange (Fyber) 源时需要：
    maven("https://repo.fyber.com/marketplace") {
        content { includeGroupByRegex("com\\.fyber(\\..*)?") }
    }
    // 接入 ironSource (LevelPlay) 源时需要：
    maven("https://android-sdk.is.com/") {
        content { includeGroup("com.ironsource.sdk") }
    }
    // 接入 BidMachine 源时需要（务必同时放行 com.explorestack 传递依赖）：
    maven("https://artifactory.bidmachine.io/bidmachine") {
        content {
            includeGroupByRegex("io\\.bidmachine(\\..*)?")
            includeGroup("com.explorestack")
        }
    }
}
```

#### ③ 按平台分组添加 Adapter 依赖（`app/build.gradle.kts`）
```kotlin
dependencies {
    // 防止某些 Adapter 拉升 Lifecycle 2.11（要求 compileSdk 37 和 AGP 9.1）
    constraints {
        implementation("androidx.lifecycle:lifecycle-runtime-compose:2.10.0") {
            version { strictly("2.10.0") }
            because("Lifecycle 2.11 requires compileSdk 37 and AGP 9.1")
        }
    }

    // 1. AdMob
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

    // 2. MAX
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

    // 3. TopOn（含 Android 自家 ADX 必选模块；iOS 端 TPNiOS 已内置）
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

    // 4. Pangle Mediation（Meta 与 BidMachine 官方暂未提供）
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

    // 5. CloudX（4.13.0，勿将 bidmachine 升至 4.0.0.1 以免跨大版本冲突）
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
```

#### ④ Android Pangle 双 SDK 去冲突与 TopOn / CloudX 注意事项
- **当且仅当宿主接入了 `flutter_ad_pangle` 时**，在 `app/build.gradle.kts` 末尾追加以下配置，全局排除普通版 `pag-sdk`，统一复用 `pag-sdk-m` 内置的 `pag-sdk-ad`：
  ```kotlin
  configurations.configureEach {
      exclude(group = "com.pangle.global", module = "pag-sdk")
  }
  ```
- **若未接入 `flutter_ad_pangle`**，则**不要**添加该段 `exclude`。
- **TopOn 单独接入时需显式引入底层广告 SDK**：TopOn `adapter-tpn-*` 的 Maven POM **不传递引入第三方广告 SDK 本体**（且勿使用停留在 `6.5.40`、引用 `core-tpn:6.6.41` 已移除内部类的旧版 Adapter）。多平台共存时底层 SDK 由 AdMob / MAX / Pangle / CloudX 的 Adapter 带入；若宿主仅接入 TopOn，请自行补充各网络原生 SDK 依赖。
- **CloudX `adapter-levelplay:9.7.0.0`**：内部注册为 Mediator（`io.cloudx.mediator.levelplay`）而非普通第三方 Bidder，用于与 LevelPlay 协作调试。

---

### 🍎 2.3 iOS 广告源集成与冲突消解

#### ① 多平台共存冲突决策表（按宿主实际组合对号入座）

| 冲突点 | 触发条件 | 解决办法 | 未触发条件时 |
| --- | --- | --- | --- |
| **Pangle 双 SDK 冲突**<br>(`Ads-Global` vs `Ads-Global-M`) | 接入了 `flutter_ad_pangle`，且把 Pangle 当作 AdMob / MAX / TopOn / CloudX 的广告源 | 统一使用 `LocalPodspecs/` 本地 Podspec（`GoogleMobileAdsMediationPangle`、`AppLovinMediationByteDanceAdapter`、`TPNMediationPangleAdapter`、`CloudXPangleAdapter`），将 `Ads-Global` 替换为 `Ads-Global-M` | **未接入** `flutter_ad_pangle` 时，直接写官方 Pod（如 `GoogleMobileAdsMediationPangle` 等） |
| **`AppLovinSDK` 死锁**<br>(`13.6.3` vs `13.6.4`) | 同时接入 `flutter_ad_max`（锁 `13.6.3`）和 `flutter_ad_topon`（且需要 AppLovin 源） | 使用本地 `LocalPodspecs/TPNMediationApplovinAdapter.podspec`（放宽至 `>= 13.6.0` 共享 `13.6.3`） | 未同时接入 MAX 时直接写官方 `TPNMediationApplovinAdapter` |
| **Pangle Mediation 特殊源** | 接入 `flutter_ad_pangle` 且需要 AdMob / DT / Moloco | **AdMob 源**用本地 `PAGMAdmobAdapter.xcframework`（官方未发 Pod）；**DT / Moloco** 用 `/Custom` subspec 复用全局 SDK 版本 | — |
| **TopOn `secmtp_sdk` 缺依赖** | 接入 `flutter_ad_topon` | 在 `post_install` 中调用 `flutter_ad_topon_configure_secmtp_sdk(installer)` | 不接入 TopOn 时无需调用 |
| **`BigoADS` 模拟器构建报错** | 任意平台接入 `bigo` 广告源 | 在 `post_install` 与 `post_integrate` 中清理 `BigoADS.*.xcconfig` 遗留的 Xcode 12 排除 `arm64` 配置（否则 iOS 26+ Apple Silicon 模拟器直接构建失败） | 不接入 `bigo` 时无需处理 |

#### ② 1 个本地静态 Framework（`example/ios/Runner/Frameworks/`）

> 当工程中存在 `flutter_ad_pangle` 且 Pangle Mediation 需要聚合 AdMob 源时（官方未发 Pod），将以下框架复制到宿主 `ios/Runner/Frameworks/`，在 Xcode `Runner` target 中链接（**`Do Not Embed`**，CocoaPods 会自动注入 `-ObjC`）：

| 本地文件 | 聚合方向 | 内部版本 | 核心类 |
| --- | --- | --- | --- |
| `PAGMAdmobAdapter.xcframework` | Pangle Mediation → AdMob | `12.10.0.0` | `PAGMAdMobNetworkAdapter` |

#### ③ 5 个本地去冲突 Podspec 源码（放在宿主 `ios/LocalPodspecs/`）

<details>
<summary>展开复制：GoogleMobileAdsMediationPangle / AppLovinMediationByteDanceAdapter / TPNMediationPangleAdapter / TPNMediationApplovinAdapter / CloudXPangleAdapter</summary>

`ios/LocalPodspecs/GoogleMobileAdsMediationPangle.podspec`：
```ruby
Pod::Spec.new do |s|
  s.name             = 'GoogleMobileAdsMediationPangle'
  s.version          = '8.4.0.8.0'
  s.summary          = 'Pangle adapter used for mediation with the Google Mobile Ads SDK (reuses Ads-Global-M instead of Ads-Global).'
  s.homepage         = 'https://developers.google.com/admob/ios/mediation/pangle'
  s.license          = { :type => 'Apache 2.0', :text => 'Copyright 2022 Google LLC' }
  s.author           = 'Google LLC'
  s.source           = {
    :http => 'https://dl.google.com/googleadmobadssdk/mediation/ios/pangle/PangleAdapter-8.4.0.8.0.zip',
  }
  s.ios.deployment_target = '13.0'
  s.swift_version    = '5.0'
  s.static_framework = true
  s.requires_arc     = true
  s.vendored_frameworks = 'PangleAdapter-8.4.0.8.0/PangleAdapter.xcframework'
  s.preserve_paths   = 'PangleAdapter-8.4.0.8.0/README.md'
  s.pod_target_xcconfig = { 'OTHER_LDFLAGS' => '-ObjC' }
  s.dependency 'Google-Mobile-Ads-SDK', '~> 13.6'
  s.dependency 'Ads-Global-M'
end
```

`ios/LocalPodspecs/AppLovinMediationByteDanceAdapter.podspec`：
```ruby
Pod::Spec.new do |s|
  s.name             = 'AppLovinMediationByteDanceAdapter'
  s.version          = '8.4.0.9.0'
  s.summary          = 'ByteDance adapter used for mediation with the AppLovin MAX SDK (reuses Ads-Global-M instead of Ads-Global).'
  s.homepage         = 'https://github.com/CocoaPods/Specs/search?o=desc&q=AppLovinMediationByteDanceAdapter&s=indexed'
  s.license          = { :type => 'Commercial License', :text => 'Copyright 2025 AppLovin Corp. All rights reserved.' }
  s.author           = 'AppLovin Corporation'
  s.source           = {
    :http => 'https://artifacts.applovin.com/ios/com/applovin/mediation/bytedance-adapter/AppLovinMediationByteDanceAdapter-8.4.0.9.0.zip',
    :type => 'zip',
  }
  s.ios.deployment_target = '12.0'
  s.swift_version    = '5.0'
  s.static_framework = true
  s.vendored_frameworks = 'AppLovinMediationByteDanceAdapter-8.4.0.9.0/AppLovinMediationByteDanceAdapter.xcframework'
  s.pod_target_xcconfig = { 'OTHER_LDFLAGS' => '-ObjC' }
  s.dependency 'AppLovinSDK', '>= 13.0.0'
  s.dependency 'Ads-Global-M'
end
```

`ios/LocalPodspecs/TPNMediationPangleAdapter.podspec`：
```ruby
Pod::Spec.new do |s|
  s.name             = 'TPNMediationPangleAdapter'
  s.version          = '8.4.0.9.2.0'
  s.summary          = 'TPNPangleAdapter used for mediation with the TopOn SDK (reuses Ads-Global-M instead of Ads-Global).'
  s.homepage         = 'https://github.com/CocoaPods/Specs/search?o=desc&q=TPNPangleAdapter&s=indexed'
  s.license          = { :type => 'MIT' }
  s.author           = { 'topon' => 'mct-js@toponad.com' }
  s.source           = {
    :http => 'https://topon-sdk-release.oss-accelerate.aliyuncs.com/TPN_Release/iosnetwork_2/AnyThinkPangleAdapter/8.4.0.9.2.0/AnyThinkPangleAdapter-8.4.0.9.2.0.zip',
    :type => 'zip',
  }
  s.ios.deployment_target = '12.0'
  s.static_framework = true
  s.requires_arc     = true
  s.vendored_frameworks = 'AnyThinkPangleAdapter-8.4.0.9.2.0/AnyThinkPangleAdapter.xcframework'
  s.pod_target_xcconfig = { 'OTHER_LDFLAGS' => '-ObjC' }
  s.dependency 'TPNiOS', '>= 6.5.60'
  s.dependency 'Ads-Global-M'
end
```

`ios/LocalPodspecs/TPNMediationApplovinAdapter.podspec`：
```ruby
Pod::Spec.new do |s|
  s.name             = 'TPNMediationApplovinAdapter'
  s.version          = '13.6.4.2.1'
  s.summary          = 'TopOn AppLovin adapter (relaxed AppLovinSDK constraint to share 13.6.3 with applovin_max).'
  s.homepage         = 'https://github.com/CocoaPods/Specs/search?o=desc&q=TPNMediationApplovinAdapter&s=indexed'
  s.license          = { :type => 'MIT' }
  s.author           = { 'topon' => 'mctech@toponad.com' }
  s.source           = {
    :http => 'https://topon-sdk-release.oss-accelerate.aliyuncs.com/TPN_Release/iosnetwork_2/AnyThinkApplovinAdapter/13.6.4.2.1/AnyThinkApplovinAdapter-13.6.4.2.1.zip',
    :type => 'zip',
  }
  s.ios.deployment_target = '12.0'
  s.static_framework = true
  s.vendored_frameworks = 'AnyThinkApplovinAdapter-13.6.4.2.1/AnyThinkApplovinAdapter.xcframework'
  s.pod_target_xcconfig = { 'OTHER_LDFLAGS' => '-ObjC' }
  s.dependency 'TPNiOS', '>= 6.5.60'
  s.dependency 'AppLovinSDK', '>= 13.6.0'
end
```

`ios/LocalPodspecs/CloudXPangleAdapter.podspec`：
```ruby
Pod::Spec.new do |s|
  s.name             = 'CloudXPangleAdapter'
  s.version          = '8.3.0.9.0'
  s.summary          = 'CloudX Pangle adapter (reuses Ads-Global-M instead of Ads-Global).'
  s.homepage         = 'https://cloudx.io'
  s.license          = { :type => 'Commercial' }
  s.author           = { 'CloudX' => 'sdk@cloudx.io' }
  s.source           = {
    :git => 'https://github.com/cloudx-io/cloudx-ios.git',
    :tag => 'adapter-pangle/8.3.0.9.0',
  }
  s.ios.deployment_target = '13.0'
  s.swift_versions   = ['5.0', '5.1', '5.2', '5.3', '5.4', '5.5', '5.6', '5.7', '5.8', '5.9', '6.0', '6.1', '6.2']
  s.static_framework = true
  s.vendored_frameworks = 'adapter-pangle/CloudXPangleAdapter.xcframework'
  s.frameworks       = [
    'AVFoundation', 'AdSupport', 'AudioToolbox', 'CFNetwork', 'CoreGraphics',
    'CoreMedia', 'Foundation', 'StoreKit', 'SystemConfiguration', 'UIKit', 'WebKit',
  ]
  s.dependency 'CloudXCore', '>= 3.5.0'
  s.dependency 'Ads-Global-M'
end
```

</details>

#### ④ `ios/Podfile` 全量参考模板（按需保留对应分组与源）

完整可运行模板见 [example/ios/Podfile](example/ios/Podfile)：

```ruby
source 'https://cdn.cocoapods.org/'
platform :ios, '15.0'
ENV['COCOAPODS_DISABLE_STATS'] = 'true'

# ... 保留 Flutter 标准 flutter_root 与 flutter_ios_podfile_setup ...

target 'Runner' do
  use_frameworks!
  flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))

  # 1. AdMob
  pod 'GoogleMobileAdsMediationAppLovin', '13.6.3.0'
  pod 'GoogleMobileAdsMediationFacebook', '6.22.0.0'
  pod 'GoogleMobileAdsMediationPangle', :podspec => 'LocalPodspecs/GoogleMobileAdsMediationPangle.podspec'
  pod 'GoogleMobileAdsMediationVungle', '7.7.8.0'
  pod 'GoogleMobileAdsMediationMintegral', '8.1.6.0'
  pod 'GoogleMobileAdsMediationUnity', '4.20.1.0'
  pod 'GoogleMobileAdsMediationIronSource', '9.6.1.0.0'
  pod 'GoogleMobileAdsMediationInMobi', '11.5.0.0'
  pod 'GoogleMobileAdsMediationFyber', '8.5.1.0'
  pod 'GoogleMobileAdsMediationMoloco', '4.11.1.0'
  pod 'GoogleMobileAdsMediationBidMachine', '3.8.2.0'
  pod 'GoogleMobileAdsMediationBigo', '6.1.0.0'

  # 2. MAX
  pod 'AppLovinMediationGoogleAdapter', '13.11.0.0'
  pod 'AppLovinMediationFacebookAdapter', '6.22.0.4'
  pod 'AppLovinMediationByteDanceAdapter', :podspec => 'LocalPodspecs/AppLovinMediationByteDanceAdapter.podspec'
  pod 'AppLovinMediationVungleAdapter', '7.7.8.0'
  pod 'AppLovinMediationMintegralAdapter', '8.1.6.0.0'
  pod 'AppLovinMediationUnityAdsAdapter', '4.20.1.0'
  pod 'AppLovinMediationIronSourceAdapter', '9.6.1.0.0'
  pod 'AppLovinMediationInMobiAdapter', '11.5.0.0'
  pod 'AppLovinMediationFyberAdapter', '8.5.1.0'
  pod 'AppLovinMediationMolocoAdapter', '4.11.1.1'
  pod 'AppLovinMediationBidMachineAdapter', '3.8.2.0.0'
  pod 'AppLovinMediationBigoAdsAdapter', '6.1.0.1'

  # 3. TopOn
  pod 'TPNMediationAdmobAdapter', '13.11.0.2.0'
  pod 'TPNMediationApplovinAdapter', :podspec => 'LocalPodspecs/TPNMediationApplovinAdapter.podspec'
  pod 'TPNMediationFacebookAdapter', '6.22.0.2.1'
  pod 'TPNMediationPangleAdapter', :podspec => 'LocalPodspecs/TPNMediationPangleAdapter.podspec'
  pod 'TPNMediationVungleAdapter', '7.7.8.2.0'
  pod 'TPNMediationMintegralAdapter', '8.1.6.2.0'
  pod 'TPNMediationUnityAdsAdapter', '4.20.1.2.0'
  pod 'TPNMediationIronSourceAdapter', '9.6.1.0.2.0'
  pod 'TPNMediationInmobiAdapter', '11.5.0.2.0'
  pod 'TPNMediationFyberAdapter', '8.5.1.2.1'
  pod 'TPNMediationMolocoAdapter', '4.11.1.2.0'
  pod 'TPNMediationBidMachineAdapter', '3.8.2.2.1'
  pod 'TPNMediationBigoAdapter', '6.1.0.2.0'

  # 4. Pangle Mediation（AdMob 源走 Runner/Frameworks/PAGMAdmobAdapter.xcframework；Meta 与 BidMachine 官方暂未提供）
  pod 'PAGMAppLovinAdapter', '13.6.3.0'
  pod 'PAGMVungleAdapter', '7.7.8.0'
  pod 'PAGMMintegralAdapter', '8.1.6.0'
  pod 'PAGMUnityAdapter', '4.20.1.0'
  pod 'PAGMIronSourceAdapter', '9.6.1.0'
  pod 'PAGMInMobiAdapter', '11.5.0.0'
  pod 'PAGMDTExchangeAdapter/Custom', '8.5.0.0'
  pod 'PAGMMolocoAdapter/Custom', '4.12.0.0'
  pod 'PAGMBigoAdapter', '6.1.0.0'

  # 5. CloudX（ironSource / LevelPlay iOS Adapter 官方暂未发布）
  pod 'CloudXGoogleWaterfallAdapter', '13.11.0.0'
  pod 'CloudXAppLovinAdapter', '13.6.3.1'
  pod 'CloudXMetaAdapter', '6.22.0.1'
  pod 'CloudXPangleAdapter', :podspec => 'LocalPodspecs/CloudXPangleAdapter.podspec'
  pod 'CloudXVungleAdapter', '7.7.8.0'
  pod 'CloudXMintegralAdapter', '8.1.6.1'
  pod 'CloudXUnityAdsAdapter', '4.20.1.1'
  pod 'CloudXInMobiAdapter', '11.5.0.0'
  pod 'CloudXDigitalTurbineAdapter', '8.5.1.0'
  pod 'CloudXMolocoAdapter', '4.11.1.1'
  pod 'CloudXBidMachineAdapter', '3.8.2.1'
  pod 'CloudXBigoAdapter', '6.1.0.0'
end

post_install do |installer|
  # 接入 flutter_ad_topon 时必填（补齐 secmtp_sdk 缺失的 TPNiOS 依赖和搜索路径）
  require_relative '.symlinks/plugins/flutter_ad_topon/ios/secmtp_sdk_build_support'
  flutter_ad_topon_configure_secmtp_sdk(installer)

  installer.pods_project.targets.each do |target|
    flutter_additional_ios_build_settings(target)
    if target.name == 'BigoADS' || target.name == 'BigoADS-BigoADS'
      target.build_configurations.each do |config|
        config.build_settings.delete_if { |k, _| k.start_with?('EXCLUDED_ARCHS__EFFECTIVE_PLATFORM_SUFFIX_') }
        config.build_settings.delete('EXCLUDED_ARCHS')
      end
    end
  end
end

# 接入 BIGO 源时必填：在 CocoaPods 写盘后移除 BigoADS.*.xcconfig 遗留的 Xcode 12 排除 arm64 配置
post_integrate do |installer|
  Dir.glob(File.join(installer.sandbox.root.to_s, 'Target Support Files', 'BigoADS', 'BigoADS.*.xcconfig')).each do |xcconfig_path|
    content = File.read(xcconfig_path)
    cleaned = content.lines.reject { |line| line.start_with?('EXCLUDED_ARCHS') }.join
    File.write(xcconfig_path, cleaned) if cleaned != content
  end
end
```

---

## 🛡️ Step 3：双端凭据、混淆与 iOS 归因隐私

### 1. Android `AndroidManifest.xml` & `proguard-rules.pro`
- 权限：声明 `android.permission.INTERNET` 与 `com.google.android.gms.permission.AD_ID`。
- 接入 AdMob（或任何平台包含 AdMob 源）时必须在 `<application>` 内声明 `APPLICATION_ID`：
  ```xml
  <meta-data
      android:name="com.google.android.gms.ads.APPLICATION_ID"
      android:value="你的_ADMOB_ANDROID_APP_ID" />
  <!-- 可选：关闭 AdMob 原生布局验证浮窗（关闭前请确认布局符合政策） -->
  <meta-data
      android:name="com.google.android.gms.ads.flag.NATIVE_AD_DEBUGGER_ENABLED"
      android:value="false" />
  ```
- ProGuard 规则（`android/app/proguard-rules.pro`）：
  ```proguard
  -keep class io.flutter.plugins.googlemobileads.** { *; }
  -keep class com.google.ads.mediation.** { *; }
  -keep class com.bytedance.sdk.openadsdk.mediation.adapter.** { *; }
  -dontwarn com.amazon.**
  -dontwarn org.slf4j.impl.**
  ```

### 2. iOS `Info.plist`：AdMob 凭据、ATT 与归因配置

1. **AdMob App ID 与 Native Validator 开关**：
   ```xml
   <key>GADApplicationIdentifier</key>
   <string>你的_ADMOB_IOS_APP_ID</string>
   <key>GADNativeAdValidatorEnabled</key>
   <false/>
   ```
2. **ATT 追踪权限文案**（获取 IDFA 与联调设备测试必备；应用启动首屏就绪后再触发系统弹窗）：
   ```xml
   <key>NSUserTrackingUsageDescription</key>
   <string>我们需要获取您的广告标识符以提供更相关的内容体验并支持广告效果归因。</string>
   ```
3. **AdAttributionKit（iOS 17.4+ / CloudX 归因必备）**：
   ```xml
   <key>AdNetworkIdentifiers</key>
   <array>
     <string>38qq9uy75s.adattributionkit</string>
   </array>
   ```
4. **13 个广告源核心 `SKAdNetworkItems`**（按已接入广告源勾选并去重；CloudX 归因 ID 属于上方的 `AdNetworkIdentifiers`，勿混入 `SKAdNetworkItems`）：

| 广告源 | 核心 `SKAdNetworkIdentifier` |
| --- | --- |
| **AdMob** | `cstr6suwn9.skadnetwork` |
| **AppLovin** | `ludvb6z3bs.skadnetwork` |
| **Meta** | `v9wttpbfk9.skadnetwork`、`n38lu8286q.skadnetwork` |
| **Pangle** | `22mmun2rn5.skadnetwork`、`238da6jt44.skadnetwork` |
| **Liftoff (Vungle)** | `gta9lk7p23.skadnetwork` |
| **Mintegral** | `kbd757ywx3.skadnetwork` |
| **Unity** | `4dzt52r2t5.skadnetwork`、`4pfyvq9l8r.skadnetwork` |
| **ironSource** | `su67r6k2v3.skadnetwork` |
| **InMobi** | `wzmmz9fp6w.skadnetwork` |
| **DT Exchange (Fyber)** | `9g2aggbj52.skadnetwork` |
| **Moloco** | `9t245vhmpl.skadnetwork` |
| **BidMachine** | `wg4vff78zm.skadnetwork` |
| **BIGO Ads** | `feyaarzu9v.skadnetwork`、`m8dbw4sv7c.skadnetwork`、`3sh42y64q3.skadnetwork`、`5l3tpt7t6e.skadnetwork`、`c3frkrj4fj.skadnetwork`、`k674qkevps.skadnetwork`、`2u9pt9hc89.skadnetwork`、`3qy4746246.skadnetwork`、`3rd42ekr43.skadnetwork` |

<details>
<summary>展开复制：完整 24 项 SKAdNetworkItems XML 片段（参考 example/ios/Runner/Info.plist）</summary>

```xml
<key>SKAdNetworkItems</key>
<array>
  <!-- AdMob -->
  <dict><key>SKAdNetworkIdentifier</key><string>cstr6suwn9.skadnetwork</string></dict>
  <!-- AppLovin -->
  <dict><key>SKAdNetworkIdentifier</key><string>ludvb6z3bs.skadnetwork</string></dict>
  <!-- Meta -->
  <dict><key>SKAdNetworkIdentifier</key><string>v9wttpbfk9.skadnetwork</string></dict>
  <dict><key>SKAdNetworkIdentifier</key><string>n38lu8286q.skadnetwork</string></dict>
  <!-- Pangle -->
  <dict><key>SKAdNetworkIdentifier</key><string>22mmun2rn5.skadnetwork</string></dict>
  <dict><key>SKAdNetworkIdentifier</key><string>238da6jt44.skadnetwork</string></dict>
  <!-- Liftoff (Vungle) -->
  <dict><key>SKAdNetworkIdentifier</key><string>gta9lk7p23.skadnetwork</string></dict>
  <!-- Mintegral -->
  <dict><key>SKAdNetworkIdentifier</key><string>kbd757ywx3.skadnetwork</string></dict>
  <!-- Unity -->
  <dict><key>SKAdNetworkIdentifier</key><string>4dzt52r2t5.skadnetwork</string></dict>
  <dict><key>SKAdNetworkIdentifier</key><string>4pfyvq9l8r.skadnetwork</string></dict>
  <!-- ironSource -->
  <dict><key>SKAdNetworkIdentifier</key><string>su67r6k2v3.skadnetwork</string></dict>
  <!-- InMobi -->
  <dict><key>SKAdNetworkIdentifier</key><string>wzmmz9fp6w.skadnetwork</string></dict>
  <!-- DT Exchange (Fyber) -->
  <dict><key>SKAdNetworkIdentifier</key><string>9g2aggbj52.skadnetwork</string></dict>
  <!-- Moloco -->
  <dict><key>SKAdNetworkIdentifier</key><string>9t245vhmpl.skadnetwork</string></dict>
  <!-- BidMachine -->
  <dict><key>SKAdNetworkIdentifier</key><string>wg4vff78zm.skadnetwork</string></dict>
  <!-- BIGO Ads -->
  <dict><key>SKAdNetworkIdentifier</key><string>feyaarzu9v.skadnetwork</string></dict>
  <dict><key>SKAdNetworkIdentifier</key><string>m8dbw4sv7c.skadnetwork</string></dict>
  <dict><key>SKAdNetworkIdentifier</key><string>3sh42y64q3.skadnetwork</string></dict>
  <dict><key>SKAdNetworkIdentifier</key><string>5l3tpt7t6e.skadnetwork</string></dict>
  <dict><key>SKAdNetworkIdentifier</key><string>c3frkrj4fj.skadnetwork</string></dict>
  <dict><key>SKAdNetworkIdentifier</key><string>k674qkevps.skadnetwork</string></dict>
  <dict><key>SKAdNetworkIdentifier</key><string>2u9pt9hc89.skadnetwork</string></dict>
  <dict><key>SKAdNetworkIdentifier</key><string>3qy4746246.skadnetwork</string></dict>
  <dict><key>SKAdNetworkIdentifier</key><string>3rd42ekr43.skadnetwork</string></dict>
</array>
```

</details>

### 3. CMP 与隐私合规透传
- 插件不硬编码任何同意状态；仅接入 MAX / TopOn / Pangle / CloudX 而**未接入 AdMob** 的宿主不会引入 Google UMP SDK。
- **AdMob UMP（仅接入 `flutter_ad_admob` 时可用）**：默认让 `unawaited(admobConsent.gatherConsent())` 与 `AdPlugin.init()` / `preload()` / `show()` **全程并发不阻塞**，无论 UMP 状态如何均正常加载与展示广告；设置页可使用 `ValueListenableBuilder<bool>(valueListenable: admobConsent.privacyOptionsRequired, ...)` 仅在欧盟等受管制地区渲染「查看隐私协议」按钮并调用 `admobConsent.showPrivacyOptionsForm()`（两种表单入口内部互斥）。如需严格欧盟 GDPR 门控，`AdmobConsent` 仍保留 `isShowingForm`、`canRequestAds()` 与 `gatherConsent(onCanRequestAds: ...)` 可选支持。
- **Pangle**：初始化 `PanglePlatform` 时可传 `privacy: PanglePrivacyConfig(childDirected: ..., gdprConsent: ..., doNotSell: ..., paConsent: ...)`。
- **CloudX**：初始化 `CloudXPlatform` 时可传 `privacy: CloudXPrivacyConfig(hasUserConsent: ..., doNotSell: ...)`；同时会自动读取宿主 CMP 写入的 IAB TCF / GPP / US Privacy 字符串。

---

## 💻 Step 4：Flutter 业务初始化与广告调用

### 1. 初始化多平台 `AdPlugin`（与可选 AdMob UMP 并发接入）

> [!IMPORTANT]
> **进程级单实例约束**：`MaxPlatform`、`TopOnPlatform`、`PanglePlatform`、`CloudXPlatform` 底层绑定了进程全局监听通道，同一进程内每个平台只能存在一个存活实例，重复构造会抛出 `StateError`（调用 `dispose()` 后可重建）。

```dart
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_ad_admob/flutter_ad_admob.dart';
import 'package:flutter_ad_max/flutter_ad_max.dart';
import 'package:flutter_ad_topon/flutter_ad_topon.dart';
import 'package:flutter_ad_pangle/flutter_ad_pangle.dart';
import 'package:flutter_ad_cloudx/flutter_ad_cloudx.dart';

late final AdPlugin adPlugin;
final admobConsent = AdmobConsent();

/// UMP 与 SDK 初始化、预加载、展示并发执行（全链路不阻塞）。
Future<void> launchAds(
  BuildContext context,
  Map<String, dynamic> adConfigJson,
) async {
  unawaited(admobConsent.gatherConsent());
  await initializeAds(adConfigJson);
  await adPlugin.preload('open', eventName: 'cold_start');

  if (context.mounted) {
    await adPlugin.show('open', context: context, eventName: 'open_cold');
  }
}

/// 在设置页中：仅欧盟等 UMP 要求展示的地区才渲染“查看隐私协议”按钮。
Widget buildPrivacyButton() {
  return ValueListenableBuilder<bool>(
    valueListenable: admobConsent.privacyOptionsRequired,
    builder: (context, required, _) {
      if (!required) return const SizedBox.shrink();
      return TextButton(
        onPressed: () => admobConsent.showPrivacyOptionsForm(),
        child: const Text('隐私设置'),
      );
    },
  );
}

Future<void> initializeAds(Map<String, dynamic> adConfigJson) async {
  // 按需创建所需平台对象
  final admob = AdmobPlatform(testDeviceIds: const ['GOOGLE_TEST_DEVICE_ID']);
  final max = MaxPlatform(sdkKey: 'YOUR_MAX_SDK_KEY');
  final topon = TopOnPlatform(
    appId: 'YOUR_TOPON_APP_ID',
    appKey: 'YOUR_TOPON_APP_KEY',
    debugKey: 'YOUR_TOPON_DEBUG_KEY', // 打开 TopOn Debugger 必填
    logEnabled: kDebugMode,
  );
  final pangle = PanglePlatform(
    appId: 'YOUR_PANGLE_APP_ID',
    logEnabled: kDebugMode,
  );
  final cloudx = CloudXPlatform(
    appKey: 'YOUR_CLOUDX_APP_KEY',
    logEnabled: kDebugMode,
  );

  adPlugin = AdPlugin(
    config: adConfigJson,
    platforms: [admob, max, topon, pangle, cloudx],
    onEvent: (event) {
      // 可读取当前平台初始化状态并随埋点一并上报
      if (event.eventType == AdEventType.loadSucceeded) {
        final status = adPlugin.initializationStatus(event.source);
        final allStatuses = {
          for (final entry in adPlugin.initializationStatuses.entries)
            entry.key.name: entry.value.toJson(),
        };
        debugPrint('status=$status all=$allStatuses');
      }
      // analytics.report(event.toJson());
    },
    onAdNotReady: (event) {
      // 宿主按自己的 UI 体系提示用户
    },
    verboseLogging: kDebugMode,
  );

  await adPlugin.init();

  // 等待所有指定广告位完成本轮加载（如不希望阻塞启动，可用 unawaited() 后台触发）
  await adPlugin.preloadPlacements(
    const [
      PlacementType('open'),
      PlacementType('behavior'),
      PlacementType('behavior2'),
      PlacementType('home'),
      PlacementType('play_middle'),
      PlacementType('bottom_banner'),
    ],
    eventName: 'cold_start',
  );
}
```

### 2. 平台初始化状态语义
- `initializationStatus(source)` / `initializationStatuses` 返回的状态为 `notStarted`、`initializing`、`succeeded`、`failed`（失败含 `error`）；未注册平台或 `null` 来源返回 `null`。
- `succeeded` 表示平台初始化调用完成并通过可用返回值校验（不保证所有下挂广告源均 ready 或必定有填充）。初始化按顺序执行，任一失败即抛出；再次调用 `init()` 可重试，`dispose()` 后不可再初始化。

### 3. JSON 配置与调用示例

```dart
final adConfigJson = <String, dynamic>{
  'ad_cd': 30,
  'load_timeout': 7,
  'rewarded_load_timeout': 20,
  'common_placements': ['behavior', 'behavior2'],
  'high_value_placement': 'level_h',
  'open': [
    {'source': 'admob', 'weight': 4, 'type': 'native', 'ad_id': admobIds.native},
    {'source': 'admob', 'weight': 3, 'type': 'open', 'ad_id': admobIds.open},
    {'source': 'pangle', 'weight': 2, 'type': 'open', 'ad_id': pangleIds.open},
  ],
  'home': [
    {'source': 'admob', 'weight': 1, 'type': 'native', 'ad_id': admobIds.native},
  ],
  'behavior': [
    {'ad_source': 'max', 'ad_weight': 2, 'ad_type': 'interstitial', 'ad_id': maxIds.interstitial},
    {'ad_source': 'cloudx', 'ad_weight': 1, 'ad_type': 'interstitial', 'ad_id': cloudxIds.interstitial},
  ],
  'behavior2': [
    {'ad_source': 'admob', 'ad_weight': 1, 'ad_type': 'native', 'ad_id': admobIds.native},
  ],
  'level_h': [
    {'ad_source': 'admob', 'ad_weight': 1, 'ad_type': 'rewarded_interstitial', 'ad_id': admobIds.rewardedInterstitial},
  ],
  'play_middle': [
    {'ad_source': 'admob', 'ad_weight': 2, 'ad_type': 'interstitial', 'ad_id': admobIds.interstitial},
    {
      'ad_source': 'admob',
      'ad_weight': 1,
      'ad_type': 'double_native',
      'ad_id': admobIds.native,
      'ad_id2': admobIds.nativeVideo,
    },
  ],
  'bottom_banner': [
    {'ad_source': 'admob', 'ad_weight': 1, 'ad_type': 'banner', 'ad_id': admobIds.banner, 'banner_mode': 'global'},
  ],
};
```

> **TopOn 单元选项说明**：`AdUnitConfig.options` 使用 `sceneID` 传递场景 ID，SDK 额外参数放入 `extraMap`；Banner / Native 尺寸及自适应高度分别通过 `ATCommon.getAdSizeKey()`、`ATBannerManager.createLoadBannerAdSize()` 和 `ATNativeManager.isAdaptiveHeight()` 放入 `extraMap`。

<details>
<summary>展开查看：顶层字段、广告单元字段、全屏展示 / 双轮展示 / Native / Banner / PlacementPolicy 详细说明</summary>

#### 顶层字段与单元字段

| 顶层字段 | 默认值 | 说明 |
| --- | --- | --- |
| `ad_cd` | `30` | 所有全屏广告共享展示冷却（秒） |
| `load_timeout` | `7` | 普通广告单元加载超时（秒） |
| `rewarded_load_timeout` | `load_timeout` | `rewarded` 与 `rewarded_interstitial` 加载超时 |
| `common_placements` | `behavior, behavior2` | 非 `open` 全屏共用库存；前两个用于双轮展示 |
| `high_value_placement` | 存在 `level_h` 时为 `level_h` | 公共高价全屏库存 |

| 单元字段 | 别名 | 说明 |
| --- | --- | --- |
| `source` | `ad_source` | `admob` / `max` / `topon` / `pangle` / `cloudx` |
| `type` | `ad_type` | `open` / `interstitial` / `rewarded` / `rewarded_interstitial` / `native` / `double_native` / `banner` |
| `weight` | `ad_weight` | 权重越大越优先尝试 |
| `id` / `id2` / `id3...` / `ids` | `ad_id` / `ad_id2` | 支持多 ID 展开为多个缓存槽位 |
| `load_timeout` | - | 覆盖当前单元加载超时 |
| `template_type` / `factory_id` / `banner_mode` | - | `factory_id` 覆盖原生注册 ID；`template_type` 与 `banner_mode` 供宿主读取 |

#### 全屏单次展示与双轮展示

```dart
// 单次展示（open 按 high_value_placement -> open 选择；其他按 high_value_placement -> common_placements）
final result = await adPlugin.show(
  const PlacementType('message'),
  context: context,
  eventName: 'message_show',
);

// 双轮展示（共用一次 CD 和互斥检查）
final sequence = await adPlugin.showSequence(
  const PlacementType('behavior'),
  context: context,
  eventName: 'behavior_sequence_show',
);
```

常见 `result.errorReason`：`no_cache`（无缓存且触发补载）、`in_cd`（冷却中）、`unsupported_fullscreen_adapter`、`show_failed`。

#### Native、双 Native 与 Banner（含原生 Factory 注册）

- **默认 Factory ID**：普通 Native 为 `homeListTile`，全屏 Native 为 `fullScreenNative`。参考实现见：
  - [AppDelegate.swift](example/ios/Runner/AppDelegate.swift) / [HomeNativeAdFactory.swift](example/ios/Runner/HomeNativeAdFactory.swift) / [FullScreenNativeAdFactory.swift](example/ios/Runner/FullScreenNativeAdFactory.swift)
  - [MainActivity.kt](example/android/app/src/main/kotlin/com/example/flutter_ad_plugin_example/MainActivity.kt) / `example/android/app/src/main/res/layout/`
- CocoaPods 和 SwiftPM 使用相同的运行时注册方式，Factory 类必须属于宿主 `Runner` target。

```dart
// 普通 Native（不同 cacheId 相互隔离）
await adPlugin.loadNative(const PlacementType('home'), cacheId: 'home_feed', eventName: 'cold_start');
final nativeAd = adPlugin.getNativeAd(const PlacementType('home'), cacheId: 'home_feed', eventName: 'home_feed_show');
if (nativeAd != null) {
  final widget = adPlugin.nativeWidget(nativeAd, height: 280);
}
adPlugin.disposeNativeAd(const PlacementType('home'), cacheId: 'home_feed');

// 双 Native（两个 ID 必须全部成功）
await adPlugin.loadNative(const PlacementType('play_middle'), cacheId: 'article_1', eventName: 'play_middle_load');
final ads = adPlugin.getNativeAds(const PlacementType('play_middle'), cacheId: 'article_1', count: 2, eventName: 'play_middle_show');

// Banner（插件不创建刷新定时器，刷新策略由后台或宿主控制）
await adPlugin.loadBanner(const PlacementType('bottom_banner'), eventName: 'home_load');
final banner = adPlugin.getBannerAd(const PlacementType('bottom_banner'), eventName: 'home_bottom_show');
if (banner != null) {
  final widget = adPlugin.bannerWidget(banner);
}
adPlugin.disposeBannerAd(const PlacementType('bottom_banner'));
```

#### PlacementPolicy

```dart
final policies = {
  const PlacementType('custom_fullscreen_native'): const PlacementPolicy(
    isFullscreen: true,
    showNotReadyToast: true,
    notReadyMsg: 'Ad is still loading.',
    allowedTypes: {AdType.native},
  ),
};
```

</details>

---

## 🧪 Step 5：Debug UI 联调、验证与排错速查

### 1. 五平台原生调试工具开启方式

| 平台 | 调用代码 | 前置条件 / 预期说明 |
| --- | --- | --- |
| **AdMob** | `admob.openAdInspector(onError: ...)` | 使用真实 AdMob App ID 并在后台配置聚合组后，全部已集成 Adapter 会显示 `Ready`（使用 Google 公共测试 ID 时部分示例项显示 `Failure` 属正常） |
| **AppLovin MAX** | `await max.showMediationDebugger()` | 需传入有效的 `sdkKey` |
| **TopOn** | `await topon.showDebugger()` | 需传入 `debugKey`；Android Debug 自动接入；iOS 需用 `ENABLE_TOPON_DEBUG_UI=1` 安装并运行 |
| **Pangle Mediation** | `await pangle.showDebugger()` | Android Debug 自动接入；iOS 需用 `ENABLE_PANGLE_TEST_SUITE=1` 安装并运行 |
| **CloudX** | `await cloudx.showDebugger()` | 初始化后可打开；`Configured: false` 表示本地 Adapter 已装入但后台尚未下发该源配置 |

> [!WARNING]
> **iOS 联调命令与发版清理**：
> ```sh
> (cd example/ios && ENABLE_TOPON_DEBUG_UI=1 ENABLE_PANGLE_TEST_SUITE=1 pod install)
> ENABLE_TOPON_DEBUG_UI=1 ENABLE_PANGLE_TEST_SUITE=1 flutter run --debug --dart-define=MAX_SDK_KEY=你的KEY
> ```
> **发版前**请在不带上述环境变量的情况下重新运行 `pod install`，将调试套件从工程中彻底移除。

#### 五大平台 Debug UI 检测机制与公开测试 ID 预期对照表

| 聚合平台 | 检测原理 | 使用公开测试 ID 时的正常表现 |
| --- | --- | --- |
| **CloudX** | 本地扫描已装 Adapter + 服务端下发状态 | 双端 12 源（Android 含 LevelPlay Mediator）全部识别；后台未配置时标 `Non-Configured` |
| **AppLovin MAX** | 本地扫描已装 Adapter | 传入有效 `MAX_SDK_KEY` 后 12/12 全部识别 |
| **TopOn** | 本地按内置静态白名单扫描 | 接入 `adapter-tpn-sdm` + `smartdigimkttech-sdk` 后白名单 **12/12 全绿**（`Moloco`、`BidMachine` 虽已入包但不在官方 UI 白名单） |
| **AdMob** | 纯服务端驱动（按后台聚合组展示） | 公开测试 App ID 仅返回少量示例项且因占位 Key 标 `Failure`；换真实 App ID 配聚合组后显示 `Ready` |
| **Pangle Mediation** | 纯服务端驱动（读下发的 `adn_init_conf`） | 公开测试 ID `8025677` 未开聚合模式返回 `40004` 显示 `0 Ad Networks`；换真实聚合 App ID 后恢复 |

### 2. 全双端构建与符号验证命令

```bash
# 1. 各子包测试
for package in flutter_ad_core flutter_ad_admob flutter_ad_max flutter_ad_topon flutter_ad_pangle flutter_ad_cloudx; do
  (cd "packages/$package" && flutter pub get && flutter analyze lib test && flutter test) || exit 1
done

# 2. 宿主 / Example 双端验证
cd example
flutter pub get
flutter analyze
flutter test

# Android：校验无 FAILED / 无 pag-sdk，并验证 Debug + Release (R8) 构建
(cd android && ./gradlew :app:dependencies --configuration releaseRuntimeClasspath)
flutter build apk --debug
flutter build apk --release

# iOS：校验 Info.plist、确认 Podfile.lock 不含 Ads-Global，并验证真机 + 模拟器构建
plutil -lint ios/Runner/Info.plist
(cd ios && pod install)
flutter build ios --no-codesign
flutter build ios --simulator --debug
```

### 3. 常见报错速查表

| 报错现象 | 原因 | 解决方法 |
| --- | --- | --- |
| Android `Duplicate class com.bytedance.sdk.openadsdk.*` | `pag-sdk` 与 `pag-sdk-m` 共存 | 在 `app/build.gradle.kts` 加入 `exclude(group = "com.pangle.global", module = "pag-sdk")` |
| Android 找不到 `com.explorestack:protobuf-java` | BidMachine 仓库未放行 `com.explorestack` | 在 BidMachine Maven `content` 中同时加上 `includeGroup("com.explorestack")` |
| iOS 提示 `AppLovinSDK = 13.6.3` 与 `13.6.4` 冲突 | `applovin_max` 与 TopOn AppLovin Adapter 冲突 | 使用 `LocalPodspecs/TPNMediationApplovinAdapter.podspec` |
| iOS 提示 `Ads-Global` 与 `Ads-Global-M` 冲突 | 引入了官方 Pangle Adapter Pod | 改用 `LocalPodspecs/` 下替换依赖为 `Ads-Global-M` 的本地 Podspec（仅 `PAGMAdmobAdapter.xcframework` 手动导入） |
| iOS 模拟器（iPhone 17 Pro / iOS 26+）报 `No Xcode build settings have been found` | `BigoADS` xcconfig 残留 Xcode 12 排除 `arm64` 设置 | 在 `Podfile` 的 `post_install` 与 `post_integrate` 中清理 `BigoADS.*.xcconfig` 的 `EXCLUDED_ARCHS` |
| iOS 报 `'FlutterAdTopOnPlugin' has different definitions in different modules` | 升级 `flutter_ad_topon` 至 Swift 后，增量 `build/ios` 目录残留旧 ObjC `FlutterAdTopOnPlugin.h` | 清理 `build/ios/*/flutter_ad_topon`（或执行 `flutter clean`）后重跑 `pod install` |
| iOS 打开 Pangle 测试套件 / TopOn Debug UI 提示缺少调试套件（`DEBUGGER_UNAVAILABLE`） | 安装或运行 iOS 时未开启对应环境变量 | 执行 `(cd example/ios && ENABLE_PANGLE_TEST_SUITE=1 ENABLE_TOPON_DEBUG_UI=1 pod install)` 并带同一环境变量运行 `flutter run --debug`（发版前不带变量重跑 `pod install`） |
| 子包 `flutter analyze` 报大量 `google_mobile_ads` / `mockito` 错误 | 子包 `build/ios/SourcePackages` 缓存被扫描 | 删除 `packages/*/build/ios`，并在根 `analysis_options.yaml` 的 `exclude` 加入 `"**/build/**"` |

---

## 🏗️ 附录：架构设计、API 契约与测试 ID

### 整体架构与宿主边界

```mermaid
flowchart LR
  subgraph Host[宿主应用]
    App[业务页面与生命周期]
    Repo[AdConfigRepository]
    Reporter[AdEventReporter<br/>非 EventBus]
    BusinessBus[业务 EventBus<br/>可选]
    Policy[PlacementPolicy]
  end

  subgraph Plugin[flutter_ad_core]
    API[AdPlugin]
    Loader[AdLoaderService]
    Presenter[AdPresenter]
    Guard[AdDisplayGuard]
    Cache[AdCacheService]
    Registry[AdAdapterRegistry]
    Mapper[AdEventMapper]
    Widgets[AdPlugin.nativeWidget / bannerWidget]
  end

  subgraph Platform[广告平台层]
    Adapters[Platform Adapters]
    SDK[Native Ad SDKs]
  end

  App -->|同步方法调用 + Future 返回| API
  Repo -->|Future getConfig 拉取| API
  Policy -->|构造参数注入| API
  API -->|直接方法调用| Loader
  API -->|直接方法调用| Presenter
  API -->|同步 Widget 工厂| Widgets
  Loader -->|直接读写内存| Cache
  Loader -->|source + type 查询| Registry
  Presenter -->|Future canShow| Guard
  Presenter -->|直接读写内存| Cache
  Presenter -->|异步补载调用| Loader
  Presenter -->|source + type 查询| Registry
  Registry -->|持有实例引用| Adapters
  Adapters -->|原生 SDK API| SDK
  Adapters -->|onCallback 函数回调| Mapper
  Mapper -->|Future report 直接调用| Reporter
  Reporter -.->|宿主内部 publish| BusinessBus
```

<details>
<summary>展开查看：组件职责、层间通信、加载展示时序图、Core API、AdEvent 字段与 AdMob 测试 ID</summary>

#### 组件职责与层间通信

| 组件 | 职责 |
| --- | --- |
| `AdPlugin`（`lib/src/ad_plugin.dart`） | 对外唯一核心门面、依赖装配与实例生命周期 |
| `AdLoaderService`（`lib/src/engine/`，内部私有） | 广告位解析、瀑布流、加载去重、超时和补载 |
| `AdPresenter`（`lib/src/engine/`，内部私有） | 库存选择、高价替换、单次/双轮展示和结果组装 |
| `AdDisplayGuard`（`lib/src/engine/`，内部私有） | 全屏互斥和 `ad_cd` 冷却 |
| `AdCacheService`（`lib/src/engine/`，内部私有） | 按 `(placement, cacheId)` 分离存储可用槽位与最近失败原因及归因上下文 |
| `AdAdapterRegistry` / `FullscreenShowSession`（`lib/src/platform/`） | 适配器查找，以及统一全屏展示超时看门狗、恢复解锁与原生终止排空保护（MAX / TopOn 共享） |
| `AdEventMapper`（`lib/src/engine/`，内部私有） | 将 SDK 原始回调转换为统一 `AdEvent` |
| `AdPlugin.nativeWidget()` / `bannerWidget()` | 由对应平台适配器构建内嵌广告 Widget |

> **工程布局与原生统一说明**：
> - 当前架构刻意不使用全局 EventBus，由当前 `AdPlugin` 实例沿显式回调上报 `AdEvent`；如需对接宿主业务 EventBus，可在自己的 `AdEventReporter.report()` 中转发。
> - 6 个子包均严格采用 `lib/` 唯一 barrel 导出 + `lib/src/` 标准模块 `import`（已移除 `part / part of`、旧顶层兼容入口及内部引擎/适配器多余导出，详细对照见 [MIGRATION.md](MIGRATION.md)）。
> - `flutter_ad_pangle` 与 `flutter_ad_topon` 均已统一使用 **Android Kotlin + iOS Swift** 原生桥接，Android 包名为 `io.github.yanmingliu.flutter_ad_pangle` 与 `io.github.yanmingliu.flutter_ad_topon`。

#### 加载和展示主路径

```mermaid
sequenceDiagram
  participant App as 宿主
  participant API as AdPlugin
  participant Loader as AdLoaderService
  participant Cache as AdCacheService
  participant Adapter as Platform Adapter
  participant Presenter as AdPresenter
  participant Guard as AdDisplayGuard
  participant Mapper as AdEventMapper
  participant Reporter as AdEventReporter

  App->>API: preload(placement, eventName)
  API->>Loader: preload
  Loader->>Adapter: load(unit, timeout)
  Adapter-->>Loader: onCallback(AdRawCallback)
  Loader->>Mapper: map(rawCallback, attribution)
  Mapper-->>Loader: AdEvent
  Loader->>Reporter: report(AdEvent)
  Adapter-->>Loader: AdLoadResult
  Loader->>Cache: commitSlots
  Loader-->>API: bool
  API-->>App: 加载结果

  App->>API: show(placement, eventName)
  API->>Presenter: show
  Presenter->>Guard: canShow
  Guard-->>Presenter: allowed / errorReason
  Presenter->>Cache: level_h / 业务库存
  Presenter->>Adapter: show(cached ad)
  Adapter-->>Presenter: onCallback(AdRawCallback)
  Presenter->>Mapper: map(rawCallback, attribution)
  Mapper-->>Presenter: AdEvent
  Presenter->>Reporter: report(AdEvent)
  Adapter-->>Presenter: AdShowResult（关闭或失败）
  Presenter->>Loader: 异步补载已消费库存
  Presenter-->>API: AdShowResult
  API-->>App: AdShowResult
```

#### Core API 列表（除 `init()` 外均要求已初始化）

| API | 返回值 | 语义 |
| --- | --- | --- |
| `init()` | `Future<void>` | 等待 SDK 和配置初始化 |
| `updateConfig()` | `Future<void>` | 更新配置并释放既有缓存广告 |
| `preload()` | `Future<bool>` | 等待单个全屏加载链路结束 |
| `preloadPlacements()` | `Future<void>` | 等待所有指定广告位加载结束 |
| `show()` | `Future<AdShowResult>` | 等待广告关闭或展示失败 |
| `showSequence()` | `Future<AdSequenceShowResult>` | 等待双轮展示结束并返回每轮结果 |
| `loadNative()` / `getNativeAd()` / `getNativeAds()` / `disposeNativeAd()` | `Future<bool>` / `Object?` / `List<Object>` / `void` | Native 加载、取缓存与释放 |
| `loadBanner()` / `getBannerAd()` / `getBannerAds()` / `disposeBannerAd()` | `Future<bool>` / `Object?` / `List<Object>` / `void` | Banner 加载、取缓存与释放 |
| `initializationStatus()` / `initializationStatuses` | `AdInitializationStatus?` / `Map` | 查询初始化状态快照 |
| `dispose()` | `Future<void>` | 取消加载、释放全部缓存并禁用实例 |

#### `AdEvent` 事件字段与日志行为

`eventType` 包括 `loadRequested`、`loadSucceeded`、`loadFailed`、`show`、`showSuccess`、`showFail`、`clicked`、`income`、`close` 与 `reward`，主要字段：
`eventType`、`requestedPlacement`、`placement`、`eventName`、`adType`、`source`、`adUnitId`、`errorCode`、`errorReason`、`revenue`、`estimatedRevenue`、`currency`、`rewardAmount`、`rewardLabel`、`network`、`extras`。默认日志仅输出失败事件，设置 `verboseLogging: true` 可输出完整生命周期诊断；[AppLogger](packages/flutter_ad_core/lib/src/platform/app_logger.dart) 默认输出带 ANSI 颜色的终端日志，如需纯文本可显式构造 `AppLogger(colorEnabled: false)`。

#### AdMob 公开测试 ID

| 类型 | Android | iOS |
| --- | --- | --- |
| App Open | `ca-app-pub-3940256099942544/9257395921` | `ca-app-pub-3940256099942544/5575463023` |
| Banner | `ca-app-pub-3940256099942544/6300978111` | `ca-app-pub-3940256099942544/2934735716` |
| Interstitial | `ca-app-pub-3940256099942544/1033173712` | `ca-app-pub-3940256099942544/4411468910` |
| Rewarded | `ca-app-pub-3940256099942544/5224354917` | `ca-app-pub-3940256099942544/1712485313` |
| Rewarded Interstitial | `ca-app-pub-3940256099942544/5354046379` | `ca-app-pub-3940256099942544/6978759866` |
| Native | `ca-app-pub-3940256099942544/2247696110` | `ca-app-pub-3940256099942544/3986624511` |
| Native Video | `ca-app-pub-3940256099942544/1044960115` | `ca-app-pub-3940256099942544/2521693316` |

</details>

# 🤖 AI 辅助全流程集成指南（flutter_ad_plugin）

![Version](https://img.shields.io/badge/version-0.4.1-blue.svg)
![Platforms](https://img.shields.io/badge/Platforms-Android%20%7C%20iOS-success.svg)
![Mode](https://img.shields.io/badge/Mode-Full%20%7C%20Partial%20On--Demand-orange.svg)

> [!TIP]
> **用途**：本文档专为 **AI Coding Agent**（Cursor / Antigravity / Claude Code / Codex 等）及 Flutter 开发者设计。开发者只需将本文档链接或内容与**一句需求**发给 AI，AI 即可严格按照以下规则，完成从 **Flutter 分包选型 → Android Gradle/Manifest/混淆 → iOS Podfile/本地冲突消解 → iOS 归因与隐私合规（ATT / SKAdNetwork / AdAttributionKit）→ Dart 初始化与调试入口 → 全双端自动化构建验证** 的完整集成。

---

## 💬 一、「一句话集成」Prompt 模板（直接复制给 AI）

### 模板 1：全量集成（5 大聚合平台 + 13 个广告源）
```text
请严格按照 `AI_INTEGRATION_GUIDE.md` 为当前 Flutter 工程集成 `flutter_ad_plugin`（v0.4.3）：
- 聚合平台：AdMob、AppLovin MAX、TopOn、Pangle Mediation、CloudX 全量集成
- 广告源：admob、applovin、meta、pangle、liftoff、mintegral、unity、ironSource、inmobi、dt exchange、moloco、bid machine、bigo
- iOS 同步配置 ATT 与对应 SKAdNetworkItems / AdAttributionKit 归因
请先向我确认缺失的应用凭据（App ID / SDK Key / 广告位 ID），不要虚构生产 ID，完成后跑通 Android Debug/Release 与 iOS 真机/模拟器构建验证。
```

### 模板 2：按需集成（部分聚合平台 + 指定广告源）
```text
请严格按照 `AI_INTEGRATION_GUIDE.md` 为当前 Flutter 工程按需集成 `flutter_ad_plugin`（v0.4.3）：
- 聚合平台：只集成【AdMob + AppLovin MAX】（按实际需要替换）
- 广告源：只集成【admob、applovin、meta、pangle、mintegral、liftoff】（按实际需要替换）
- iOS 同步配置 ATT 与已选广告源对应的 SKAdNetworkItems
请先确认我方凭据与包名是否变更，再执行配置与双端构建验证。
```

### 模板 3：已有工程增量追加新平台或广告源
```text
当前工程已集成 `flutter_ad_plugin`，请按 `AI_INTEGRATION_GUIDE.md` 新增聚合平台【TopOn / CloudX】并补齐广告源【bid machine、bigo、moloco】，重点处理与已有 SDK（如 Ads-Global-M、AppLovinSDK、BidMachine）的冲突、iOS SKAdNetworkItems 增量去重以及 BigoADS 模拟器架构问题，完成后验证双端编译通过。
```

### 模板 4：旧版本宿主工程一键升级至 v0.4.3
```text
当前宿主工程已接入旧版 `flutter_ad_plugin`（0.1.x–0.3.x），请严格参照仓库中的 `MIGRATION.md` 和 `AI_INTEGRATION_GUIDE.md` 将宿主升级到 v0.4.3：
- 平台分包统一用 `ref: v0.4.3`（移除旧根包或已失效的旧导入路径）；默认省略 `flutter_ad_core` 改从平台包导入，若必须显式声明 `flutter_ad_core` 则通过 `git ls-remote --tags` 获取 `v0.4.3` 的完整 40 位 commit SHA 填入其 `git.ref`（不可填 tag 名）
- 将 `flutter_ad_core/{ad_plugin,engine,models,platform}.dart` 及内部引擎/适配器调用迁移为平台包主入口与 `AdPlugin` / `*Platform`
- 如已接入 AdMob 且面向欧盟分发，使用新版 `AdmobConsent` 补齐并发 UMP 流程，并在设置页按 `privacyOptionsRequired` 动态渲染隐私设置按钮
- 检查 Android ProGuard / 配置中 `com.example.flutter_ad_{pangle,topon}` 是否已改为 `io.github.yanmingliu.*`
完成后运行 `flutter pub get` 与 `flutter analyze` 验证零告警通过。
```

---

## 🚦 二、AI 执行前置协议（硬性规则）

> [!IMPORTANT]
> 在修改任何代码前，AI **必须**先向宿主确认缺失的应用凭据，严禁编造生产 App ID / Ad Unit ID，严禁修改 `packages/*` 核心插件源码。

### 1. 参数采集清单（缺失时必须先向用户询问，严禁编造生产凭据）

| 平台 | 必须向宿主采集的参数 | 备注 / 调试可用测试默认值 |
| --- | --- | --- |
| **全局** | 是否需要接入 AdMob 原生广告（Native Factory）、埋点回调（`onEvent`）、测试模式 | Native 需注册 `homeListTile` / `fullScreenNative` |
| **AdMob** | Android `APPLICATION_ID`、iOS `GADApplicationIdentifier`、各广告位 ID、可选 `testDeviceIds` | Google 公开测试 App ID：Android `ca-app-pub-3940256099942544~3347511713` / iOS `ca-app-pub-3940256099942544~1458002511` |
| **AppLovin MAX** | `sdkKey`、各广告位 ID、可选 `testDeviceAdvertisingIds` | 无公共默认值，必须由用户提供或走 `--dart-define=MAX_SDK_KEY=...` |
| **TopOn** | `appId`、`appKey`、可选 `debugKey`（打开 Debugger UI 必填）、广告位 ID | 仅 Demo 可参考 `example/lib/platform_test_config.dart` 官方示例凭据 |
| **Pangle Mediation** | `appId`、广告位 ID、可选 `PanglePrivacyConfig` | 公开测试 App ID `8025677`（需配对应测试 slot） |
| **CloudX** | `appKey`、广告位 ID、可选 `CloudXPrivacyConfig` | 官方示例 `io.cloudx.sample` 专用 Key 见 `example/lib/platform_test_config.dart` |

### 2. 安全与架构红线
- **严禁修改 `packages/*` 源码**：所有第三方聚合广告源依赖、冲突排除、SKAdNetwork 归因与 Native Factory 均在**宿主工程**完成，禁止向核心插件包硬编码第三方广告源 SDK。
- **严格遵守公开入口导入规范**：全仓遵循 Flutter `lib/src/` 隐藏内部实现约定，且 `0.4.0` 已移除旧顶层兼容文件与多余内部导出（旧工程升级见 [MIGRATION.md](MIGRATION.md)）。宿主业务代码一律只导入平台包主入口（如 `package:flutter_ad_admob/flutter_ad_admob.dart`）或 `package:flutter_ad_core/flutter_ad_core.dart`，禁止导入任何 `lib/src/` 内部实现。
- **原生插件底座约定**：`flutter_ad_pangle`（`io.github.yanmingliu.flutter_ad_pangle`）与 `flutter_ad_topon`（`io.github.yanmingliu.flutter_ad_topon`）均已统一为 Android Kotlin + iOS Swift 实现，混淆规则或原生引用不得再使用旧的 `com.example.flutter_ad_*` 命名空间。
- **严禁保留未选平台的残留依赖**：按需集成时，`pubspec.yaml`、Android `build.gradle.kts`、iOS `Podfile` 与 `SKAdNetworkItems` 必须严格同步裁剪。
- **iOS 只要使用 CocoaPods 管理任何广告源，必须禁用 SwiftPM**：宿主工程 `pubspec.yaml` 中声明 `enable-swift-package-manager: false`。

---

## 📦 三、步骤一：Flutter 依赖配置（`pubspec.yaml`）

### 1. 分包与原生底座对照表

| 分包 | 路径 | 绑定的原生核心 SDK（v0.4.3） | 支持的广告格式 |
| --- | --- | --- | --- |
| `flutter_ad_core` | `packages/flutter_ad_core` | 无（纯 Dart 编排引擎） | 编排抽象层 |
| `flutter_ad_admob` | `packages/flutter_ad_admob` | `google_mobile_ads ^9.2.0`（Android `play-services-ads:25.5.0` / iOS `13.11.0`） | `open`、`interstitial`、`rewarded`、`rewarded_interstitial`、`native`、`double_native`、`banner` |
| `flutter_ad_max` | `packages/flutter_ad_max` | `applovin_max ^4.6.4`（双端 `13.6.3`） | `open`、`interstitial`、`rewarded`、`native`、`banner` |
| `flutter_ad_topon` | `packages/flutter_ad_topon` | `secmtp_sdk 1.0.18`（Android `core-tpn:6.6.41` / iOS `TPNiOS 6.5.82`） | `open`、`interstitial`、`rewarded`、`native`、`banner` |
| `flutter_ad_pangle` | `packages/flutter_ad_pangle` | Android `pag-sdk-m:8.4.6.6`（内置 `PAGSdk 8.4.0.5`） / iOS `Ads-Global-M 8.4.7.0`（内置 `PAGAdSDK 8.4.0.9`） | `open`、`interstitial`、`rewarded` |
| `flutter_ad_cloudx` | `packages/flutter_ad_cloudx` | `cloudx_flutter ^3.13.0`（Android `io.cloudx:sdk:4.13.0` / iOS `CloudXCore 3.13.0`） | `interstitial`、`rewarded` |

### 2. 按需 / 全量声明模板

> 平台分包已自动间接依赖并导出 `flutter_ad_core`（统一遵循 `lib/src/` 规范与 `flutter_lints ^6.0.0`），默认无需再显式声明 `flutter_ad_core`。若确实需要与平台分包同时显式声明 `flutter_ad_core`，其 `git.ref` **必须填 `v0.4.3` 对应的完整 40 位 commit SHA**（不可填 `ref: v0.4.3`，避免与平台包相对路径依赖解析出的 SHA 冲突；可用 `git ls-remote --tags https://github.com/yanmingLiu/flutter_ad_plugin.git refs/tags/v0.4.3 'refs/tags/v0.4.3^{}' | tail -n 1 | awk '{print $1}'` 查询）。另外，本仓库源码态本身采用 **Dart Pub Workspace**（根目录 `pubspec.yaml` + `resolution: workspace`），若在本地修改本仓库可直接于根目录执行 `flutter pub get` 与 `dart analyze packages example`。

```yaml
dependencies:
  flutter:
    sdk: flutter

  # 按宿主实际需要保留以下平台包（全量则全部保留，部分接入则删除不需要的行）：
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
  flutter_ad_topon:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_topon
      ref: v0.4.3
  flutter_ad_pangle:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_pangle
      ref: v0.4.3
  flutter_ad_cloudx:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_cloudx
      ref: v0.4.3

flutter:
  config:
    # 只要 iOS 端使用 CocoaPods 接入第三方广告源（含 AdMob Adapter），必须关闭 SwiftPM，
    # 否则 google_mobile_ads 会通过 SwiftPM 再引入一份 Google-Mobile-Ads-SDK 导致重复冲突。
    enable-swift-package-manager: false
  uses-material-design: true
```

---

## 🤖 四、步骤二：Android 原生全流程配置

### 1. 基础环境要求（`android/app/build.gradle.kts`）
- `compileSdk = 36`
- `minSdk = maxOf(flutter.minSdkVersion, 24)`（CloudX / BidMachine / 多数最新 Adapter 要求 API 24+）
- `JavaVersion.VERSION_17`、`multiDexEnabled = true`
- **Lifecycle 约束**（若依赖树拉起 `2.11+` 会要求 AGP 9.1 / compileSdk 37，需强制锁死在 `2.10.0`）：
  ```kotlin
  dependencies {
      constraints {
          implementation("androidx.lifecycle:lifecycle-runtime-compose:2.10.0") {
              version { strictly("2.10.0") }
              because("Lifecycle 2.11 requires compileSdk 37 and AGP 9.1")
          }
      }
  }
  ```

### 2. Maven 仓库配置（按所选平台/广告源按需加入 `app/build.gradle.kts` 或顶层 `repositories`）

| 需要的条件 | Maven 仓库与精准 `content` 过滤 |
| --- | --- |
| 接入 **TopOn** 广告源 | `maven("https://jfrog.anythinktech.com/artifactory/overseas_sdk") { content { includeModuleByRegex("com\\.anythink\\.sdk", "adapter-tpn-.*") } }` |
| 接入 **Mintegral** 广告源 | `maven("https://dl-maven-android.mintegral.com/repository/mbridge_android_sdk_oversea") { content { includeGroup("com.mbridge.msdk.oversea") } }` |
| 接入 **DT Exchange (Fyber)** 广告源 | `maven("https://repo.fyber.com/marketplace") { content { includeGroupByRegex("com\\.fyber(\\..*)?") } }` |
| 接入 **ironSource (LevelPlay)** 广告源 | `maven("https://android-sdk.is.com/") { content { includeGroup("com.ironsource.sdk") } }` |
| 接入 **BidMachine** 广告源 | `maven("https://artifactory.bidmachine.io/bidmachine") { content { includeGroupByRegex("io\\.bidmachine(\\..*)?"); includeGroup("com.explorestack") } }` |
| 接入 **Pangle**（插件已自动注册，若需显式声明） | `maven("https://artifact.bytedance.com/repository/pangle/")` |

> **关键细节**：`io.bidmachine:ads:3.8.0` 依赖的 `com.explorestack:protobuf-java` 与 `com.explorestack:protobuf-models` 同样托管在 `https://artifactory.bidmachine.io/bidmachine`，**务必同时包含 `includeGroup("com.explorestack")`**，否则 `:app:checkDebugAarMetadata` 会解析失败。

### 3. Android 5 平台 × 13 广告源精确依赖表

AI 根据用户选定的【平台】和【广告源】取交集写入 `android/app/build.gradle.kts` 的 `dependencies {}`（实测全部版本无冲突通过 R8 Release 构建）：

```kotlin
dependencies {
    // 1. AdMob（自带 AdMob 源）
    implementation("com.google.ads.mediation:applovin:13.6.3.0")
    implementation("com.google.ads.mediation:facebook:6.22.0.1")       // Meta
    implementation("com.google.ads.mediation:pangle:8.4.0.5.0")        // Pangle
    implementation("com.google.ads.mediation:vungle:7.8.0.0")          // Liftoff
    implementation("com.google.ads.mediation:mintegral:17.2.21.0")
    implementation("com.google.ads.mediation:unity:4.21.0.0")
    implementation("com.google.ads.mediation:ironsource:9.7.0.0")
    implementation("com.google.ads.mediation:inmobi:11.5.1.0")
    implementation("com.google.ads.mediation:fyber:8.5.1.0")           // DT Exchange
    implementation("com.google.ads.mediation:moloco:4.14.0.0")
    implementation("com.google.ads.mediation:bidmachine:3.8.0.1")
    implementation("com.google.ads.mediation:bigo:6.1.0.0")

    // 2. AppLovin MAX（自带 AppLovin 源）
    implementation("com.applovin.mediation:google-adapter:25.5.0.0")   // AdMob
    implementation("com.applovin.mediation:facebook-adapter:6.22.0.1") // Meta
    implementation("com.applovin.mediation:bytedance-adapter:8.4.0.5.0") // Pangle
    implementation("com.applovin.mediation:vungle-adapter:7.8.0.0")    // Liftoff
    implementation("com.applovin.mediation:mintegral-adapter:17.2.21.0")
    implementation("com.applovin.mediation:unityads-adapter:4.21.0.1")
    implementation("com.applovin.mediation:ironsource-adapter:9.7.0.0.0")
    implementation("com.applovin.mediation:inmobi-adapter:11.5.1.0")
    implementation("com.applovin.mediation:fyber-adapter:8.5.1.0")     // DT Exchange
    implementation("com.applovin.mediation:moloco-adapter:4.14.0.0")
    implementation("com.applovin.mediation:bidmachine-adapter:3.8.0.1")
    implementation("com.applovin.mediation:bigoads-adapter:6.1.0.0")

    // 3. TopOn（含 Android 自家 ADX 必选模块；iOS 端 TPNiOS 已内置）
    implementation("com.anythink.sdk:adapter-tpn-sdm:6.5.80.1.0")
    implementation("com.smartdigimkttech.sdk:smartdigimkttech-sdk:6.5.80")
    implementation("com.anythink.sdk:adapter-tpn-admob:25.5.0.1.2")
    implementation("com.anythink.sdk:adapter-tpn-applovin:13.6.3.1.0")
    implementation("com.anythink.sdk:adapter-tpn-facebook:6.22.0.1.1") // Meta
    implementation("com.anythink.sdk:adapter-tpn-pangle:8.3.0.4.1.1")
    implementation("com.anythink.sdk:adapter-tpn-vungle:7.8.0.1.0")    // Liftoff
    implementation("com.anythink.sdk:adapter-tpn-mintegral:17.2.21.1.2")
    implementation("com.anythink.sdk:adapter-tpn-unityads:4.21.0.1.1")
    implementation("com.anythink.sdk:adapter-tpn-ironsource:9.6.0.1.1")
    implementation("com.anythink.sdk:adapter-tpn-inmobi:11.5.1.1.1")
    implementation("com.anythink.sdk:adapter-tpn-fyber:8.5.0.1.1")     // DT Exchange
    implementation("com.anythink.sdk:adapter-tpn-moloco:4.13.0.1.1")
    implementation("com.anythink.sdk:adapter-tpn-bidmachine:3.8.0.1.2")
    implementation("com.anythink.sdk:adapter-tpn-bigo:6.1.0.1.1")

    // 4. Pangle Mediation（自带 Pangle 源；Meta 与 BidMachine 官方暂未提供）
    implementation("com.pangle.global:admob-adapter:25.5.0.0")
    implementation("com.pangle.global:applovin-adapter:13.6.3.0")
    implementation("com.pangle.global:vungle-adapter:7.8.0.0")         // Liftoff
    implementation("com.pangle.global:mintegral-adapter:17.2.21.0")
    implementation("com.pangle.global:unity-adapter:4.21.0.0")
    implementation("com.pangle.global:ironsource-adapter:9.6.0.0")
    implementation("com.pangle.global:inmobi-adapter:11.5.1.0")
    implementation("com.pangle.global:dtexchange-adapter:8.5.1.0")     // DT Exchange
    implementation("com.pangle.global:moloco-adapter:4.14.0.0")
    implementation("com.pangle.global:bigo-adapter:6.1.0.0")

    // 5. CloudX（4.13.0，满足 >= 4.11 要求）
    implementation("io.cloudx:adapter-googlewaterfall:25.5.0.0")       // AdMob
    implementation("io.cloudx:adapter-applovin:13.6.3.2")
    implementation("io.cloudx:adapter-meta:6.22.0.2")
    implementation("io.cloudx:adapter-pangle:8.4.0.5.0")
    implementation("io.cloudx:adapter-vungle:7.7.9.1")                 // Liftoff
    implementation("io.cloudx:adapter-mintegral:17.1.91.0")
    implementation("io.cloudx:adapter-unityads:4.21.0.2")
    implementation("io.cloudx:adapter-levelplay:9.7.0.0")              // ironSource
    implementation("io.cloudx:adapter-inmobi:11.5.1.0")
    implementation("io.cloudx:adapter-digitalturbine:8.5.0.0")         // DT Exchange
    implementation("io.cloudx:adapter-moloco:4.13.0.2")
    implementation("io.cloudx:adapter-bidmachine:3.8.0.1")             // 勿升级为 4.0.0.1，避免跨大版本冲突
    implementation("io.cloudx:adapter-bigo:6.1.0.0")
}
```

### 4. Android 冲突处理规则
- **若接入了 `flutter_ad_pangle` 且同时将 Pangle 作为其他平台的广告源**，必须在 `android/app/build.gradle.kts` 顶层加上全局排除，防止普通版 `pag-sdk` 与聚合版 `pag-sdk-m` 重复类冲突：
  ```kotlin
  configurations.configureEach {
      exclude(group = "com.pangle.global", module = "pag-sdk")
  }
  ```
- **若未接入 `flutter_ad_pangle`**，则**不要**加上述 `exclude`（否则其他平台的 Pangle Adapter 将缺少底层 Pangle SDK）。
- **若宿主仅接入 TopOn**：`com.anythink.sdk:adapter-tpn-*` 的 POM 不传递引入第三方广告 SDK 本体，需显式补充所需广告源的原生 SDK 依赖；同时严禁使用旧版 `6.5.40`（其引用了 `core-tpn:6.6.41` 已移除的混淆类）。
- **CloudX LevelPlay**：`io.cloudx:adapter-levelplay:9.7.0.0` 注册为 Mediator（`io.cloudx.mediator.levelplay`），非普通 Bidder 适配器。

### 5. `AndroidManifest.xml` 与 `proguard-rules.pro`
- 权限：声明 `INTERNET` 与 `com.google.android.gms.permission.AD_ID`（见 [AndroidManifest.xml](example/android/app/src/main/AndroidManifest.xml)）。
- 接入 AdMob 时必须在 `<application>` 下配置真实 `com.google.android.gms.ads.APPLICATION_ID`（如仅测试可用 Google 官方测试 ID `ca-app-pub-3940256099942544~3347511713`）；如需关闭原生广告调试浮窗则设置 `com.google.android.gms.ads.flag.NATIVE_AD_DEBUGGER_ENABLED` 为 `false`。
- `proguard-rules.pro` 至少保留（`google.ads.mediation` 与 `pangle.mediation.adapter` 部分 AAR 未自带 `proguard.txt`，必须显式保活）：
  ```proguard
  -keep class io.flutter.plugins.googlemobileads.** { *; }
  -keep class com.google.ads.mediation.** { *; }
  -keep class com.bytedance.sdk.openadsdk.mediation.adapter.** { *; }
  -dontwarn com.amazon.**
  -dontwarn org.slf4j.impl.**
  ```
- 若使用 AdMob Native 广告，在 [MainActivity.kt](example/android/app/src/main/kotlin/com/example/flutter_ad_plugin_example/MainActivity.kt) 中注册 `homeListTile` 与 `fullScreenNative` 两个 `NativeAdFactory`。

---

## 🍎 五、步骤三：iOS 原生全流程配置与五大冲突决策树

### 1. 基础环境要求（`ios/Podfile`）
- 最低系统版本：`platform :ios, '15.0'`
- 必须启用：`use_frameworks!`
- 保持 `pubspec.yaml` 中 `enable-swift-package-manager: false`。

### 2. 五大核心冲突决策树（AI 必须按实际组合判断）

| 冲突场景 | 触发条件 | 正确处理方式 | 未触发条件时的常规做法 |
| --- | --- | --- | --- |
| **① Pangle 双 SDK 冲突**<br>(`Ads-Global` vs `Ads-Global-M`) | 接入了 `flutter_ad_pangle`，且将 `pangle` 作为 AdMob/MAX/TopOn/CloudX 广告源 | **绝对禁止**写官方 `GoogleMobileAdsMediationPangle`、`AppLovinMediationByteDanceAdapter`、`TPNMediationPangleAdapter`、`CloudXPangleAdapter` Pod：<br>1. 统一改用 `LocalPodspecs/` 本地 Podspec（`GoogleMobileAdsMediationPangle.podspec`、`AppLovinMediationByteDanceAdapter.podspec`、`TPNMediationPangleAdapter.podspec`、`CloudXPangleAdapter.podspec`），将依赖中的 `Ads-Global` 替换为 `Ads-Global-M` | **未接入** `flutter_ad_pangle` 时，可直接写官方 Pod（`GoogleMobileAdsMediationPangle`、`AppLovinMediationByteDanceAdapter`、`TPNMediationPangleAdapter`、`CloudXPangleAdapter`） |
| **② `AppLovinSDK` 版本死锁**<br>(`13.6.3` vs `13.6.4`) | 同时接入 `flutter_ad_max`（锁 `13.6.3`）和 `flutter_ad_topon`（且 TopOn 需要 AppLovin 源） | 使用 `LocalPodspecs/TPNMediationApplovinAdapter.podspec`（复用 `13.6.4.2.1` zip，将 `AppLovinSDK` 放宽为 `>= 13.6.0`） | 未接入 `flutter_ad_max` 时，可直接用官方 `TPNMediationApplovinAdapter` |
| **③ Pangle Mediation 特殊源** | 接入 `flutter_ad_pangle` 且需要 AdMob / DT Exchange / Moloco | 1. **Pangle → AdMob**：官方未发 Pod，从 `example/ios/Runner/Frameworks/` 引入 `PAGMAdmobAdapter.xcframework`（`Do Not Embed`）<br>2. **Pangle → DT / Moloco**：使用 `/Custom` subspec（`PAGMDTExchangeAdapter/Custom`、`PAGMMolocoAdapter/Custom`）共享 `Fyber_Marketplace_SDK 8.5.1` 和 `MolocoSDKiOS 4.11.1` | — |
| **④ `secmtp_sdk` 构建缺失** | 接入 `flutter_ad_topon` | 在 `post_install` 中调用 `flutter_ad_topon_configure_secmtp_sdk(installer)` | 未接入 `flutter_ad_topon` 时不加 |
| **⑤ `BigoADS` 导致 iOS 26+ Apple Silicon 模拟器构建失败** | 任意平台接入 `bigo` 广告源（引入 `BigoADS`） | 在 `post_install` 删除 `BigoADS`/`BigoADS-BigoADS` 的 `EXCLUDED_ARCHS*` 设置，并在 `post_integrate` 剔除 `Pods/Target Support Files/BigoADS/BigoADS.*.xcconfig` 中所有以 `EXCLUDED_ARCHS` 开头的行 | 未接入 `bigo` 广告源时无需处理 |

### 3. 本地去冲突 Podspec 文件模板（`ios/LocalPodspecs/`）

按决策树触发条件按需创建：

**`ios/LocalPodspecs/TPNMediationApplovinAdapter.podspec`**（仅 `flutter_ad_max` + `flutter_ad_topon` 共存且需要 AppLovin 源时创建）：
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

**`ios/LocalPodspecs/GoogleMobileAdsMediationPangle.podspec`**（仅 `flutter_ad_pangle` + `flutter_ad_admob` 共存且 AdMob 需要 Pangle 源时创建）：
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

**`ios/LocalPodspecs/AppLovinMediationByteDanceAdapter.podspec`**（仅 `flutter_ad_pangle` + `flutter_ad_max` 共存且 MAX 需要 Pangle 源时创建）：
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

**`ios/LocalPodspecs/TPNMediationPangleAdapter.podspec`**（仅 `flutter_ad_pangle` + `flutter_ad_topon` 共存且 TopOn 需要 Pangle 源时创建）：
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

**`ios/LocalPodspecs/CloudXPangleAdapter.podspec`**（仅 `flutter_ad_pangle` + `flutter_ad_cloudx` 共存且 CloudX 需要 Pangle 源时创建）：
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

### 4. 本地 Frameworks 核对表（`ios/Runner/Frameworks/`）

若将以下静态 `xcframework` 放入宿主 `ios/Runner/Frameworks/`，务必在 Xcode `Runner` target 中配置为 **Link（`Do Not Embed`）**，并确认 `Pods-Runner.*.xcconfig` 的 `OTHER_LDFLAGS` 包含 `-ObjC`（CocoaPods 会自动注入）：

| 文件 | 聚合方向 | 内部版本 | 核心类（验证未被 dead-strip） |
| --- | --- | --- | --- |
| `PAGMAdmobAdapter.xcframework` | Pangle Mediation → AdMob | `12.10.0.0` | `PAGMAdMobNetworkAdapter` |

### 5. `Podfile` 完整参考结构（按需裁剪保留对应分组和广告源）

```ruby
source 'https://cdn.cocoapods.org/'
platform :ios, '15.0'
ENV['COCOAPODS_DISABLE_STATS'] = 'true'

# ...（保留 Flutter 标准 flutter_root / podhelper 读取逻辑）

target 'Runner' do
  use_frameworks!
  flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))

  # --- AdMob ---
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

  # --- MAX ---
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

  # --- TopOn ---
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

  # --- Pangle Mediation（AdMob 源走 Runner/Frameworks/PAGMAdmobAdapter.xcframework；Meta 与 BidMachine 官方暂未提供）---
  pod 'PAGMAppLovinAdapter', '13.6.3.0'
  pod 'PAGMVungleAdapter', '7.7.8.0'
  pod 'PAGMMintegralAdapter', '8.1.6.0'
  pod 'PAGMUnityAdapter', '4.20.1.0'
  pod 'PAGMIronSourceAdapter', '9.6.1.0'
  pod 'PAGMInMobiAdapter', '11.5.0.0'
  pod 'PAGMDTExchangeAdapter/Custom', '8.5.0.0'
  pod 'PAGMMolocoAdapter/Custom', '4.12.0.0'
  pod 'PAGMBigoAdapter', '6.1.0.0'

  # --- CloudX（ironSource / LevelPlay iOS Adapter 官方暂未发布）---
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
  # 接入 flutter_ad_topon 时必填；未接入 TopOn 时可删去以下两行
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

# 接入 BIGO 源时必填：在 CocoaPods 写盘后清除 BigoADS.*.xcconfig 遗留的 Xcode 12 排除 arm64 模拟器配置
post_integrate do |installer|
  Dir.glob(File.join(installer.sandbox.root.to_s, 'Target Support Files', 'BigoADS', 'BigoADS.*.xcconfig')).each do |xcconfig_path|
    content = File.read(xcconfig_path)
    cleaned = content.lines.reject { |line| line.start_with?('EXCLUDED_ARCHS') }.join
    File.write(xcconfig_path, cleaned) if cleaned != content
  end
end
```

### 6. iOS 调试套件环境变量

> [!IMPORTANT]
> **iOS 开启 Pangle 测试套件 / TopOn Debug UI 必须传环境变量**（仅在 Debug 联调阶段使用；如由工具触发 `pod install` 也要携带同一变量）：
> ```bash
> # 开启 Pangle Mediation 测试套件（可单独使用，或与 ENABLE_TOPON_DEBUG_UI=1 组合使用）：
> (cd ios && ENABLE_PANGLE_TEST_SUITE=1 pod install)
> ENABLE_PANGLE_TEST_SUITE=1 flutter run --debug
>
> # 同时开启 TopOn Debug UI 与 Pangle 测试套件：
> (cd ios && ENABLE_PANGLE_TEST_SUITE=1 ENABLE_TOPON_DEBUG_UI=1 pod install)
> ENABLE_PANGLE_TEST_SUITE=1 ENABLE_TOPON_DEBUG_UI=1 flutter run --debug
> ```
> **发版前**务必在不带上述环境变量（或设为 `0`）时重新运行 `pod install`，彻底移除调试套件。

---

## 🛡️ 六、步骤四：iOS 归因与隐私合规（`Info.plist` / ATT / SKAN / AdAttributionKit）

### 1. `Info.plist` 必备键值

1. **AdMob App ID**（只要工程间接或直接引入 AdMob SDK 均必须配置，否则启动直接崩溃）：
   ```xml
   <key>GADApplicationIdentifier</key>
   <string>你的_ADMOB_IOS_APP_ID</string>
   <key>GADNativeAdValidatorEnabled</key>
   <false/>
   ```
2. **ATT 授权弹窗文案**（iOS 14+ 广告与调试工具获取 IDFA 必备）：
   ```xml
   <key>NSUserTrackingUsageDescription</key>
   <string>我们需要获取您的广告标识符以提供更相关的内容体验并支持广告效果归因。</string>
   ```
   > 运行时应在首帧展示后、广告初始化或请求前调用系统 `ATTrackingManager.requestTrackingAuthorization`（或 Flutter `app_tracking_transparency` 插件）弹出授权提示；在 `Info.plist` 配置好权限文案后方可上架 App Store。
3. **AdAttributionKit（iOS 17.4+ / CloudX 必备）**：
   ```xml
   <key>AdNetworkIdentifiers</key>
   <array>
     <string>38qq9uy75s.adattributionkit</string>
   </array>
   ```

### 2. 13 个广告源核心 `SKAdNetworkItems` 映射表（AI 按已选源勾选并去重写入）

| 广告源 / 归因平台 | 核心 `SKAdNetworkIdentifier`（全部小写） |
| --- | --- |
| **AdMob (Google)** | `cstr6suwn9.skadnetwork` |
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

> 上表提供的是**各网络主/核心 ID**，完整示例见 [Info.plist](example/ios/Runner/Info.plist)。注意单 AppLovin 主列表（`https://skadnetwork-ids.applovin.com/v1/skadnetworkids.json`）仅覆盖主网与部分源；若集成全 13 源（含 BidMachine、BIGO、DT Exchange、InMobi、Liftoff、Mintegral、Unity），需通过 AppLovin MAX 官方多网络端点 `https://unity.applovin.com/max/1.0/skadnetwork_ids?ad_networks=Google,AppLovin,BidMachine,BigoAds,Facebook,Fyber,InMobi,IronSource,Mintegral,Moloco,ByteDance,UnityAds,Vungle` 合并去重写入 `SKAdNetworkItems`，以消除 iOS MAX Debugger 的 `SKADNETWORK IDENTIFIERS Incomplete`。

### 3. CMP（Google UMP）与隐私参数透传
- 插件**不硬编码任何 GDPR / CCPA / COPPA 同意状态**；仅接入 `flutter_ad_admob` 时才提供 Google UMP 封装 `AdmobConsent`，未接入 AdMob 的宿主不会引入 UMP 依赖。
- **AdMob UMP 接入规范**：
  1. **默认并发模式（UMP 独立执行）**：启动时让 `unawaited(admobConsent.gatherConsent())` 与 `adPlugin.init()` / `preload()` / `show()` **并发执行**，不管用户同意与否均正常初始化、加载与展示广告。
  2. 设置页使用 `ValueListenableBuilder<bool>(valueListenable: admobConsent.privacyOptionsRequired, ...)`（或 `await admobConsent.isPrivacyOptionsRequired()`）仅在欧盟等 UMP 要求提供入口的地区渲染「隐私设置 / 查看协议」按钮，点击调用 `await admobConsent.showPrivacyOptionsForm()`（与同意表单共享互斥锁，不会重叠触发）；Debug 联调可传 `debugGeography: AdmobConsentDebugGeography.eea` 与 `testDeviceHashedIds`。
  3. **可选严格 GDPR 门控**：如需按欧盟法规在获得同意后才初始化或展示，`AdmobConsent` 仍支持 `isShowingForm`、`canRequestAds()` 与 `gatherConsent(onCanRequestAds: ...)`。
- **Pangle Mediation**：可在构造 `PanglePlatform` 时传入 `privacy: PanglePrivacyConfig(childDirected: ..., gdprConsent: ..., doNotSell: ..., paConsent: ...)`。
- **CloudX**：可在构造 `CloudXPlatform` 时传入 `privacy: CloudXPrivacyConfig(hasUserConsent: ..., doNotSell: ...)`；同时会自动读取宿主 CMP 写入的 IAB TCF / GPP / US Privacy 字符串。

---

## 💻 七、步骤五：Flutter / Dart 业务层接入

### 1. 进程级单实例约束
`MaxPlatform`、`TopOnPlatform`、`PanglePlatform`、`CloudXPlatform` 底层均绑定了进程全局监听通道，**同一进程内同一平台只能创建一个存活实例**，重复构造会抛出 `StateError`（只有在调用 `dispose()` 后才可重建）。

### 2. 初始化与调试入口代码模板

- `AdPlugin.init()` 并行启动各已注册平台 SDK 和广告配置加载。所有平台及配置均成功完成后，`init()` 才成功返回。可通过 `initializationStatuses` 查看各平台的状态。
- `preload()` 和 `show()` 需在 `await adPlugin.init()` 成功后调用。若冷启动设有展示预算，预算需覆盖初始化和加载。预算耗尽后结束本次开屏展示尝试，初始化仍可继续，供后续广告请求使用。
- 若冷启动需要在各平台初始化期间加载开屏广告，先启动 `init()` 并处理其错误，再调用 `preloadOpen(eventName: ..., timeout: ...)`。该方法等待配置，只使用开屏位配置中已就绪的平台。返回 `true` 且仍有展示预算时，可调用 `showCachedOpen(eventName: ...)`。
- AdMob 初始化仍等待 Google Mobile Ads SDK 返回。通过现有 Debug UI 中的 Ad Inspector 检查广告网络。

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

// UMP 独立执行。广告预加载和展示等待插件初始化；按需显示“隐私设置”按钮。
Future<void> launchAds(
  BuildContext context,
  Map<String, dynamic> adConfigJson,
) async {
  unawaited(admobConsent.gatherConsent());
  await initAds(adConfigJson);
  await adPlugin.preload('open', eventName: 'cold_start');

  if (context.mounted) {
    await adPlugin.show('open', context: context, eventName: 'open_cold');
  }
}

/// 在设置页中：仅欧盟等 UMP 要求展示的地区才渲染“查看隐私协议”按钮。
Widget buildPrivacySettingsButton() {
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

Future<void> initAds(Map<String, dynamic> adConfigJson) async {
  final admob = AdmobPlatform(testDeviceIds: const []);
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
    // privacy: const PanglePrivacyConfig(...),
  );
  final cloudx = CloudXPlatform(
    appKey: 'YOUR_CLOUDX_APP_KEY',
    logEnabled: kDebugMode,
    // privacy: const CloudXPrivacyConfig(...),
  );

  adPlugin = AdPlugin(
    config: adConfigJson,
    // 按需接入时，只把需要的 Platform 放进列表即可
    platforms: [admob, max, topon, pangle, cloudx],
    onEvent: (event) {
      // 将 AdEvent 上报至业务埋点（Firebase / Adjust / AppsFlyer / 自研等）
      // 字段包含 eventType, requestedPlacement, placement, eventName,
      // adType, source, adUnitId, revenue, estimatedRevenue, currency,
      // rewardAmount, rewardLabel, network, errorCode, errorReason, extras
    },
    onAdNotReady: (event) {
      // 无缓存且需要提示时的回调
    },
    verboseLogging: kDebugMode,
  );

  await adPlugin.init();
  await adPlugin.preloadPlacements(
    const [
      PlacementType('open'),
      PlacementType('behavior'),
      PlacementType('home'),
      PlacementType('bottom_banner'),
    ],
    eventName: 'cold_start',
  );
}
```

### 3. JSON 配置与各平台 `source` 标识
JSON 中 `source`（或 `ad_source`）取值必须精确匹配：
- `admob`、`max`、`topon`、`pangle`、`cloudx`
- TopOn 专属扩展字段（写在广告单元的 `options` 中）：使用 `sceneID` 传递场景 ID，SDK 额外参数放入 `extraMap`；Banner / Native 尺寸通过 `ATCommon.getAdSizeKey()` 等参数放在 `extraMap` 中。
- AdMob Native 需在 iOS [AppDelegate.swift](example/ios/Runner/AppDelegate.swift) 与 Android [MainActivity.kt](example/android/app/src/main/kotlin/com/example/flutter_ad_plugin_example/MainActivity.kt) 注册 `homeListTile` 与 `fullScreenNative` Native Factory。

### 4. 各平台调试器调用与全屏恢复兜底
- **AdMob**：`admob.openAdInspector(onError: (msg) {});`
- **MAX**：`await max.showMediationDebugger();`（若前后台切换后 SDK 未回传隐藏回调，可调用 `max.recoverDismissedShow(type: ..., adUnitId: ...)` 恢复宿主会话并排空原生句柄）
- **TopOn**：`await topon.showDebugger();`（Android Debug 自动可用；iOS 需 `ENABLE_TOPON_DEBUG_UI=1`；异常遗留可调用 `topon.recoverDismissedShow(placementId)`）
- **Pangle Mediation**：`final res = await pangle.showDebugger();`（iOS 需 `ENABLE_PANGLE_TEST_SUITE=1`）
- **CloudX**：`final ok = await cloudx.showDebugger();`（异常遗留可调用 `cloudx.recoverDismissedShow()`）
- **日志输出说明**：核心 [AppLogger](packages/flutter_ad_core/lib/src/platform/app_logger.dart) 默认输出彩色日志（可通过 `colorEnabled: false` 关闭）。

---

## 🧪 八、步骤六：AI 自动化验证门禁与报错速查表

### 1. AI 完成集成后必须跑通的验证命令

- [ ] Flutter 静态检查与单元测试全部通过（`flutter pub get && flutter analyze && flutter test`）
- [ ] Android `releaseRuntimeClasspath` 无 `FAILED` 且按预期排除 `pag-sdk`
- [ ] Android Debug 与 Release（R8）APK 均构建通过
- [ ] iOS `Info.plist` 校验通过，`Podfile.lock` 不含普通版 `Ads-Global`
- [ ] iOS 真机（`--no-codesign`）与模拟器（`--simulator --debug`）均构建通过，且静态 Adapter 符号未被裁剪

按实际接入的端依次执行：

1. **Flutter 静态检查与测试**：
   ```bash
   flutter pub get
   flutter analyze
   flutter test
   ```
2. **Android 依赖解析与双模式构建**：
   ```bash
   cd android && ./gradlew :app:dependencies --configuration releaseRuntimeClasspath
   # 检查：无 FAILED；接入 flutter_ad_pangle 时不存在 com.pangle.global:pag-sdk；io.bidmachine:ads 版本对齐（如 3.8.0）
   cd .. && flutter build apk --debug
   flutter build apk --release
   ```
3. **iOS 配置校验、Pod 解析、真机 + 模拟器构建与符号验证**：
   ```bash
   plutil -lint ios/Runner/Info.plist
   cd ios && pod install
   # 若接入了 flutter_ad_pangle，必须确认 Podfile.lock 中绝对不存在普通版 `Ads-Global (`
   cd .. && flutter build ios --no-codesign
   flutter build ios --simulator --debug
   ```
   若使用了本地 `.xcframework` 或 `LocalPodspecs`，用 `nm` 校验对应类未被 dead-strip 裁剪（真机构建查 `Runner.app/Runner`；Xcode 16+ 开启 `ENABLE_DEBUG_DYLIB=YES` 的模拟器 Debug 构建查 `Runner.app/Runner.debug.dylib`）：
   ```bash
   BIN="build/ios/iphonesimulator/Runner.app/Runner.debug.dylib"
   [ -f "$BIN" ] || BIN="build/ios/iphonesimulator/Runner.app/Runner"
   nm -gU "$BIN" | grep -E "GADMediationAdapterPangle|ALByteDanceMediationAdapter|ATPangleInitAdapter|PAGMAdMobNetworkAdapter|ATApplovinInitAdapter|CloudXPangleAdapter"
   ```

### 2. 高频踩坑速查表

| 报错现象 | 根本原因 | 精确解决方案 |
| --- | --- | --- |
| Android 出现 `Duplicate class com.bytedance.sdk.openadsdk.*` | 同时引入了 `pag-sdk` 与 `pag-sdk-m` | 在 `app/build.gradle.kts` 增加 `configurations.configureEach { exclude(group = "com.pangle.global", module = "pag-sdk") }` |
| Android 提示找不到 `com.explorestack:protobuf-java` | BidMachine 仓库过滤未放行传递依赖组 | 在 `https://artifactory.bidmachine.io/bidmachine` 的 `content` 中同时加上 `includeGroup("com.explorestack")` |
| Android `Lifecycle 2.11 requires compileSdk 37` | 某些 Adapter 拉高了 `lifecycle-runtime-compose` | 在 `dependencies` 添加 `constraints` 严格锁定 `androidx.lifecycle:lifecycle-runtime-compose:2.10.0` |
| iOS `pod install` 报错 `AppLovinSDK = 13.6.3` 与 `13.6.4` 冲突 | `applovin_max` 锁 `13.6.3`，而 TopOn 官方仅发了 `13.6.0` 和 `13.6.4` | 使用 `LocalPodspecs/TPNMediationApplovinAdapter.podspec` 放宽至 `>= 13.6.0` |
| iOS `pod install` 报错 `Ads-Global` 与 `Ads-Global-M` 冲突 | 引入了官方 Pangle Adapter Pod | 改用 `LocalPodspecs/` 下替换依赖为 `Ads-Global-M` 的本地 Podspec（仅 `PAGMAdmobAdapter.xcframework` 手动导入） |
| MAX 报 `Bad state: MAX fullscreen unit is already owned` | 多个并发预加载槽位共用了同一个 MAX `adUnitId`，或前一次加载超出客户端 `load_timeout` 后原生请求仍在途（weak network）又触发补仓 | 并发预加载的不同广告槽位禁止复用同一个 MAX `adUnitId`；弱网环境下等待原生请求回调结束后再补仓，或优先排查代理/海外网络连通性 |
| iOS 模拟器（iPhone 17 Pro / iOS 26+）报错 `No Xcode build settings have been found` | `BigoADS` xcconfig 残留 Xcode 12 排除 `arm64` 模拟器配置，导致 Flutter 写入 `EXCLUDED_ARCHS[sdk=iphonesimulator*]=i386 arm64` | 在 `Podfile` 的 `post_install` 与 `post_integrate` 清理 `BigoADS.*.xcconfig` 的 `EXCLUDED_ARCHS` 行 |
| iOS 报错 `'FlutterAdTopOnPlugin' has different definitions in different modules` | 从旧 ObjC 版 `flutter_ad_topon` 升级至 Swift 版后，增量缓存 `build/ios/*/flutter_ad_topon` 仍留有旧 `FlutterAdTopOnPlugin.h` | 清理 `build/ios/*/flutter_ad_topon`（或执行 `flutter clean`）后重跑 `pod install` |
| iOS 打开 Pangle 测试套件 / TopOn Debug UI 报缺少调试套件 | iOS 构建时未带环境变量安装 Pod 与启动 | 执行 `(cd ios && ENABLE_PANGLE_TEST_SUITE=1 ENABLE_TOPON_DEBUG_UI=1 pod install)` 并带同一环境变量运行 `flutter run --debug`；发版前无变量重跑 `pod install` |
| Android TopOn Debug UI 提示 `Adx 未集成Adapter` | 缺少 TopOn Android 自家 ADX 必选依赖（iOS `TPNiOS` 已内置） | 引入 `com.anythink.sdk:adapter-tpn-sdm:6.5.80.1.0` + `com.smartdigimkttech.sdk:smartdigimkttech-sdk:6.5.80` |
| 公开测试 ID 下 AdMob 仅显少数 `Failure` 或 Pangle 显 `0 Ad Networks` | 两家 Debug UI 均为纯服务端驱动，公开测试 ID 无对应聚合下发配置 | 属正常现象；改用开启聚合且已配源的真实 App ID 后即可正常显示 |
| `flutter analyze` 在子包报大量 `google_mobile_ads` / `mockito` 错误 | 子包 `build/ios/SourcePackages` 缓存被 Analyzer 扫描 | 删除 `packages/*/build/ios`，并在根 `analysis_options.yaml` 的 `exclude` 加入 `"**/build/**"` |

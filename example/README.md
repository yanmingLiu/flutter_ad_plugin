# 🧪 广告插件测试 Demo

在 Android 或 iOS 上运行 example。首页可以进入混合业务测试、单平台测试或原生调试工具。example 已按 5 个聚合平台配置全部已发布的第三方广告源适配器（详见下方 [全平台广告源接入矩阵（5 × 13）](#-全平台广告源接入矩阵5--13)）。其中原生插件 `flutter_ad_pangle` 与 `flutter_ad_topon` 均已统一使用 Android Kotlin（包名 `io.github.yanmingliu.*`）+ iOS Swift 实现。

```bash
# 本仓库已启用 Dart Pub Workspace，建议先在仓库根目录统一解析全仓依赖：
flutter pub get
cd example
flutter run
```

> [!IMPORTANT]
> **iOS 开启 Pangle 测试套件 / TopOn Debug UI 必读**：Android Debug 默认自带调试套件；**iOS 必须带环境变量重装 Pod 并用同一变量启动**，否则点击打开调试器会提示缺少调试套件：
> ```bash
> # 1. 在 example/ios 安装 iOS 调试套件（单独开启 Pangle 测试套件，或组合开启 TopOn Debug UI）：
> (cd example/ios && ENABLE_PANGLE_TEST_SUITE=1 pod install)
> # 如需同时启用 TopOn Debug UI：
> (cd example/ios && ENABLE_PANGLE_TEST_SUITE=1 ENABLE_TOPON_DEBUG_UI=1 pod install)
>
> # 2. 带同一环境变量运行 iOS Debug：
> cd example
> ENABLE_PANGLE_TEST_SUITE=1 ENABLE_TOPON_DEBUG_UI=1 flutter run --debug
> ```
> **发版前**务必在不带上述环境变量（或设为 `0`）时重新运行 `(cd example/ios && pod install)` 移除调试套件。

## 🎯 广告加载和展示

| 入口 | 覆盖范围 |
| --- | --- |
| 混合业务测试 | 直接集成 AdMob、AppLovin MAX、TopOn、Pangle、CloudX 5 大聚合平台（按凭据就绪自动纳入瀑布流）、冷热启动开屏、业务插屏、激励优先展示、双原生与 Banner |
| 单平台广告测试（5 平台） | 首页独立覆盖 AdMob、AppLovin MAX、TopOn、Pangle、CloudX 单平台广告测试（MAX 需传 `MAX_SDK_KEY` 及 `MAX_{OPEN,INTERSTITIAL,REWARDED,BANNER,NATIVE}_SLOT_ID`） |

AdMob 根据设备系统选择公开测试广告位。Pangle 默认使用
[官方公开 App ID 和竖屏瀑布流广告位](https://www.pangleglobal.com/integration/How-to-Test-Pangle-Ads-with-Ad-ID)。

### TopOn 和 CloudX 官方测试示例

- **TopOn** 默认按系统使用官方 Flutter Demo 的 App ID、App Key、Debug Key 和广告位。首页可测试开屏、插屏、激励、Banner、Native，也可打开 Debugger UI。使用自己的应用时，传入对应的 `TOPON_APP_ID`、`TOPON_APP_KEY` 和 `TOPON_OPEN_SLOT_ID`、`TOPON_INTERSTITIAL_SLOT_ID`、`TOPON_REWARDED_SLOT_ID`、`TOPON_BANNER_SLOT_ID`、`TOPON_NATIVE_SLOT_ID`。自定义 Debugger UI 还需要 `TOPON_DEBUG_KEY`。 [TopOn 官方 Flutter Demo 配置](https://github.com/toponteam/TPN-Flutter-Demo/blob/main/lib/configuration_sdk.dart)
- **CloudX** 默认按系统使用官方公开的 App Key 和插屏广告位。Android 应用 ID 和 iOS Bundle ID 都是这组配置绑定的 `io.cloudx.sample`。直接运行 Demo，即可进入 CloudX 插屏测试或打开 Mediation Debugger，无需传入参数。公开 Flutter 示例配置只提供插屏广告位。 [CloudX 官方示例说明](https://docs.cloudx.io/en/flutter/sample-app) · [官方配置](https://github.com/cloudx-io/cloudx-flutter-public/blob/main/lib/cloudx/demo_config.dart)
若使用自己的 Pangle App，请同时设置 `PANGLE_APP_ID`、`PANGLE_OPEN_SLOT_ID`、
`PANGLE_INTERSTITIAL_SLOT_ID` 和 `PANGLE_REWARDED_SLOT_ID`。
业务页通过 `lib/integration_templates.dart` 中的 `localAdConfig` 配置广告源和权重。

## 🛠️ 平台调试工具

| 平台 | 工具 | 所需配置 |
| --- | --- | --- |
| AdMob | Ad Inspector / UMP 调试 | 使用 AdMob 测试设备，或通过 `ADMOB_TEST_DEVICE_IDS` 传入 Google Mobile Ads SDK 打印的测试设备 ID；首页底部「隐私与合规（AdMob UMP）」支持触发同意同步、打开隐私设置与重置状态，可配 `UMP_DEBUG_GEOGRAPHY=eea` 与 `UMP_TEST_DEVICE_IDS=...` 模拟欧盟弹窗 |
| AppLovin MAX | Mediation Debugger | `MAX_SDK_KEY`，可选 `MAX_TEST_DEVICE_ADVERTISING_IDS` |
| TopOn | Debugger UI | Debug 构建，默认使用官方 Demo 凭据 |
| Pangle | Mediation 测试套件 | 构建时启用测试套件，见下文 |
| CloudX | Mediation Debugger | 默认使用官方 Demo 配置 |

用 `flutter run --dart-define=KEY=VALUE` 传入表中的平台凭据（只需配置要打开的调试工具，AdMob 和 MAX 的可选测试设备标识用逗号分隔）。iOS 测试需要设备 IDFA 时，可按系统提示授权。

> [!IMPORTANT]
> **Android vs iOS 调试套件差异**：
> - **Android**：TopOn Debug UI（由 `flutter_ad_topon` 提供）与 Pangle 测试套件在 Debug 构建中均自动接入。
> - **iOS（必须显式启用环境变量）**：每次新增或切换平台测试前，先执行带环境变量的 `pod install`，再带同一环境变量运行 Debug；若依赖工具自动触发 `pod install`，也需保留这些环境变量：
>   ```bash
>   # 开启 Pangle 测试套件（可单独使用，或与 ENABLE_TOPON_DEBUG_UI=1 组合使用）
>   (cd example/ios && ENABLE_PANGLE_TEST_SUITE=1 ENABLE_TOPON_DEBUG_UI=1 pod install)
>   ENABLE_PANGLE_TEST_SUITE=1 ENABLE_TOPON_DEBUG_UI=1 flutter run --debug
>   ```
>   发版前请不带上述环境变量重跑 `(cd example/ios && pod install)` 并使用干净构建产物。

TopOn 的公开广告位由平台后台配置广告源。Demo 已在双端接入以下全量广告源适配器，并已补齐 Android 端 TopOn 自家 ADX 必选模块（`adapter-tpn-sdm` + `smartdigimkttech-sdk`；iOS `TPNiOS` 已内置）；实际拉取的广告源仍取决于各平台后台广告位配置。当前 Demo 可验证初始化、原生调试入口、加载与展示回调。

### 五大平台 Debug UI 检测机制与公开测试 ID 预期说明

| 聚合平台 | Debug UI 扫描方式 | 使用 Demo 公开测试 ID 时的正常表现 |
| --- | --- | --- |
| **CloudX** | **本地扫描全部已装 Adapter** + 服务端状态 | iOS 12/12、Android 12/12（+ LevelPlay Mediator）全部识别；未在后台下发配置的源标 `Non-Configured` |
| **AppLovin MAX** | **本地扫描全部已装 Adapter** | 传入有效 `MAX_SDK_KEY` 后 12/12 全部识别 |
| **TopOn** | **本地按内置静态白名单扫描** | 白名单内含 `Adx` 共 **12/12 全绿**；`Moloco`、`BidMachine` 虽已打入包内，但未收录在官方 `debugger-ui-tpn` 白名单中（不可见属正常） |
| **AdMob** | **纯服务端驱动**（仅展示当前 App ID 后台聚合组配过的源） | 公开测试 App ID 仅含少数示例项（如 AppLovin、Liftoff、InMobi 等）且因占位 Key 标 `Failure`；换真实 App ID 并配聚合组后即显示 `Ready` |
| **Pangle Mediation** | **纯服务端驱动**（读取服务端下发 `pagm_sdk_settings_<appId>` 中的 `adn_init_conf`） | 公开测试 ID `8025677` 未开通聚合模式会返回 `40004` 导致显示 `0 Ad Networks`；换真实聚合 App ID 后即正常展示 |

## 📊 全平台广告源接入矩阵（5 × 13）

Demo 工程（[Android build.gradle.kts](android/app/build.gradle.kts) / [iOS Podfile](ios/Podfile)）已为 **AdMob、AppLovin MAX、TopOn、Pangle Mediation、CloudX** 五大聚合平台统一接入并对齐以下 13 个广告源。

### 1. 聚合平台底座 SDK 版本

| 聚合平台 | Android 核心 SDK | iOS 核心 SDK |
| --- | --- | --- |
| **AdMob** | `com.google.android.gms:play-services-ads:25.5.0` | `Google-Mobile-Ads-SDK 13.11.0` |
| **AppLovin MAX** | `com.applovin:applovin-sdk:13.6.3` | `AppLovinSDK 13.6.3` |
| **TopOn** | `com.anythink.sdk:core-tpn:6.6.41` | `TPNiOS 6.5.82` |
| **Pangle Mediation** | `com.pangle.global:pag-sdk-m:8.4.6.6` | `Ads-Global-M 8.4.7.0` |
| **CloudX** | `io.cloudx:sdk:4.13.0` | `CloudXCore 3.13.0` |

### 2. 13 个广告源 × 5 聚合平台最终矩阵表

> 图例：`✅` 官方仓库标准接入或内置；`🧩` 通过本地 `.xcframework` / `LocalPodspecs` / `exclude` 去冲突接入；`❌` 官方未提供；`A:` Android Gradle 依赖版本，`I:` iOS Pod / 本地 Framework 版本。

| 广告源 | AdMob | AppLovin MAX | TopOn | Pangle Mediation | CloudX |
| --- | --- | --- | --- | --- | --- |
| **AdMob** | ✅ 内置 (`play-services-ads:25.5.0` / `Google-Mobile-Ads-SDK 13.11.0`) | ✅ A: `google-adapter:25.5.0.0`<br>✅ I: `AppLovinMediationGoogleAdapter 13.11.0.0` | ✅ A: `adapter-tpn-admob:25.5.0.1.2`<br>✅ I: `TPNMediationAdmobAdapter 13.11.0.2.0` | ✅ A: `admob-adapter:25.5.0.0`<br>🧩 I: 本地 `PAGMAdmobAdapter.xcframework` | ✅ A: `adapter-googlewaterfall:25.5.0.0`<br>✅ I: `CloudXGoogleWaterfallAdapter 13.11.0.0` |
| **AppLovin** | ✅ A: `applovin:13.6.3.0`<br>✅ I: `GoogleMobileAdsMediationAppLovin 13.6.3.0` | ✅ 内置 (`applovin-sdk:13.6.3` / `AppLovinSDK 13.6.3`) | ✅ A: `adapter-tpn-applovin:13.6.3.1.0`<br>🧩 I: 本地 Podspec `TPNMediationApplovinAdapter 13.6.4.2.1` | ✅ A: `applovin-adapter:13.6.3.0`<br>✅ I: `PAGMAppLovinAdapter 13.6.3.0` | ✅ A: `adapter-applovin:13.6.3.2`<br>✅ I: `CloudXAppLovinAdapter 13.6.3.1` |
| **Meta** | ✅ A: `facebook:6.22.0.1`<br>✅ I: `GoogleMobileAdsMediationFacebook 6.22.0.0` | ✅ A: `facebook-adapter:6.22.0.1`<br>✅ I: `AppLovinMediationFacebookAdapter 6.22.0.4` | ✅ A: `adapter-tpn-facebook:6.22.0.1.1`<br>✅ I: `TPNMediationFacebookAdapter 6.22.0.2.1` | ❌ 官方未提供 | ✅ A: `adapter-meta:6.22.0.2`<br>✅ I: `CloudXMetaAdapter 6.22.0.1` |
| **Pangle** | 🧩 A: `pangle:8.4.0.5.0` (排除 `pag-sdk`)<br>🧩 I: 本地 Podspec `GoogleMobileAdsMediationPangle 8.4.0.8.0` | 🧩 A: `bytedance-adapter:8.4.0.5.0` (排除 `pag-sdk`)<br>🧩 I: 本地 Podspec `AppLovinMediationByteDanceAdapter 8.4.0.9.0` | 🧩 A: `adapter-tpn-pangle:8.3.0.4.1.1` (排除 `pag-sdk`)<br>🧩 I: 本地 Podspec `TPNMediationPangleAdapter 8.4.0.9.2.0` | ✅ 内置 (`pag-sdk-m:8.4.6.6` / `Ads-Global-M 8.4.7.0`) | 🧩 A: `adapter-pangle:8.4.0.5.0` (排除 `pag-sdk`)<br>🧩 I: 本地 Podspec `CloudXPangleAdapter 8.3.0.9.0` |
| **Liftoff (Vungle)** | ✅ A: `vungle:7.8.0.0`<br>✅ I: `GoogleMobileAdsMediationVungle 7.7.8.0` | ✅ A: `vungle-adapter:7.8.0.0`<br>✅ I: `AppLovinMediationVungleAdapter 7.7.8.0` | ✅ A: `adapter-tpn-vungle:7.8.0.1.0`<br>✅ I: `TPNMediationVungleAdapter 7.7.8.2.0` | ✅ A: `vungle-adapter:7.8.0.0`<br>✅ I: `PAGMVungleAdapter 7.7.8.0` | ✅ A: `adapter-vungle:7.7.9.1`<br>✅ I: `CloudXVungleAdapter 7.7.8.0` |
| **Mintegral** | ✅ A: `mintegral:17.2.21.0`<br>✅ I: `GoogleMobileAdsMediationMintegral 8.1.6.0` | ✅ A: `mintegral-adapter:17.2.21.0`<br>✅ I: `AppLovinMediationMintegralAdapter 8.1.6.0.0` | ✅ A: `adapter-tpn-mintegral:17.2.21.1.2`<br>✅ I: `TPNMediationMintegralAdapter 8.1.6.2.0` | ✅ A: `mintegral-adapter:17.2.21.0`<br>✅ I: `PAGMMintegralAdapter 8.1.6.0` | ✅ A: `adapter-mintegral:17.1.91.0`<br>✅ I: `CloudXMintegralAdapter 8.1.6.1` |
| **Unity** | ✅ A: `unity:4.21.0.0`<br>✅ I: `GoogleMobileAdsMediationUnity 4.20.1.0` | ✅ A: `unityads-adapter:4.21.0.1`<br>✅ I: `AppLovinMediationUnityAdsAdapter 4.20.1.0` | ✅ A: `adapter-tpn-unityads:4.21.0.1.1`<br>✅ I: `TPNMediationUnityAdsAdapter 4.20.1.2.0` | ✅ A: `unity-adapter:4.21.0.0`<br>✅ I: `PAGMUnityAdapter 4.20.1.0` | ✅ A: `adapter-unityads:4.21.0.2`<br>✅ I: `CloudXUnityAdsAdapter 4.20.1.1` |
| **ironSource (LevelPlay)** | ✅ A: `ironsource:9.7.0.0`<br>✅ I: `GoogleMobileAdsMediationIronSource 9.6.1.0.0` | ✅ A: `ironsource-adapter:9.7.0.0.0`<br>✅ I: `AppLovinMediationIronSourceAdapter 9.6.1.0.0` | ✅ A: `adapter-tpn-ironsource:9.6.0.1.1`<br>✅ I: `TPNMediationIronSourceAdapter 9.6.1.0.2.0` | ✅ A: `ironsource-adapter:9.6.0.0`<br>✅ I: `PAGMIronSourceAdapter 9.6.1.0` | ✅ A: `adapter-levelplay:9.7.0.0`<br>❌ I: 官方未发布 Pod |
| **InMobi** | ✅ A: `inmobi:11.5.1.0`<br>✅ I: `GoogleMobileAdsMediationInMobi 11.5.0.0` | ✅ A: `inmobi-adapter:11.5.1.0`<br>✅ I: `AppLovinMediationInMobiAdapter 11.5.0.0` | ✅ A: `adapter-tpn-inmobi:11.5.1.1.1`<br>✅ I: `TPNMediationInmobiAdapter 11.5.0.2.0` | ✅ A: `inmobi-adapter:11.5.1.0`<br>✅ I: `PAGMInMobiAdapter 11.5.0.0` | ✅ A: `adapter-inmobi:11.5.1.0`<br>✅ I: `CloudXInMobiAdapter 11.5.0.0` |
| **DT Exchange (Fyber)** | ✅ A: `fyber:8.5.1.0`<br>✅ I: `GoogleMobileAdsMediationFyber 8.5.1.0` | ✅ A: `fyber-adapter:8.5.1.0`<br>✅ I: `AppLovinMediationFyberAdapter 8.5.1.0` | ✅ A: `adapter-tpn-fyber:8.5.0.1.1`<br>✅ I: `TPNMediationFyberAdapter 8.5.1.2.1` | ✅ A: `dtexchange-adapter:8.5.1.0`<br>✅ I: `PAGMDTExchangeAdapter/Custom 8.5.0.0` | ✅ A: `adapter-digitalturbine:8.5.0.0`<br>✅ I: `CloudXDigitalTurbineAdapter 8.5.1.0` |
| **Moloco** | ✅ A: `moloco:4.14.0.0`<br>✅ I: `GoogleMobileAdsMediationMoloco 4.11.1.0` | ✅ A: `moloco-adapter:4.14.0.0`<br>✅ I: `AppLovinMediationMolocoAdapter 4.11.1.1` | ✅ A: `adapter-tpn-moloco:4.13.0.1.1`<br>✅ I: `TPNMediationMolocoAdapter 4.11.1.2.0` | ✅ A: `moloco-adapter:4.14.0.0`<br>✅ I: `PAGMMolocoAdapter/Custom 4.12.0.0` | ✅ A: `adapter-moloco:4.13.0.2`<br>✅ I: `CloudXMolocoAdapter 4.11.1.1` |
| **BidMachine** | ✅ A: `bidmachine:3.8.0.1`<br>✅ I: `GoogleMobileAdsMediationBidMachine 3.8.2.0` | ✅ A: `bidmachine-adapter:3.8.0.1`<br>✅ I: `AppLovinMediationBidMachineAdapter 3.8.2.0.0` | ✅ A: `adapter-tpn-bidmachine:3.8.0.1.2`<br>✅ I: `TPNMediationBidMachineAdapter 3.8.2.2.1` | ❌ 官方未提供 | ✅ A: `adapter-bidmachine:3.8.0.1`<br>✅ I: `CloudXBidMachineAdapter 3.8.2.1` |
| **BIGO** | ✅ A: `bigo:6.1.0.0`<br>✅ I: `GoogleMobileAdsMediationBigo 6.1.0.0` | ✅ A: `bigoads-adapter:6.1.0.0`<br>✅ I: `AppLovinMediationBigoAdsAdapter 6.1.0.1` | ✅ A: `adapter-tpn-bigo:6.1.0.1.1`<br>✅ I: `TPNMediationBigoAdapter 6.1.0.2.0` | ✅ A: `bigo-adapter:6.1.0.0`<br>✅ I: `PAGMBigoAdapter 6.1.0.0` | ✅ A: `adapter-bigo:6.1.0.0`<br>✅ I: `CloudXBigoAdapter 6.1.0.0` |

### 3. 🧩 平台相互引用与冲突处理说明

- **Android Pangle 双 SDK 冲突与版本对齐**：[build.gradle.kts](android/app/build.gradle.kts) 通过 `configurations.configureEach { exclude(group = "com.pangle.global", module = "pag-sdk") }` 全局排除普通版 `pag-sdk`，统一由 `flutter_ad_pangle` 引入的 `pag-sdk-m:8.4.6.6`（内置 `PAGSdk 8.4.0.5`，与 AdMob / MAX / CloudX 的 `8.4.0.5.0` 适配器精确对齐）作为唯一 Pangle 运行时。
- **Android TopOn ADX 模块与 POM 说明**：Android TopOn 必须随 `core-tpn` 一并接入自家 ADX 模块（`com.anythink.sdk:adapter-tpn-sdm:6.5.80.1.0` + `com.smartdigimkttech.sdk:smartdigimkttech-sdk:6.5.80`，否则 TopOn Debug UI 会提示 `Adx 未集成Adapter`；iOS `TPNiOS` 已内置）。另外 TopOn `adapter-tpn-*` 的 Maven POM **不传递引入第三方广告 SDK 本体**（且勿混用停留在 `6.5.x`、引用 `core-tpn:6.6.41` 已移除内部类的旧版 `6.5.40` 包）。在本 Demo 中底层 SDK 由同工程其他平台的 Adapter 一并拉入；若宿主**仅接入 TopOn**，需在 `build.gradle.kts` 中显式补充各广告源的原生 SDK 依赖。
- **Android CloudX LevelPlay 角色差异**：`io.cloudx:adapter-levelplay:9.7.0.0` 的内部包路径为 `io.cloudx.mediator.levelplay`（注册为 Mediator 而非普通第三方 Bidder），因此在 CloudX Debugger 的 Adapter 列表中属于 Mediator 对接模块，需配合 LevelPlay 初始化上下文使用。
- **Android BidMachine 跨大版本对齐**：补充 `https://artifactory.bidmachine.io/bidmachine` 仓库（放行 `io.bidmachine.*` 与传递依赖 `com.explorestack`），并将 CloudX 的 `adapter-bidmachine` 固定为 `3.8.0.1`，避免被拉升到 `4.0.0` 后与其他平台的 `3.8.0` Adapter 冲突。
- **iOS 统一走 CocoaPods**：[pubspec.yaml](pubspec.yaml) 设置 `enable-swift-package-manager: false`，避免 `google_mobile_ads` 通过 SwiftPM 引入第二份 `Google-Mobile-Ads-SDK`。
- **iOS 本地 Podspecs（`ios/LocalPodspecs/`）**：
  - [GoogleMobileAdsMediationPangle.podspec](ios/LocalPodspecs/GoogleMobileAdsMediationPangle.podspec)：复用官方 `8.4.0.8.0` zip，将 `Ads-Global` 依赖替换为 `Ads-Global-M`。
  - [AppLovinMediationByteDanceAdapter.podspec](ios/LocalPodspecs/AppLovinMediationByteDanceAdapter.podspec)：复用官方 `8.4.0.9.0` zip，将 `Ads-Global` 依赖替换为 `Ads-Global-M`（与 `Ads-Global-M 8.4.7.0` 内置 `8.4.0.9` 精确对齐）。
  - [TPNMediationPangleAdapter.podspec](ios/LocalPodspecs/TPNMediationPangleAdapter.podspec)：复用官方 `8.4.0.9.2.0` zip，将 `Ads-Global` 依赖替换为 `Ads-Global-M`。
  - [TPNMediationApplovinAdapter.podspec](ios/LocalPodspecs/TPNMediationApplovinAdapter.podspec)：TopOn 官方未发布 `13.6.3.*` 版本（仅 `13.6.0` 与 `13.6.4`），通过本地 Podspec 复用官方 `13.6.4.2.1` 二进制并将 `AppLovinSDK` 约束放宽至 `>= 13.6.0` 以共享 `applovin_max` 锁定的 `13.6.3`。
  - [CloudXPangleAdapter.podspec](ios/LocalPodspecs/CloudXPangleAdapter.podspec)：复用官方 `8.3.0.9.0` tag，将 `Ads-Global` 依赖替换为 `Ads-Global-M`。
- **iOS `/Custom` Subspec 与官方空缺**：Pangle Mediation 的 DT Exchange 与 Moloco 使用 `/Custom` subspec（`PAGMDTExchangeAdapter/Custom`、`PAGMMolocoAdapter/Custom`），共享已对齐的 `Fyber_Marketplace_SDK 8.5.1` 和 `MolocoSDKiOS 4.11.1`。Pangle Mediation 官方未提供 Meta 与 BidMachine Adapter；CloudX 官方暂未发布 iOS 版 ironSource / LevelPlay Adapter。
- **iOS Apple Silicon 模拟器支持（清理 `BigoADS` 残留配置）**：`BigoADS 6.1.0` 已包含 `arm64` 模拟器切片，但其 podspec 在生成的 `BigoADS.*.xcconfig` 中残留了 Xcode 12 时代排除 `arm64` 模拟器的配置，会触发 Flutter 在 iOS 26+ 模拟器上写入 `EXCLUDED_ARCHS[sdk=iphonesimulator*]=i386 arm64` 并构建失败；已在 [Podfile](ios/Podfile) 的 `post_install` / `post_integrate` 中自动清理。

### 4. 📦 iOS 本地手动导入 Frameworks（`ios/Runner/Frameworks/`）

以下 1 个静态 `xcframework` 在 Xcode `Runner` target 中链接（`Do Not Embed`），未通过 CocoaPods 重复引入，已在 `Runner` 二进制符号校验中确认留存（受 `-ObjC` 保护）：

| 本地框架文件 | 承担的聚合方向 | 内部版本 | 核心 Adapter 类 | 手动导入原因 |
| --- | --- | --- | --- | --- |
| `PAGMAdmobAdapter.xcframework` | **Pangle Mediation → AdMob** | `12.10.0.0` | `PAGMAdMobNetworkAdapter` | Pangle 官方未将该 Adapter 发布到 CocoaPods |

> [!NOTE]
> `PAGMAdmobAdapter.xcframework` 内部编译版本为 `12.10.0.0`，当前工程接入的 `Google-Mobile-Ads-SDK` 为 `13.11.0`。虽已通过静态链接，但仍建议在真机上通过 Pangle 测试套件验证一次 AdMob 广告加载，确认运行时方法调用兼容。

### 🍎 TopOn iOS

若在自己的 Flutter 应用里接入 TopOn，在现有 Podfile 的 `post_install` 里加入下列两行，保留 Flutter 原有的安装逻辑：

```ruby
require_relative '.symlinks/plugins/flutter_ad_topon/ios/secmtp_sdk_build_support'
flutter_ad_topon_configure_secmtp_sdk(installer)
```

官方 `secmtp_sdk 1.0.18` 的 podspec 缺少 `TPNiOS` 依赖声明。上述函数补齐该 Pod target 的构建顺序和 framework 搜索路径。TopOn 的 Core 和调试工具版本由插件声明。

### 🔬 Pangle 测试套件

iOS 从 `example` 目录执行以下命令。已有的 Pods 也需要显式运行一次 `pod install`，因为 Flutter 可能复用上次安装的 Pods。

```sh
(cd ios && ENABLE_PANGLE_TEST_SUITE=1 pod install)
ENABLE_PANGLE_TEST_SUITE=1 flutter run --debug
```

> [!WARNING]
> iOS 打 Release 包前，务必在 `ios` 目录运行 `ENABLE_PANGLE_TEST_SUITE=0 pod install`（或不带环境变量重跑 `pod install`）移除调试套件。

Android 的 Pangle 插件在 Debug 构建中自动接入套件。公开广告位测试可以直接从首页进入 Pangle 广告测试页。

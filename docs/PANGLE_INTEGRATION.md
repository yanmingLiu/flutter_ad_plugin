# Pangle 聚合 SDK 接入指南 (`flutter_ad_pangle`)

> **文档复核日期**：`2026-11-30`（依赖基线锁定期：`2026-11-27` ~ `2026-11-30`）
>
> **官方文档依据**：
> - iOS：[【CN】【iOS】Pangle Mediation Integration Doc](https://bytedance.sg.larkoffice.com/docx/M9tIdWMUFowqmAxU7vjcUn3nnyb)
> - Android：[【CN】【Android】Pangle Mediation Integration Doc](https://bytedance.sg.larkoffice.com/docx/GpzOdcwW4oU9qFx3cX3cikM7nbb)

---

## 1. 支持范围、阻塞项与已核验边界

### 1.1 支持矩阵与未纳入范围

| 项目 | 当前状态 | 说明 |
|---|---|---|
| **iOS 核心 SDK** | 已实现 | `Ads-Global-M` `8.5.6.2`（Swift 插件 + 轻量 Objective-C `+PAGMediation` 桥接） |
| **Android 核心 SDK** | 已实现 | `com.pangle.global:pag-sdk-m:8.5.6.0`（Kotlin `FlutterPlugin` + `ActivityAware`） |
| **已支持广告格式** | `open`、`interstitial`、`rewarded` | 仅限上述三种全屏聚合广告格式 |
| **未纳入本期范围** | `native`、`banner`、`double_native`、`rewarded_interstitial` | `PanglePlatform.inlineAdapters` 为空，`bannerWidget()` / `nativeWidget()` 返回 `null` |
| **iOS AdMob 适配器** | **⚠️ 当前阻塞项** | 见下方 [1.2 iOS AdMob 阻塞说明](#12-ios-admob-阻塞说明) |

### 1.2 iOS AdMob 阻塞说明

当前仓库 `example/pubspec.yaml` 引入的 `google_mobile_ads ^9.2.0` 强制要求 `Google-Mobile-Ads-SDK ~> 13.11`。经对 CocoaPods CDN (`cdn.cocoapods.org`) 与 `bytedance/pangle-ios-specs` 核查：

1. CocoaPods 官方源与 Pangle Spec 源均**不存在 `PAGMAdmobAdapter` Pod**。
2. 仅有的 `PAGMGamAdapter`（最高 `12.9.0.0`）面向 **Google Ad Manager**，且其 `Standard` subspec 写死 `Google-Mobile-Ads-SDK = 12.9.0`，与 `Google-Mobile-Ads-SDK ~> 13.11` 存在版本冲突，不能替代 AdMob 适配器。
3. **解除条件**：需从 Pangle 后台获取与 `Google-Mobile-Ads-SDK ~> 13.11` 兼容的 `PAGMAdmobAdapter.xcframework` 并作为本地 framework 接入宿主工程；在此之前，iOS 端不可宣称已完成 AdMob 广告源接入。

### 1.3 已核验范围（分层如实记录）

- **已核验（依赖解析、静态分析与原生构建）**：
  - 本轮使用 `/opt/homebrew/bin/dart analyze packages/flutter_ad_pangle packages/flutter_ad_core`，无告警。
  - 本轮 Android `./gradlew :app:compileDebugKotlin` 通过；iOS `xcodebuild -workspace Runner.xcworkspace -scheme Runner -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO build` 通过。
  - 本轮 `releaseRuntimeClasspath` 依赖树未包含 `com.pangle.global:test-suite`；当前 iOS `Podfile.lock` 也未包含 `MTestSuite`。
  - Flutter 单元测试本轮未重跑：当前环境没有 `flutter` 可执行文件。文档中的 Flutter 测试用例仍是交付要求，不能用本轮 Dart 静态分析或原生构建替代。
  - iOS 插件原生层：对照 `Ads-Global-M 8.5.6.2` `PAGAdSDK.xcframework` 与 `Flutter.xcframework` 通过 `clang -fsyntax-only`、`swiftc -typecheck` 与 `ruby -c flutter_ad_pangle.podspec`。
  - Android 插件原生层：对照 `pag-sdk-ad:unfat-8560` `classes.jar` 与 `flutter_embedding_debug.jar` 通过 `kotlinc -jvm-target 17` 编译校验。
  - 双端适配器版本与仓库可用性：已核验 CocoaPods CDN / `pangle-ios-specs` 与 ByteDance / Mintegral / Google / Maven Central POM 及 AAR 元数据。
- **需在宿主 / 真机阶段继续完成**：
  - 宿主侧实际应用 ID 与广告位 ID 在非美国 IP 真机环境下的 SDK 初始化、广告填充、展示与收益回调实测。
  - iOS 端启用 AdMob 源时的 `PAGMAdmobAdapter.xcframework` 联调闭环。

---

## 2. 双端锁定版本矩阵与 Moloco 门槛

### 2.1 Moloco 聚合 SDK 最低版本门槛

| 平台 | 聚合 SDK | Moloco 适配器 | 官方最低门槛 | 代码校验方式 |
|---|---|---|---|---|
| **iOS** | `Ads-Global-M` `8.5.6.2` | `PAGMMolocoAdapter` `4.12.0.0` | `8470`（`>= 8.4.7.0`） | `PangleDependencyValidator.validateMolocoSdkThreshold` |
| **Android** | `com.pangle.global:pag-sdk-m:8.5.6.0` | `com.pangle.global:moloco-adapter:4.14.0.0` | `8266`（`>= 8.2.6.6`） | `PangleDependencyValidator.validateMolocoSdkThreshold` |

> `PangleDependencyValidator` 当前是纯 Dart 版本比较工具，覆盖测试和构建前检查；它不会自动探测宿主实际是否安装了 Moloco 适配器。宿主或 CI 需要把原生返回的 `mediationVersion` 与实际适配器清单传入校验，低于门槛时拒绝配置。

### 2.2 11 个广告源（核心 + 10 个第三方适配器）锁定坐标表

| 广告源 | iOS Pod (`Ads-Global-M 8.5.6.2`) | iOS 匹配底层 SDK / 说明 | Android Gradle (`pag-sdk-m:8.5.6.0`) | Android 匹配底层 SDK / `minSdk` |
|---|---|---|---|---|
| **Pangle (Core)** | `Ads-Global-M` (`8.5.6.2`) | 内含 `PAGAdSDK` + `PAGMediation`（iOS 12.0+） | `com.pangle.global:pag-sdk-m:8.5.6.0` | `pag-sdk-ad` (`unfat-8560`), `minSdk 21` |
| **Debug 套件** | `Ads-Global-M/MTestSuite` (`8.5.6.2`) | 仅 Debug 使用，Release 必须剥离 | `com.pangle.global:test-suite:0.2.22` | 仅 `debugImplementation` 引入 |
| **1. Mintegral** | `PAGMMintegralAdapter` (`8.1.7.0`) | `MintegralAdSDK/All` (`8.1.7`) | `com.pangle.global:mintegral-adapter:17.2.21.0` | `mbridge_android_sdk:17.2.21` (`minSdk 19`) |
| **2. Moloco** | `PAGMMolocoAdapter` (`4.12.0.0`) | `MolocoSDKiOS` (`4.12.0`, iOS 13.0+) | `com.pangle.global:moloco-adapter:4.14.0.0` | `moloco-sdk:4.14.0` (`minSdk 23`) |
| **3. Unity** | `PAGMUnityAdapter` (`4.20.1.0`) | `UnityAds` (`4.20.1`, iOS 13.0+) | `com.pangle.global:unity-adapter:4.21.0.0` | `unity-ads:4.21.0` (`minSdk 19`) |
| **4. Vungle (Liftoff)** | `PAGMVungleAdapter` (`7.7.8.0`) | `VungleAds` (`7.7.8`) | `com.pangle.global:vungle-adapter:7.8.0.0` | `vungle-ads:7.8.0` (`minSdk 21`) |
| **5. AdMob** | **⚠️ 阻塞项（无官方兼容 Pod）** | 需匹配 `GMA ~> 13.11` 的本地 xcframework | `com.pangle.global:admob-adapter:25.5.0.0` | `play-services-ads:25.5.0` (**`minSdk 24`**) |
| **6. AppLovin** | `PAGMAppLovinAdapter` (`13.6.3.0`) | `AppLovinSDK` (`13.6.3`，**仅 CDN 源存在**) | `com.pangle.global:applovin-adapter:13.6.3.0` | `applovin-sdk:13.6.3` (`minSdk 19`) |
| **7. ironSource** | `PAGMIronSourceAdapter` (`9.6.1.0`) | `IronSourceSDK/Ads` (`9.6.1.0`) | `com.pangle.global:ironsource-adapter:9.6.0.0` | `mediation-sdk:9.6.0` (`minSdk 19`) |
| **8. InMobi** | `PAGMInMobiAdapter` (`11.5.0.0`) | `InMobiSDK` (`11.5.0`) | `com.pangle.global:inmobi-adapter:11.5.1.0` | `inmobi-ads-kotlin:11.5.1` (`minSdk 19`) |
| **9. DT Exchange** | `PAGMDTExchangeAdapter` (`8.5.0.0`) | `Fyber_Marketplace_SDK` (`8.5.0`, **iOS 15.0+**) | `com.pangle.global:dtexchange-adapter:8.5.1.0` | `marketplace-sdk:8.5.1` (`minSdk 23`) |
| **10. Bigo** | `PAGMBigoAdapter` (`6.1.0.0`) | `BigoADS` (`6.1.0`) | `com.pangle.global:bigo-adapter:6.1.0.0` | `bigo-ads:6.1.0` (`minSdk 19`) |

---

## 3. 原生配置、冲突规避与 Release 剥离规范

### 3.1 iOS (`ios/Podfile`)

1. **必须同时配置 CocoaPods CDN 源与 ByteDance Spec 源**：
   `PAGMAppLovinAdapter 13.6.3.0` 仅存在于 `cdn.cocoapods.org`（`pangle-ios-specs` 无此精确匹配版本），不可只保留单一源：

   ```ruby
   source 'https://cdn.cocoapods.org/'
   source 'https://github.com/bytedance/pangle-ios-specs.git'

   platform :ios, '15.0'
   ```

2. **单一 Pangle SDK 提供者**：工程内禁止混入 `Ads-Global`（单网版与聚合版 `Ads-Global-M` 同含 `PAGAdSDK`，会导致重复符号或头文件路径冲突）。
3. **连接器参数**：确保宿主 Target 的 `OTHER_LDFLAGS` 包含 `-ObjC`（`flutter_ad_pangle.podspec` 已为插件自身配置 `-ObjC` 与 `CLANG_ALLOW_NON_MODULAR_INCLUDES_IN_FRAMEWORK_MODULES = YES`）。
4. **`MTestSuite` 开关与 Release 剥离（必须重跑 `pod install`）**：
   CocoaPods 默认会将 Pod 链接到所有 Build Configuration。切勿在开启 `MTestSuite` 后直接执行 `flutter build ios --release`：

   ```ruby
   enable_pangle_test_suite = ENV['ENABLE_PANGLE_TEST_SUITE'] == '1'

   if enable_pangle_test_suite
     pod 'Ads-Global-M', '8.5.6.2', :subspecs => ['Mediation', 'MTestSuite']
   else
     pod 'Ads-Global-M', '8.5.6.2', :subspecs => ['Mediation']
   end
   ```

   - **Debug 联调**：`ENABLE_PANGLE_TEST_SUITE=1 pod install` → `ENABLE_PANGLE_TEST_SUITE=1 flutter build ios --no-codesign --debug ...`（提示：若 `flutter build ios` 自动触发 `pod install`，命令本身也需携带 `ENABLE_PANGLE_TEST_SUITE=1`，避免重新生成 Podfile 时自动剥离 `MTestSuite`）。
   - **Release 发布前**：关闭环境变量重新执行 `pod install` → `flutter build ios --release ...`，并检查打包产物 `.app` 不包含 `PAGMTestSuite` 资源与 `PAGMVisualDebug` 符号。

### 3.2 Android (`android/build.gradle.kts` & `android/app/build.gradle.kts`)

1. **最小 Maven 仓库集合（4 个）**：

   ```kotlin
   allprojects {
       repositories {
           google()
           mavenCentral()
           maven { url = uri("https://artifact.bytedance.com/repository/pangle/") }
           // 仅接入 Mintegral 时需要
           maven { url = uri("https://dl-maven-android.mintegral.com/repository/mbridge_android_sdk_oversea") }
       }
   }
   ```

   > `com.unity3d.ads-mediation:mediation-sdk:9.6.0` 已发布至 `mavenCentral()`，无需再配置旧的 `android-sdk.is.com` 仓库。

2. **SDK 版本要求与 `androidx.lifecycle` 兼容约束**：
   - 包含 `admob-adapter:25.5.0.0`（或宿主 `google_mobile_ads ^9.2.0`）时，**`minSdk` 必须 `>= 24`**；若不含 AdMob，由 `moloco-adapter` / `dtexchange-adapter` 决定至少为 `23`。
   - `compileSdk` 建议 **`36`**，Java / Kotlin 目标版本 `17`。
   - 当宿主同时接入 `google_mobile_ads ^9.2.0` 与 `moloco-adapter:4.14.0.0` 时，若遇到 `androidx.lifecycle:lifecycle-runtime-compose:2.11.0` 要求 `compileSdk 37` / `AGP 9.1.0` 的报错，可在 `app/build.gradle.kts` 将 `androidx.lifecycle` 组统一约束至 `2.10.0`（参见 `example/android/app/build.gradle.kts`）：

     ```kotlin
     configurations.all {
         resolutionStrategy.eachDependency {
             if (requested.group == "androidx.lifecycle") {
                 useVersion("2.10.0")
                 because("google_mobile_ads 9.2.0 pulls lifecycle 2.11.0 which requires compileSdk 37 / AGP 9.1.0")
             }
         }
     }
     ```

3. **精确排除单网 `pag-sdk`（绝不整组排除）**：
   `pag-sdk-m` 依赖同组的 `pag-sdk-ad`、`pag-gecko`、`pag-apm`。若第三方依赖（如其它聚合的 Pangle 适配器）引入了单网 `com.pangle.global:pag-sdk`，**只能精确排除 `module = "pag-sdk"`，严禁整组排除 `group = "com.pangle.global"`**：

   ```kotlin
   exclude(group = "com.pangle.global", module = "pag-sdk")
   ```

4. **强制向 Request 传入 `Activity`**：
   `PAGAppOpenRequest(activity)`、`PAGInterstitialRequest(activity)`、`PAGRewardedRequest(activity)` 必须传入存活的 `Activity`（DT Exchange、ironSource、Line 等三方 ADN 依赖 `Activity`，仅传 `ApplicationContext` 可能导致无填充）。`FlutterAdPanglePlugin` 已通过 `ActivityAware` 校验存活 `Activity`（`!isFinishing && !isDestroyed`）。

5. **测试套件仅限 Debug 源集**：
   插件包自身不捆绑测试套件。宿主仅在 `debugImplementation` 引入：

   ```kotlin
   dependencies {
       debugImplementation("com.pangle.global:test-suite:0.2.22")
   }
   ```

   `FlutterAdPanglePlugin.showDebugger()` 通过反射调用唯一公开静态方法 `PAGMTestSuite.launchTestSuite(Context)`；Release 构建请通过 `./gradlew app:dependencies --configuration releaseRuntimeClasspath` 核查不包含 `com.pangle.global:test-suite`。

---

## 4. Flutter 初始化、隐私配置与价值/收入口径

### 4.1 依赖与初始化示例

```yaml
dependencies:
  flutter_ad_pangle:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_pangle
      ref: v0.2.2
```

```dart
import 'package:flutter_ad_pangle/flutter_ad_pangle.dart';

final panglePlatform = PanglePlatform(
  appId: 'YOUR_PANGLE_APP_ID',
  logEnabled: true,
  // 隐私配置全字段可空，仅传入宿主明确获得的合规状态，插件绝不硬编码同意值
  privacy: const PanglePrivacyConfig(
    childDirected: null,
    gdprConsent: null,
    doNotSell: null,
    paConsent: null,
  ),
);

final adPlugin = AdPlugin(
  config: {
    'load_timeout': 7,
    'rewarded_load_timeout': 20,
    'open': [
      {'source': 'pangle', 'weight': 1, 'type': 'open', 'ad_id': 'OPEN_SLOT_ID'},
    ],
    'behavior': [
      {'source': 'pangle', 'weight': 1, 'type': 'interstitial', 'ad_id': 'INTERSTITIAL_SLOT_ID'},
    ],
    'level_h': [
      {'source': 'pangle', 'weight': 1, 'type': 'rewarded', 'ad_id': 'REWARDED_SLOT_ID'},
    ],
  },
  platforms: [panglePlatform],
  onEvent: (event) {
    // loadSucceeded 时可读取 event.estimatedRevenue 与 event.network
    // income 时可读取 event.revenue、event.currency 与 event.network
  },
);

await adPlugin.init();
```

### 4.2 价值与收入统一口径

1. **仅在 Dart 层换算一次**：原生端（Swift / Kotlin）只透传 SDK 返回的原始 `revenue`、`currency`、`network`，由 Dart 侧 `parsePangleRevenueMicros` 统一执行 `raw * 1_000_000`（例如 `0.003 -> 3000.0`）。
2. **严格校验无效值**：保留合法的 `0.0`；对 `null`、空字符串、负数、`NaN`、`Infinity` 返回 `null`，不伪造为 `0`。实际收入金额无效或 `currency` 为空时不触发 `AdEventType.income`。
3. **预测价值与实际收入分离**：
   - **加载预测价值 (`estimated_revenue`)**：加载成功时仅读取 `winEcpm`（不以 `showEcpm` 回填加载价），通过 `AdLoadResult.estimatedRevenue` 写入 `AdEventType.loadSucceeded` 事件的 `estimatedRevenue`。
   - **展示实际收入 (`income`)**：仅由展示后 SDK 的 `adDidReturnRevenue`（iOS） / `onAdReturnRevenue`（Android）回调驱动 `AdPaidCallback`，写入 `AdEventType.income` 的 `revenue` 字段；每个事件优先使用该 SDK 回调中解析出的 `network`，事件回调缺失时回退到该 `adHandle` 最近一次已知网络。
4. **生命周期与 30 秒迟到归因窗口**：
   - 仅当 SDK 明确触发 `userDidEarnReward` / `onUserEarnedReward` 时派发 `AdRewardedCallback`（关闭或播完不代替发奖）。
   - 对重复 `showed`、`dismissed`、`paid`、`rewarded`、`showFailed` 做幂等去重；加载超时或取消后若原生晚到，立即释放广告不入缓存池。
   - `dismissed` 或 `showFailed` 立即结束 `show()` Future 释放全屏锁；`dismissed` 后原生与 Dart 同时保留同一 `adHandle` 上下文 **30 秒**（可通过 `PanglePlatform(lateRevenueRetention: ...)` 调整）以归因迟到的收益回调，超时或调用 `dispose` 时立即销毁。

---

## 5. 真机联调与网络环境注意事项

- **非美国 IP 与真机要求**：Pangle 全球聚合（`Ads-Global-M` / `pag-sdk-m`）在**美国 IP** 或**iOS 模拟器**下部分三方广告源可能拒绝填充或缺少真实收益回调。联调与验收请在**非美国 IP**（如日本、韩国、新加坡、东南亚等）的**真机**环境下执行。
- **调试工具**：可通过 `await panglePlatform.showDebugger()` 唤起 Pangle Mediation 测试套件（仅 Debug 构建生效；未链接 `MTestSuite` / `test-suite` 时安全返回 `PangleDebuggerResult(supported: false)`）。

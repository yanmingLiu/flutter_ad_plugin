# Pangle 双平台聚合 SDK 接入实施计划（最终修订版）

> 历史计划。以下第三方适配器矩阵记录原接入方案。当前插件与 example 采用薄基座，
> 宿主接入以 [当前 Pangle 指南](PANGLE_INTEGRATION.md) 为准。

## Goal Description

在 `flutter_ad_plugin` 多包解耦架构下新增 **`packages/flutter_ad_pangle`** 联合插件包，基于 **Swift（iOS）+ Kotlin（Android）** 与 `MethodChannel` + `EventChannel` 现代化桥接架构，接入 **iOS `Ads-Global-M 8.5.6.2`** 与 **Android `com.pangle.global:pag-sdk-m:8.5.6.0`**，一期完整交付 **开屏（`open`）、插屏（`interstitial`）、激励（`rewarded`）** 三种全屏聚合广告格式（Native、Banner、双 Native 与插页式激励不纳入本期），并在 `example` 与独立接入文档中对齐 **11 个广告源、10 个第三方适配器**（Pangle 由核心内置，其余 10 家为 Mintegral、Moloco、Unity、Vungle/Liftoff、AdMob、AppLovin、ironSource、InMobi、DT Exchange、Bigo）。

本版计划以 **ByteDance 官方 iOS/Android 聚合接入文档**为主依据，融合 `PLAN (2).md` 的前置依赖验收、价值/收入分层与阻塞判定规范，并保留 Swift 现代插件实现：
- 官方 iOS 文档：[【CN】【iOS】Pangle Mediation Integration Doc](https://bytedance.sg.larkoffice.com/docx/M9tIdWMUFowqmAxU7vjcUn3nnyb)
- 官方 Android 文档：[【CN】【Android】Pangle Mediation Integration Doc](https://bytedance.sg.larkoffice.com/docx/GpzOdcwW4oU9qFx3cX3cikM7nbb)

```mermaid
flowchart LR
  subgraph Host["宿主应用 / example"]
    App["App & example/lib (AD_PLATFORM=pangle)"]
    HostIOS["example/ios/Podfile (pangle-ios-specs + 第三方适配器)"]
    HostAndroid["example/android/app/build.gradle.kts (10 个第三方适配器 + exclude pag-sdk)"]
  end

  subgraph Core["packages/flutter_ad_core"]
    AdPlugin["AdPlugin / AdLoaderService / AdPresenter"]
    Contracts["AdPlatform / FullscreenAdAdapter / AdLoadResult(+estimatedRevenue)"]
  end

  subgraph PanglePkg["packages/flutter_ad_pangle (NEW)"]
    Dart["PanglePlatform + Adapters + Dart 收益换算/去重/30s 窗口"]
    Bridge["MethodChannel (控制命令) + EventChannel (adHandle 隔离事件流)"]
    IOS["iOS: Swift Plugin (+轻量 ObjC/+PAGMediation 桥接) -> Ads-Global-M 8.5.6.2"]
    Android["Android: Kotlin Plugin (FlutterPlugin + ActivityAware) -> pag-sdk-m 8.5.6.0"]
  end

  App --> AdPlugin
  AdPlugin --> Contracts
  Dart --> Contracts
  Dart <--> Bridge
  Bridge <--> IOS
  Bridge <--> Android
  HostIOS -.->|"按需集成适配器 + 调试期 MTestSuite"| IOS
  HostAndroid -.->|"按需集成 10 个第三方适配器 + 调试期 test-suite"| Android
```

---

## User Review Required

> [!IMPORTANT]
> **固定版本基线与 Moloco 聚合门槛**
>
> | 平台 | 固定聚合 SDK | Moloco 适配器 | 官方注明的聚合版本门槛 |
> |---|---|---|---|
> | **iOS** | `Ads-Global-M 8.5.6.2` | `PAGMMolocoAdapter 4.12.0.0` | `8470`，即 `>= 8.4.7.0` |
> | **Android** | `com.pangle.global:pag-sdk-m:8.5.6.0` | `com.pangle.global:moloco-adapter:4.14.0.0` | `8266` 及以上，即 `>= 8.2.6.6` |
>
> - **前置依赖检查**：安装 Moloco 适配器但聚合版本低于门槛时，直接报配置错误/拒绝通过。
> - **版本诊断校验**：实施 Phase 1 先拉取 `Ads-Global-M 8.5.6.2` 与 `pag-sdk-m:8.5.6.0` 的真实头文件/AAR，校验官方版本读取 API（Android 为 `PAGMSdk.getMSDKVersion()`；iOS 核实 `8.5.6.2` 头文件实际暴露的版本/聚合状态属性），不凭猜测硬写未核实符号。

> [!CAUTION]
> **必须严格执行的依赖与运行时铁律**
> 1. **依赖解析先于业务实现验收**：先完成双平台依赖解析，确认单一 Pangle SDK 提供者、共用三方 SDK 版本一致、Moloco 门槛满足与 iOS AdMob 前置条件。**绝不通过删除版本约束掩盖冲突**。
> 2. **iOS AdMob 交付前置条件**：当前 `google_mobile_ads ^9.2.0` 强制要求 `Google-Mobile-Ads-SDK ~> 13.11`。旧的 `12.10.0.0` 或仅标注支持 `13.3.0` 的外部二进制不能直接认定兼容；官方示例中的 `PAGMGamAdapter` 也不能未经核实直接代替 AdMob Adapter。Phase 1 优先核实官方适配器的源映射与兼容范围；**缺少匹配依据时记录为明确阻塞项，绝不宣称 11 个源全部完成，也不为凑齐数量绕过兼容性核验**。
> 3. **Android 精确排除 `pag-sdk`**：检查最终依赖图中的 AdMob / AppLovin MAX 共存冲突，仅精确 `exclude(group = "com.pangle.global", module = "pag-sdk")`，**绝不能排除整个 `com.pangle.global` 组**（`pag-sdk-m` 自身还依赖同组 `pag-sdk-ad` 等模块）。
> 4. **Android 强制向 Request 传入 `Activity`**：官方 Android 文档明确要求 `PAGAppOpenRequest(activity)`、`PAGInterstitialRequest(activity)`、`PAGRewardedRequest(activity)`（**DT Exchange / IronSource / Line 依赖 `Activity`，不传可能导致无填充**），展示前必须在主线程检查 `isReady()` 与存活的 `Activity` / `UIViewController`。
> 5. **测试套件与 Release 剥离**：iOS `MTestSuite` 与 Android `test-suite:0.2.22` 仅在显式调试开关开启时引入，**Release 验收必须显式关闭开关并重新解析依赖（iOS 必须重跑 `pod install`）后构建，再检查实际产物确认未打包测试套件**。

---

## Proposed Changes

### Phase 1：依赖解析与原生前置核验（先于编码，结束必须锁定精确版本表）

1. **iOS Pod 解析核验**（`example/ios/Podfile`）：
   - 添加 `source 'https://github.com/bytedance/pangle-ios-specs.git'` 与 `source 'https://cdn.cocoapods.org/'`。
   - 确认工程内仅 `Ads-Global-M 8.5.6.2` 提供 Pangle SDK，检查 `applovin_max` / `secmtp_sdk` / `google_mobile_ads` 是否反向拉入 `Ads-Global`。
   - 对齐 `AppLovinSDK 13.6.3` 使用 `PAGMAppLovinAdapter 13.6.3.0`（不照搬官方旧示例 `13.3.0.2`）。
   - 核实 `Ads-Global-M 8.5.6.2` 真实头文件（`PAGSdk+PAGMediation.h` 等 `+PAGMediation.h` 分类与版本 API）及 `PAGMGamAdapter` / `Google-Mobile-Ads-SDK ~> 13.11` 兼容性，生成**最终锁定的 iOS 精确版本表与阻塞项记录**。
2. **Android Gradle 依赖图核验**（`example/android`）：
   - **只配置实际依赖需要的 Maven 仓库**（按解析结果保留 ByteDance、Mintegral、ironSource 等实际用到的仓库，不堆砌未使用仓库）。
   - 检查 `releaseRuntimeClasspath` 依赖树中 `google_mobile_ads` / `applovin_max` / `secmtp_sdk` 的合并版本，精确排除单网 `pag-sdk`，并生成**最终锁定的 Android 精确版本表**。

#### 11 个广告源（10 个第三方适配器）初始候选矩阵
> **约束**：下表中的“匹配宿主版 / 兼容版”仅作为 Phase 1 候选起点；**Phase 1 结束必须产出唯一精确版本表并锁定，后续阶段不再保留二选一**。

| 广告源 | Android (`com.pangle.global:*`, `pag-sdk-m:8.5.6.0`) | iOS (`Ads-Global-M 8.5.6.2`) | 说明与约束 |
|---|---|---|---|
| **Pangle** | 核心内置 | 核心内置 | 禁止混入 `pag-sdk` / `Ads-Global` |
| **Mintegral** | `mintegral-adapter:17.2.21.0` | `PAGMMintegralAdapter` (`7.7.8.1` 等候选，Phase 1 锁定) | Android 需 Mintegral 仓库 |
| **Moloco** | `moloco-adapter:4.14.0.0` | `PAGMMolocoAdapter` (`4.12.0.0`) | Android 需 `>=8.2.6.6`；iOS 需 `>=8.4.7.0` + `pangle-ios-specs` |
| **Unity** | `unity-adapter:4.21.0.0` | `PAGMUnityAdapter` (`4.14.0.1` 等候选，Phase 1 锁定) | — |
| **Vungle (Liftoff)** | `vungle-adapter:7.8.0.0` | `PAGMVungleAdapter` (`7.5.1.2` 等候选，Phase 1 锁定) | — |
| **AdMob** | `admob-adapter:25.5.0.0`（当前 Example 已解析） | **前置核实后锁定（匹配 `Google-Mobile-Ads-SDK ~> 13.11`）** | 若官方无匹配适配器，明确列为 iOS 阻塞项 |
| **AppLovin** | `applovin-adapter:13.6.3.0`（当前 Example 已解析） | `PAGMAppLovinAdapter` (`13.6.3.0`) | 精确匹配当前 `AppLovinSDK 13.6.3` |
| **ironSource** | `ironsource-adapter:9.6.0.0` | `PAGMIronSourceAdapter` (`8.6.1.0.1` 等候选，Phase 1 锁定) | Android 必须 `Request(activity)` |
| **InMobi** | `inmobi-adapter:11.5.1.0` | `PAGMInMobiAdapter` (`10.8.0.1` 等候选，Phase 1 锁定) | — |
| **DT Exchange** | `dtexchange-adapter:8.5.1.0` | `PAGMDTExchangeAdapter` (`8.3.6.0` 等候选，Phase 1 锁定) | Android 必须 `Request(activity)` |
| **Bigo** | `bigo-adapter:6.1.0.0` | `PAGMBigoAdapter` (`4.6.0.3` 等候选，Phase 1 锁定) | — |

---

### Phase 2：Core 兼容扩展（`packages/flutter_ad_core`）

#### [MODIFY] models.dart & engine.dart
- **`packages/flutter_ad_core/lib/models.dart`**：
  - `AdSource` 新增 `static const AdSource pangle = AdSource('pangle');`。
  - `AdLoadResult<TAd extends Object>` 新增可选字段 `final double? estimatedRevenue;`（默认 `null`，向后兼容现有 `Admob`/`Max`/`TopOn`）。
- **`packages/flutter_ad_core/lib/engine.dart`**：
  - `AdLoaderService._waterfallLoad` 在发送 `AdEventType.loadSucceeded` 时透传 `estimatedRevenue: result.estimatedRevenue` 到 `AdEvent.estimatedRevenue`（`estimated_revenue` 字段），不改变现有 `weight` 瀑布流、全屏互斥、冷却及旧平台行为。

---

### Phase 3：`packages/flutter_ad_pangle` 插件与 Dart 适配层

#### [NEW] 包配置与 Dart 核心（`packages/flutter_ad_pangle/`）
- `pubspec.yaml`：版本 `0.2.1`、`sdk: ^3.10.0`、`flutter: ">=3.24.0"`、`publish_to: 'none'`，依赖 `flutter_ad_core: { path: ../flutter_ad_core }`，注册 iOS/Android `FlutterAdPanglePlugin`。
- `lib/flutter_ad_pangle.dart`（导出 `flutter_ad_core` 公共接口）：
  - **`PanglePlatform`**：
    ```dart
    PanglePlatform({
      required String appId,
      bool logEnabled = false,
      PanglePrivacyConfig? privacy,
    })
    ```
  - **初始化状态机**：等待 SDK 完成回调；失败保留错误码和错误信息并允许重试；成功后重复调用复用状态；隐私配置可选由宿主传入并在初始化前应用（不写死强制同意）；单活实例守卫防止多实例抢占事件流。
  - **请求隔离与通信**：`MethodChannel('flutter_ad_pangle/methods')` + `EventChannel('flutter_ad_pangle/events')`。每次 `load` 生成唯一 `adHandle`（关联原生请求、广告对象与事件），绝不以 `slotId` 单独定位；支持 `isReady`、`show`、`dispose`、`showDebugger()`。
  - **价值与收入统一换算（仅在 Dart 层换算一次）**：
    - 原生层回传原始 `revenue`、币种与网络字段；Dart 层统一计算 `revenue * 1_000_000`（如 `0.003 -> 3000`）。
    - 保留有效 `0` 值；缺失、负数、`NaN`、`Infinity` 不伪造为 `0`，收入或币种无效时不发送 `income` 事件。
    - 加载成功保存预测价到 `AdLoadResult.estimatedRevenue`（仅源自 `winEcpm`，**不以 `getShowEcpm` 回填加载价**，也不用 `cpm` 替代单次收入）；展示收入由 `adDidReturnRevenue` / `onAdReturnRevenue` 独立驱动 `AdPaidCallback.valueMicros`。每个事件优先使用该 SDK 回调中解析出的 `network`，事件回调缺失时回退到同一 `adHandle` 最近一次已知网络。
  - **生命周期与兜底策略**：
    - 超时、取消或销毁后的晚到广告立即释放；重复展示、关闭、收入、奖励事件幂等去重。
    - 仅在 SDK 明确触发激励成功回调时发送 `AdRewardedCallback`（关闭/播完不替代发奖）。
    - 展示关闭后立即释放全屏展示锁，同时在原生与 Dart 保留同一展示上下文 **30 秒**用于归因迟到收入，到期或平台销毁时立即清理，旧回调不串扰下次展示。
    - 本期不额外开启 SDK 独立预加载、`customLocalConfig`、流量分组或自动重试，避免与 Core 调度重复（预留 `PAGMUserInfoForSegment` 扩展位）。

#### [NEW] iOS 原生实现（Swift + 轻量 ObjC 桥接，`packages/flutter_ad_pangle/ios/`）
- **`flutter_ad_pangle.podspec`**：`ios >= 15.0`、`static_framework = true`、仅依赖 `Flutter` 与 `'Ads-Global-M', '8.5.6.2'`；配置 `-ObjC` 与 `CLANG_ALLOW_NON_MODULAR_INCLUDES_IN_FRAMEWORK_MODULES = YES`。
- **Swift 插件主体（`Classes/FlutterAdPanglePlugin.swift`）+ 轻量 Objective-C `+PAGMediation` 桥接文件（`Classes/PAGMediationBridge.h/.m`，仅用于向 Swift 暴露 `PAGAdSDK` 分类头文件与协议调度，保持主体为 Swift）**：
  - 导入 `7.8.7.0+` 要求的 `+PAGMediation.h` 分类头（`PAGSdk+PAGMediation.h`、`PAGConfig+PAGMediationSetting.h`、`PAGRequest+PAGMediation.h`、`PAGLAppOpenAd+PAGMediation.h`、`PAGLInterstitialAd+PAGMediation.h`、`PAGRewardedAd+PAGMediation.h`）。
  - 初始化使用 `PAGSdk.start(withMediationConfig: config)`（不使用已下线的 `config.isMediation` 与已废弃的 `appLogoImage`）。
  - 广告对象按 `adHandle` 管理：`PAGLAppOpenAd`、`PAGLInterstitialAd`、`PAGRewardedAd`；主线程检查 `isReady` 与有效 `UIViewController` 后展示。
  - 加载成功读取 `getPAGRevenuePaid()?.getWinEcpm()?.revenue`；展示回调实现 `adDidShow:`、`adDidClick:`、`adDidDismiss:`、`adDidShowFail:error:`、`adDidReturnRevenue:info:`（不并发重复读 SDK 收益）及激励回调。
  - 调试入口通过 `NSClassFromString("PAGMVisualDebug")` 动态反射调用，未启用 `MTestSuite` 时返回明确的不可用结果。

#### [NEW] Android 原生实现（Kotlin，`packages/flutter_ad_pangle/android/`）
- **`build.gradle` & `consumer-rules.pro`**：
  - 依赖 `implementation("com.pangle.global:pag-sdk-m:8.5.6.0")`（不捆绑 `test-suite` 与三方适配器）。
  - `consumer-rules.pro` 加入官方 `-keep class com.bytedance.sdk.** { *; }`。
- **`FlutterAdPanglePlugin.kt`**（`FlutterPlugin` + `ActivityAware`，严格处理 Activity 解绑、重建与引擎销毁）：
  - 初始化：`PAGMConfig.Builder` + `PAGMSdk.init(applicationContext, config, PAGMInitCallback)`（不使用已废弃 `appIcon`）。
  - **强制传 `Activity` 构造请求**：`PAGAppOpenRequest(activity)`（超时期与 Core 一致且满足官方 `>= 3000ms` 建议）、`PAGInterstitialRequest(activity)`、`PAGRewardedRequest(activity)`。
  - 主线程检查 `isReady()` 与有效 `Activity` 后调用 `show(activity)`。
  - 加载成功读取 `ad.winEcpm?.getRevenue()` 与 `adnName`；交互回调监听 `onAdShowed`、`onAdClicked`、`onAdDismissed`、`onAdShowFailed`、`onAdReturnRevenue(PAGAdEcpmInfo)`、`onUserEarnedReward` / `onUserEarnedRewardFail`。
  - 调试入口由宿主 Debug 源集或反射安全调用单参数 **`PAGMTestSuite.launchTestSuite(context)`**（匹配 `test-suite:0.2.22` AAR 唯一公开签名），未安装时返回明确不可用状态。

---

### Phase 4：Example 集成与接入文档

#### [MODIFY] `example/`
- `example/pubspec.yaml`：接入 `flutter_ad_pangle`。
- `example/lib/platform_test_config.dart`、`integration_templates.dart`、`main.dart`：
  - 支持 `--dart-define=AD_PLATFORM=pangle`，读取 `PANGLE_APP_ID`、`PANGLE_OPEN_SLOT_ID`、`PANGLE_INTERSTITIAL_SLOT_ID`、`PANGLE_REWARDED_SLOT_ID`。
  - 界面展示开屏、插屏、激励的加载/展示操作、初始化状态、预测价值（`estimated_revenue`）、实际收入（`income`）、币种、填充网络及可选调试面板按钮；冷启动预留至少 5 秒加载窗口。
- `example/android/`：
  - 只配置 Phase 1 锁定的实际依赖需要的 Maven 仓库、目标第三方适配器（精确 `exclude module = "pag-sdk"`）、网络权限、ProGuard 规则与 `res/raw/keep.xml` 资源保活白名单。
  - `test-suite:0.2.22` 与 `PAGMTestSuite.launchTestSuite(context)` 调试桥接仅置于 `debug` 源集，Release 产物完全排除。
- `example/ios/`：
  - `Podfile` 配置 `bytedance/pangle-ios-specs` 源与 `Ads-Global-M 8.5.6.2`，通过显式环境变量开关（如 `ENABLE_PANGLE_TEST_SUITE=1`）控制 `MTestSuite` subspec 引入；按 Phase 1 锁定版本接入兼容适配器并记录任何前置阻塞项；检查 `-ObjC`、`Info.plist` 与 `SKAdNetworkItems`。

#### [NEW] docs/PANGLE_INTEGRATION.md & [MODIFY] README.md / CHANGELOG.md
- 新建 `/Users/ai3/Documents/flutter_ad_plugin/docs/PANGLE_INTEGRATION.md` 并更新 `README.md`、`CHANGELOG.md`：
  - 记录官方文档复核日期、双端锁定版本矩阵（11 个广告源、10 个第三方适配器）、Moloco 门槛（`8470` / `8266`）、Android `Request(activity)` 与 `exclude pag-sdk` 规则、价值/收入换算（`revenue * 10^6`）、调试开关与 Release 重跑 `pod install` 剥离流程、非美国 IP/SIM 测试限制、阻塞项与已验证范围，清理旧计划的过时结论。

---

## Verification Plan

### Automated Tests
1. **单元测试与静态分析**：
   - 版本边界检查：Android `8.2.6.5` 拒绝 Moloco 配置、`8.2.6.6` 通过；iOS `< 8.4.7.0` 拒绝 Moloco 配置。
   - 金额换算：`0.003 -> 3000.0`，有效 `0` 保留，缺失/负数/`NaN`/`Infinity` 不伪造 0；预测价与实际收入分离。
   - 全生命周期：3 种格式加载成功/失败/超时/取消与晚到释放、同位并发请求隔离、Activity 重建、展示失败、重复关闭/奖励去重、关闭后 30 秒迟到收入归因及到期清理。
   - 执行 Core 与全部既有平台包回归测试：
     ```bash
     cd /Users/ai3/Documents/flutter_ad_plugin/packages/flutter_ad_core && flutter analyze && flutter test
     cd /Users/ai3/Documents/flutter_ad_plugin/packages/flutter_ad_pangle && flutter analyze && flutter test
     cd /Users/ai3/Documents/flutter_ad_plugin/packages/flutter_ad_admob && flutter test
     cd /Users/ai3/Documents/flutter_ad_plugin/packages/flutter_ad_max && flutter test
     cd /Users/ai3/Documents/flutter_ad_plugin/packages/flutter_ad_topon && flutter test
     cd /Users/ai3/Documents/flutter_ad_plugin/example && flutter analyze
     ```

### Build & Artifact Verification
1. **Android Debug / Release 构建与产物检查**（验证依赖图无重复 `pag-sdk`、启用 ProGuard 与资源压缩、`releaseRuntimeClasspath` 及 Release APK 不包含 `test-suite`）：
   ```bash
   cd /Users/ai3/Documents/flutter_ad_plugin/example/android && ./gradlew app:dependencies --configuration releaseRuntimeClasspath
   cd /Users/ai3/Documents/flutter_ad_plugin/example && flutter build apk --debug --dart-define=AD_PLATFORM=pangle --dart-define=PANGLE_APP_ID=test --dart-define=PANGLE_OPEN_SLOT_ID=1 --dart-define=PANGLE_INTERSTITIAL_SLOT_ID=2 --dart-define=PANGLE_REWARDED_SLOT_ID=3
   cd /Users/ai3/Documents/flutter_ad_plugin/example && flutter build apk --release --dart-define=AD_PLATFORM=pangle --dart-define=PANGLE_APP_ID=test --dart-define=PANGLE_OPEN_SLOT_ID=1 --dart-define=PANGLE_INTERSTITIAL_SLOT_ID=2 --dart-define=PANGLE_REWARDED_SLOT_ID=3
   ```
2. **iOS Debug 联调与 Release 严格剥离构建流程**（CocoaPods 默认将依赖打入全部配置，不可不重装 Pod 直接切 Release）：
   - **Step A（开启调试套件验证 Debug）**：
     ```bash
     cd /Users/ai3/Documents/flutter_ad_plugin/example/ios && ENABLE_PANGLE_TEST_SUITE=1 pod install
     cd /Users/ai3/Documents/flutter_ad_plugin/example && flutter build ios --no-codesign --debug --dart-define=AD_PLATFORM=pangle --dart-define=PANGLE_APP_ID=test --dart-define=PANGLE_OPEN_SLOT_ID=1 --dart-define=PANGLE_INTERSTITIAL_SLOT_ID=2 --dart-define=PANGLE_REWARDED_SLOT_ID=3
     ```
   - **Step B（显式关闭调试开关 → 重跑 `pod install` → Release 构建 → 检查二进制与资源）**：
     ```bash
     cd /Users/ai3/Documents/flutter_ad_plugin/example/ios && pod install
     cd /Users/ai3/Documents/flutter_ad_plugin/example && flutter build ios --no-codesign --release --dart-define=AD_PLATFORM=pangle --dart-define=PANGLE_APP_ID=test --dart-define=PANGLE_OPEN_SLOT_ID=1 --dart-define=PANGLE_INTERSTITIAL_SLOT_ID=2 --dart-define=PANGLE_REWARDED_SLOT_ID=3
     # 检查 Release .app 二进制与资源包确认不包含 PAGMTestSuite.framework / PAGMTestSuite.bundle / PAGMVisualDebug 符号
     ```

### Manual Verification (真机验收 — 分层如实汇报)
1. 在非美国 IP（日韩/东南亚/新加坡）真机环境执行：
   - 3 种格式完成加载、展示、关闭与激励发奖。
   - 通过调试工具逐个检查所配置广告源的 SDK/Adapter 识别状态，并按各源实际支持格式定向测试真实填充与收益回调。
   - 分别报告「依赖解析」「编译构建」「SDK 初始化」「后台配置」「真实填充」「收益回调」结果，绝不用编译通过或调试面板识别替代真实填充验收；阻塞项未闭环前不标为完整支持。

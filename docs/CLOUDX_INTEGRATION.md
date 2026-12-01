# CloudX 接入指南（`flutter_ad_cloudx`）

> **文档复核日期**：`2026-12-01`
> **官方依据**：CloudX Flutter 文档 `https://docs.cloudx.io/en/flutter/integration.md`（以及 `ad-formats/interstitial.md`、`ad-formats/rewarded.md`、`ios/apple-attribution.md`）
> **SDK 基线**：`cloudx_flutter 3.13.0`（iOS `CloudXCore 3.13.0` / Android `io.cloudx:sdk 4.13.0`）

---

## 1. 支持范围与未纳入格式

| 项目 | 状态 | 说明 |
|---|---|---|
| `interstitial`（插屏/插页） | 已实现 | `CloudXFullscreenAdapter(type: AdType.interstitial)` |
| `rewarded`（激励） | 已实现 | `CloudXFullscreenAdapter(type: AdType.rewarded)`；仅 `onAdReceivedReward` 触发发奖 |
| `open` / `rewarded_interstitial` / `native` / `double_native` / `banner` / `mrec` | 未纳入 | `CloudXPlatform.inlineAdapters` 为空，`bannerWidget()` / `nativeWidget()` 返回 `null`；这些格式不注册 adapter |
| 平台 | iOS / Android | `cloudx_flutter` 只支持 iOS/Android |

本包把 CloudX 接入 `flutter_ad_core` 的加载、缓存、瀑布流、全屏互斥、冷却和事件归因链路。业务配置、页面布局、原生网络 adapter 与埋点平台仍由宿主负责。

---

## 2. 双端锁定版本

| 项目 | 版本 |
|---|---|
| `flutter_ad_cloudx` | `0.2.2` |
| `cloudx_flutter` | `^3.13.0`（已核验 `3.13.0`） |
| iOS `CloudXCore` | `3.13.0`（`cloudx_flutter` 声明 `~> 3.13.0`；Example 显式 pin `3.13.0`） |
| Android `io.cloudx:sdk` | `4.13.0`（由 `cloudx_flutter` 带入） |
| Dart / Flutter | Dart `>=2.17.1 <4.0.0`；Flutter `>=3.0.0`（本仓库要求 `^3.10.0` / Flutter `>=3.24.0`） |
| Android 构建 | `compileSdk 36`、`minSdk 23`、Kotlin ≥ 2.1（Example 使用 2.2.20） |
| iOS 构建 | iOS 13.0+、Xcode 16.0+、Swift 6.0+；Flutter 3.47 的应用通常使用 `platform :ios, '15.0'` |

> CloudX 网络 adapter 会提高各自的 `minSdk` / `compileSdk` / Kotlin / iOS / Xcode 门槛，以各 adapter 官方页面为准。

---

## 3. 宿主工程配置

### 3.1 依赖

```yaml
dependencies:
  flutter_ad_cloudx:
    path: packages/flutter_ad_cloudx
```

`flutter_ad_cloudx` 自动依赖 `cloudx_flutter`，因此不需要在宿主重复声明核心 SDK。

### 3.2 iOS

`cloudx_flutter` 的 podspec 自动引入 `CloudXCore`。宿主只需：

1. 在 `ios/Runner/Info.plist` 添加 CloudX 归因 ID（Apple attribution）：

```xml
<key>AdNetworkIdentifiers</key>
<array>
    <string>38qq9uy75s.adattributionkit</string>
</array>
<key>SKAdNetworkItems</key>
<array>
    <dict>
        <key>SKAdNetworkIdentifier</key>
        <string>38qq9uy75s.adattributionkit</string>
    </dict>
</array>
```

若 `SKAdNetworkItems` 已存在，只追加条目，不要覆盖其他网络的 ID。

2. 按需在 `ios/Podfile` 的 `target 'Runner' do` 内添加网络 adapter，然后 `pod install`。

### 3.3 Android

`cloudx_flutter` 自动引入 `io.cloudx:sdk:4.13.0`。宿主只需按需添加网络 adapter：

```kotlin
dependencies {
    implementation("io.cloudx:adapter-meta:6.22.0.2")
    implementation("io.cloudx:adapter-inmobi:11.5.1.0")
    implementation("io.cloudx:adapter-mintegral:17.1.91.0")
    // ...
}
```

部分 adapter 需要额外 Maven 仓库（参见 CloudX 官方 Flutter 集成页与各 adapter 页面）：

- Mintegral：`https://dl-maven-android.mintegral.com/repository/mbridge_android_sdk_oversea`
- Verve：`https://verve.jfrog.io/artifactory/verve-gradle-release`
- Pangle：`https://artifact.bytedance.com/repository/pangle`
- TaurusX：`https://artifact.taurusx.com/artifactory/taurusx-sdk/`

Google 系 adapter 还需要 `com.google.android.gms.ads.APPLICATION_ID`（或 `AD_MANAGER_APP`），并且 `adapter-googlewaterfall` 与 `adapter-admob` 只能二选一。

### 3.4 网络 adapter 与现有聚合平台的冲突

CloudX 的 adapter 与 Pangle/AdMob/MAX/TopOn 的 adapter 通常绑定同一批第三方网络 SDK。**每个网络只能解析一个 SDK 版本**：

- Android：检查 `./gradlew :app:dependencies --configuration debugRuntimeClasspath`。
- iOS：CocoaPods 会直接报版本冲突。

已知高风险组合：

| 网络 | CloudX adapter（3.13.0 基线） | 与现有聚合的常见冲突 |
|---|---|---|
| Pangle | iOS `CloudXPangleAdapter ~> 8.3.0.9.0` / Android `adapter-pangle:8.4.0.5.0` | 与 `Ads-Global-M 8.5.6.2`（`flutter_ad_pangle`）的 PAGAdSDK 版本不同，不能直接共存 |
| Moloco | iOS `~> 4.13.0.0` / Android `4.13.0.2` | 与 Pangle adapter 的 `PAGMMolocoAdapter 4.12.0.0` 冲突（iOS 精确 pin） |
| Unity Ads | iOS `~> 4.21.0.0` / Android `4.21.0.2` | 与 Pangle adapter 的 `PAGMUnityAdapter 4.20.1.0` 冲突（iOS 精确 pin） |
| Digital Turbine | iOS `~> 8.5.1.0` / Android `8.5.0.0` | 与 Pangle adapter 的 DT 8.5.0.0 冲突（iOS 精确 pin） |
| Google | iOS `CloudXGoogleWaterfallAdapter ~> 13.11.0.0` / Android `adapter-googlewaterfall:25.5.0.0` | `google_mobile_ads ^9.2.0` 也精确 pin `Google-Mobile-Ads-SDK`；只有两边 pin 到同一版本时才能共存，需逐项核对 podspec |
| Vungle / InMobi / Mintegral / BIGO | 见官方版本表 | 与 Pangle adapter 的底层网络 SDK 版本接近或相同；仍以 CocoaPods/Gradle 实际解析结果为准 |

> 原则：先确定 CloudX Dashboard 中为应用启用了哪些网络，只安装这些 adapter；与现有聚合共存时，优先对齐同一网络 SDK 的版本，无法对齐时不要强行共存。Example 本轮只接入 CloudX 核心，不捆绑网络 adapter。

### 3.5 初始化与隐私

```dart
final cloudx = CloudXPlatform(
  appKey: 'YOUR_CLOUDX_APP_KEY',
  logEnabled: true,
  // 全字段可空；null 表示不覆盖 SDK 默认/CMP 读取结果
  privacy: const CloudXPrivacyConfig(
    hasUserConsent: null,
    doNotSell: null,
  ),
);

final adPlugin = AdPlugin(
  config: adConfig,
  platforms: [cloudx],
  onEvent: (event) => analytics.report(event),
);
await adPlugin.init();
```

- `CloudXPlatform.init()` 负责调用 `CloudX.initialize`，宿主不要再自行调用。
- CloudX 会读取 CMP 写入的 `IABTCF_TCString` / `IABGPP_GppString` / `IABUSPrivacy_String`；没有 CMP 时可用 `CloudXPrivacyConfig` 覆盖。
- 进程内只允许一个 `CloudXPlatform`：interstitial/rewarded listener 是 CloudX 的进程级静态状态，多实例会互相覆盖。宿主若直接使用 `cloudx_flutter`，不要覆盖 interstitial/rewarded listener（banner/MREC 可独立使用）。

### 3.6 调试

```dart
if (await cloudx.showDebugger()) {
  // Mediation Debugger 已打开
}
```

需要先完成 `init()`；用于检查已安装 adapter、配置、隐私状态与广告单元。

---

## 4. JSON 配置示例

```dart
final adConfig = <String, dynamic>{
  'ad_cd': 0,
  'load_timeout': 7,
  'rewarded_load_timeout': 20,
  'common_placements': ['behavior'],
  'high_value_placement': 'level_h',
  'behavior': [
    {
      'source': 'cloudx',
      'weight': 1,
      'type': 'interstitial',
      'ad_id': 'CLOUDX_INTERSTITIAL_UNIT',
    },
  ],
  'level_h': [
    {
      'source': 'cloudx',
      'weight': 1,
      'type': 'rewarded',
      'ad_id': 'CLOUDX_REWARDED_UNIT',
    },
  ],
};
```

使用约束：

- **同一 CloudX ad unit ID 只用于一个业务 placement**。CloudX 回调只携带 `adUnitId`，没有请求/实例 ID；同 unit 的并发加载或已有未消费句柄会返回失败，Core 可以继续尝试其他候选。
- 每个 unit 同时只允许一个加载；如需多个缓存槽位，请配置多个不同的 ad unit ID（`ids` / `id2...`）。
- Flutter 超时仅结束本次等待，原生请求仍占用该 unit 直到产生加载终态。配置仍有效且 Core 接收迟到结果时回填缓存，取消后收到的广告直接清理。
- 关闭后 Core 会立即补载，适配器按 CloudX 官方生命周期在 `onAdHidden` 中先 `destroyInterstitial/destroyRewarded`，再允许下一次加载。

---

## 5. 价值、收入与事件口径

SDK 的展示 placement 会附加逐次展示标记用于关联回调。Core 事件继续使用业务 placement。复用同一 unit 后，缺少标记或标记不匹配的展示回调会被忽略，避免串到下一轮。上线前需用双端真机确认 CloudX 回传标记的行为。

| 项目 | 口径 |
|---|---|
| 加载预测价值 | `CloudXAd.revenue`（USD/次展示，iOS SDK 头文件已确认，Android 待真机核对）→ `AdLoadResult.estimatedRevenue = revenue * 1_000_000` |
| 展示收入 | `onAdRevenuePaid(ad)` → `AdPaidCallback.valueMicros = ad.revenue * 1_000_000`，`currency = 'USD'` |
| SDK 回传 0 | SDK 可能把缺失金额映射为 0，Flutter 层无法区分真零和缺失 |
| 非法值 | `null` / 负数 / `NaN` / `Infinity` 不产生 income，不填 0 |
| 网络 | 优先使用事件 `ad.networkName`；缺失时回退加载时 network |
| 发奖 | 仅 `onAdReceivedReward(ad, reward)` 触发 `AdRewardedCallback`；`onAdHidden` 不发奖 |
| 奖励字段 | `CloudXReward.amount` / `CloudXReward.label` |
| 去重 | `showed` / `paid` / `rewarded` / `dismissed` / `showFailed` 每句柄一次；`clicked` 可多次 |
| 迟到收益 | 关闭后保留句柄 30s（`lateRevenueRetention`）用于路由迟到 `onAdRevenuePaid`；原生 unit 在 `onAdHidden` 销毁。回调若仍到达，按 SDK 回传的展示标记关联旧句柄，补载不会提前结束保留窗口 |
| 展示看门狗 | `displayWatchdog` 默认 10s；show 后无 displayed/displayFailed 时以 `cloudx_show_timeout` 失败并释放。displayed 后如果 SDK 漏发 hidden，由宿主确认原生广告界面已经退出后调用 `CloudXPlatform.recoverDismissedShow()` 完成关闭和补载 |
| 广告过期重载 | 支持 `onExpiredAdReloaded`：更新已缓存句柄的 network/estimatedRevenue；不会额外发 `loadSucceeded` |

事件映射：

| CloudX 回调 | Core 事件 |
|---|---|
| `onAdLoaded` | `AdEventType.loadSucceeded`（含 `estimatedRevenue`） |
| `onAdLoadFailed` | 加载失败（`AdLoadResult.failure`） |
| `onAdDisplayed` | `showSuccess`（`AdShowedCallback`） |
| `onAdClicked` | `clicked` |
| `onAdRevenuePaid` | `income` |
| `onAdReceivedReward` | `reward` |
| `onAdHidden` | `close` + show Future 成功 |
| `onAdDisplayFailed` | `showFail` + show Future 失败 |

---

## 6. 已知错误码

| 代码 | 含义 | 处理建议 |
|---|---|---|
| `302 NO_FILL` | 无填充 | 下一轮瀑布流/稍后重试，不要紧循环 |
| `303 loadNotAllowedWhileShowing` | 该格式全屏广告仍在展示时发起加载 | 关闭后再补载；Core 已在 `onAdHidden` 后补载 |
| `305 / 306` | 同 unit 并发加载被拒绝（Android 305 / iOS 305 或 306） | 保证每个 unit 单加载；适配器已 fail-fast |
| `401 adAlreadyShowing` | 重复 show | 全屏互斥由 Core 保证；不要并发 show |
| `403 adNotFound` | 无该 unit 实例（未加载或已销毁） | 重新 load |
| `404 displayHostUnavailable` | 无可用 Activity/ViewController | 检查前后台/引擎挂载时机 |
| `616 adapterAdExpired` | 广告过期后展示 | 重新 load（或启用过期自动重载） |

---

## 7. 联调与验收边界

### 7.1 已核验（实施记录见 `docs/CLOUDX_IMPLEMENTATION_PLAN.md` 第 12 节）

- `flutter_ad_cloudx` 静态分析与 18 个单元/集成测试；
- Core 回归测试 14 个用例；
- Example Android debug / release（R8）与 iOS debug / release 构建；
- iOS `pod install` 引入 `CloudXCore 3.13.0`。

### 7.2 需宿主/真机完成

- CloudX Dashboard 创建应用、广告单元与 app key；
- 按启用的网络添加 adapter 并解决与现有聚合的 SDK 版本冲突；
- 真机验证真实填充、展示、关闭、发奖与 `onAdRevenuePaid`；
- CMP/隐私字符串在广告加载前写入，并同时覆盖 CloudX 与现有聚合。

> 构建通过、初始化成功或 Mediation Debugger 能打开，都不能替代真实填充/收益验收。

import 'dart:io';

import 'package:flutter_ad_admob/flutter_ad_admob.dart'
    show AdmobConsentDebugGeography;

enum AdTestPlatform { admob, max, topon, pangle, cloudx }

class PlatformTestConfig {
  const PlatformTestConfig({
    required this.platform,
    required this.source,
    this.openId = '',
    this.interstitialId = '',
    this.rewardedId = '',
    this.rewardedInterstitialId = '',
    this.nativeId = '',
    this.nativeVideoId = '',
    this.bannerId = '',
    this.sdkKey = '',
    this.appId = '',
    this.appKey = '',
    this.debugKey = '',
    this.testDeviceAdvertisingIds = const [],
  });

  final AdTestPlatform platform;
  final String source;
  final String openId;
  final String interstitialId;
  final String rewardedId;
  final String rewardedInterstitialId;
  final String nativeId;
  final String nativeVideoId;
  final String bannerId;
  final String sdkKey;
  final String appId;
  final String appKey;
  final String debugKey;
  final List<String> testDeviceAdvertisingIds;

  String get displayName => switch (platform) {
    AdTestPlatform.admob => 'AdMob',
    AdTestPlatform.max => 'AppLovin MAX',
    AdTestPlatform.topon => 'TopOn',
    AdTestPlatform.pangle => 'Pangle',
    AdTestPlatform.cloudx => 'CloudX',
  };

  List<String> get missingDebuggerValues => switch (platform) {
    AdTestPlatform.admob => [],
    AdTestPlatform.max => _missing([('MAX_SDK_KEY', sdkKey)]),
    AdTestPlatform.topon => _missing([
      ('TOPON_APP_ID', appId),
      ('TOPON_APP_KEY', appKey),
      ('TOPON_DEBUG_KEY', debugKey),
    ]),
    AdTestPlatform.pangle => _missing([('PANGLE_APP_ID', appId)]),
    AdTestPlatform.cloudx => [],
  };

  List<String> get missingTestValues => switch (platform) {
    AdTestPlatform.max => _missing([
      ('MAX_SDK_KEY', sdkKey),
      ('MAX_OPEN_SLOT_ID', openId),
      ('MAX_INTERSTITIAL_SLOT_ID', interstitialId),
      ('MAX_REWARDED_SLOT_ID', rewardedId),
      ('MAX_BANNER_SLOT_ID', bannerId),
      ('MAX_NATIVE_SLOT_ID', nativeId),
    ]),
    AdTestPlatform.pangle => _missing([
      ('PANGLE_APP_ID', appId),
      ('PANGLE_OPEN_SLOT_ID', openId),
      ('PANGLE_INTERSTITIAL_SLOT_ID', interstitialId),
      ('PANGLE_REWARDED_SLOT_ID', rewardedId),
    ]),
    AdTestPlatform.topon => _missing([
      ('TOPON_APP_ID', appId),
      ('TOPON_APP_KEY', appKey),
      ('TOPON_OPEN_SLOT_ID', openId),
      ('TOPON_INTERSTITIAL_SLOT_ID', interstitialId),
      ('TOPON_REWARDED_SLOT_ID', rewardedId),
      ('TOPON_BANNER_SLOT_ID', bannerId),
      ('TOPON_NATIVE_SLOT_ID', nativeId),
    ]),
    _ => [],
  };

  static List<String> _missing(List<(String, String)> values) {
    return [
      for (final (name, value) in values)
        if (value.trim().isEmpty) name,
    ];
  }
}

PlatformTestConfig platformTestConfig(AdTestPlatform platform) {
  return switch (platform) {
    AdTestPlatform.admob => _admobConfig,
    AdTestPlatform.max => _maxConfig,
    AdTestPlatform.topon => _toponConfig,
    AdTestPlatform.pangle => _pangleConfig,
    AdTestPlatform.cloudx => _cloudxConfig,
  };
}

PlatformTestConfig get _admobConfig {
  final ids = _AdMobTestIds.current;
  return PlatformTestConfig(
    platform: AdTestPlatform.admob,
    source: 'admob',
    openId: ids.open,
    interstitialId: ids.interstitial,
    rewardedId: ids.rewarded,
    rewardedInterstitialId: ids.rewardedInterstitial,
    nativeId: ids.native,
    nativeVideoId: ids.nativeVideo,
    bannerId: ids.banner,
    testDeviceAdvertisingIds: _admobTestDeviceIds,
  );
}

PlatformTestConfig get _maxConfig {
  return PlatformTestConfig(
    platform: AdTestPlatform.max,
    source: 'max',
    sdkKey: const String.fromEnvironment('MAX_SDK_KEY'),
    openId: const String.fromEnvironment('MAX_OPEN_SLOT_ID'),
    interstitialId: const String.fromEnvironment('MAX_INTERSTITIAL_SLOT_ID'),
    rewardedId: const String.fromEnvironment('MAX_REWARDED_SLOT_ID'),
    bannerId: const String.fromEnvironment('MAX_BANNER_SLOT_ID'),
    nativeId: const String.fromEnvironment('MAX_NATIVE_SLOT_ID'),
    testDeviceAdvertisingIds: _maxTestDeviceIds,
  );
}

// Official TopOn Flutter Demo, with separate app and placements per OS.
// https://github.com/toponteam/TPN-Flutter-Demo/blob/main/lib/configuration_sdk.dart
PlatformTestConfig get _toponConfig => _hasCustomTopOnConfig
    ? _customTopOnConfig
    : (Platform.isAndroid ? _toponAndroidConfig : _toponIosConfig);

const _hasCustomTopOnConfig =
    bool.hasEnvironment('TOPON_APP_ID') ||
    bool.hasEnvironment('TOPON_APP_KEY') ||
    bool.hasEnvironment('TOPON_DEBUG_KEY') ||
    bool.hasEnvironment('TOPON_OPEN_SLOT_ID') ||
    bool.hasEnvironment('TOPON_INTERSTITIAL_SLOT_ID') ||
    bool.hasEnvironment('TOPON_REWARDED_SLOT_ID') ||
    bool.hasEnvironment('TOPON_BANNER_SLOT_ID') ||
    bool.hasEnvironment('TOPON_NATIVE_SLOT_ID');

const _customTopOnConfig = PlatformTestConfig(
  platform: AdTestPlatform.topon,
  source: 'topon',
  appId: String.fromEnvironment('TOPON_APP_ID'),
  appKey: String.fromEnvironment('TOPON_APP_KEY'),
  debugKey: String.fromEnvironment('TOPON_DEBUG_KEY'),
  openId: String.fromEnvironment('TOPON_OPEN_SLOT_ID'),
  interstitialId: String.fromEnvironment('TOPON_INTERSTITIAL_SLOT_ID'),
  rewardedId: String.fromEnvironment('TOPON_REWARDED_SLOT_ID'),
  bannerId: String.fromEnvironment('TOPON_BANNER_SLOT_ID'),
  nativeId: String.fromEnvironment('TOPON_NATIVE_SLOT_ID'),
);

const _toponIosConfig = PlatformTestConfig(
  platform: AdTestPlatform.topon,
  source: 'topon',
  appId: 'a5b0e8491845b3',
  appKey: '7eae0567827cfe2b22874061763f30c9',
  debugKey: '99117a5bf26ca7a1923b3fed8e5371d3ab68c25c',
  openId: 'b5c22f0e5cc7a0',
  interstitialId: 'b5bacad26a752a',
  rewardedId: 'b5b72b21184aa8',
  bannerId: 'b5bacaccb61c29',
  nativeId: 'b5bacac5f73476',
);

const _toponAndroidConfig = PlatformTestConfig(
  platform: AdTestPlatform.topon,
  source: 'topon',
  appId: 'a62b013be01931',
  appKey: 'c3d0d2a9a9d451b07e62b509659f7c97',
  debugKey: 'aa3d1b3dffe65c68551105fd1abd666781bbc3e6',
  openId: 'b62b0272f8762f',
  interstitialId: 'b62b028b61c800',
  rewardedId: 'b62ecb800e1f84',
  bannerId: 'b62b01a36e4572',
  nativeId: 'b6305efb12d408',
);

// Keep the public demo IDs together. Custom credentials must supply the
// matching App ID and all three slots.
const _hasCustomPangleConfig =
    bool.hasEnvironment('PANGLE_APP_ID') ||
    bool.hasEnvironment('PANGLE_OPEN_SLOT_ID') ||
    bool.hasEnvironment('PANGLE_INTERSTITIAL_SLOT_ID') ||
    bool.hasEnvironment('PANGLE_REWARDED_SLOT_ID');

// https://www.pangleglobal.com/integration/How-to-Test-Pangle-Ads-with-Ad-ID
// Vertical waterfall slots for requests without a server bidding payload.
const _pangleRewardedId = String.fromEnvironment(
  'PANGLE_REWARDED_SLOT_ID',
  defaultValue: _hasCustomPangleConfig ? '' : '980088192',
);

const _pangleConfig = PlatformTestConfig(
  platform: AdTestPlatform.pangle,
  source: 'pangle',
  appId: String.fromEnvironment(
    'PANGLE_APP_ID',
    defaultValue: _hasCustomPangleConfig ? '' : '8025677',
  ),
  openId: String.fromEnvironment(
    'PANGLE_OPEN_SLOT_ID',
    defaultValue: _hasCustomPangleConfig ? '' : '890000078',
  ),
  interstitialId: String.fromEnvironment(
    'PANGLE_INTERSTITIAL_SLOT_ID',
    defaultValue: _hasCustomPangleConfig ? '' : '980088188',
  ),
  rewardedId: _pangleRewardedId,
);

// Public CloudX Flutter sample. These IDs are paired with io.cloudx.sample.
// https://github.com/cloudx-io/cloudx-flutter-public/blob/main/lib/cloudx/demo_config.dart
PlatformTestConfig get _cloudxConfig =>
    Platform.isAndroid ? _cloudxAndroidConfig : _cloudxIosConfig;

const _cloudxAndroidConfig = PlatformTestConfig(
  platform: AdTestPlatform.cloudx,
  source: 'cloudx',
  appKey: '0qE4q2MoJzoOkFQQKAtkt',
  interstitialId: 'PwIOPhOD0KMCB_aqz8c89',
);

const _cloudxIosConfig = PlatformTestConfig(
  platform: AdTestPlatform.cloudx,
  source: 'cloudx',
  appKey: 'CmuKsWum6hx3yZK5SY_V_',
  interstitialId: '9SizbPM3Dctz71WM2BKpi',
);

final _admobTestDeviceIds = _parseTestDeviceIds(
  const String.fromEnvironment('ADMOB_TEST_DEVICE_IDS'),
);
final _umpTestDeviceIdsRaw = _parseTestDeviceIds(
  const String.fromEnvironment('UMP_TEST_DEVICE_IDS'),
);
final _maxTestDeviceIds = _parseTestDeviceIds(
  const String.fromEnvironment('MAX_TEST_DEVICE_ADVERTISING_IDS'),
);

/// UMP 调试地理区域（通过 `--dart-define=UMP_DEBUG_GEOGRAPHY=eea` 开启欧盟模拟）。
AdmobConsentDebugGeography? get umpDebugGeography {
  const raw = String.fromEnvironment('UMP_DEBUG_GEOGRAPHY');
  return switch (raw.trim().toLowerCase()) {
    'eea' => AdmobConsentDebugGeography.eea,
    'regulated_us_state' || 'us' => AdmobConsentDebugGeography.regulatedUsState,
    'other' => AdmobConsentDebugGeography.other,
    'disabled' => AdmobConsentDebugGeography.disabled,
    _ => null,
  };
}

/// UMP 调试设备哈希 ID 列表（未单独配置时复用 `ADMOB_TEST_DEVICE_IDS`）。
List<String> get umpTestDeviceIds => _umpTestDeviceIdsRaw.isNotEmpty
    ? _umpTestDeviceIdsRaw
    : _admobTestDeviceIds;

List<String> _parseTestDeviceIds(String value) => List.unmodifiable(
  value.split(',').map((id) => id.trim()).where((id) => id.isNotEmpty),
);

class _AdMobTestIds {
  const _AdMobTestIds({
    required this.open,
    required this.interstitial,
    required this.rewarded,
    required this.rewardedInterstitial,
    required this.native,
    required this.nativeVideo,
    required this.banner,
  });

  final String open;
  final String interstitial;
  final String rewarded;
  final String rewardedInterstitial;
  final String native;
  final String nativeVideo;
  final String banner;

  static _AdMobTestIds get current {
    return Platform.isAndroid ? android : ios;
  }

  static const android = _AdMobTestIds(
    open: 'ca-app-pub-3940256099942544/9257395921',
    interstitial: 'ca-app-pub-3940256099942544/1033173712',
    rewarded: 'ca-app-pub-3940256099942544/5224354917',
    rewardedInterstitial: 'ca-app-pub-3940256099942544/5354046379',
    native: 'ca-app-pub-3940256099942544/2247696110',
    nativeVideo: 'ca-app-pub-3940256099942544/1044960115',
    banner: 'ca-app-pub-3940256099942544/6300978111',
  );

  static const ios = _AdMobTestIds(
    open: 'ca-app-pub-3940256099942544/5575463023',
    interstitial: 'ca-app-pub-3940256099942544/4411468910',
    rewarded: 'ca-app-pub-3940256099942544/1712485313',
    rewardedInterstitial: 'ca-app-pub-3940256099942544/6978759866',
    native: 'ca-app-pub-3940256099942544/3986624511',
    nativeVideo: 'ca-app-pub-3940256099942544/2521693316',
    banner: 'ca-app-pub-3940256099942544/2934735716',
  );
}

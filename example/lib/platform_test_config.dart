import 'dart:io';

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
    AdTestPlatform.cloudx => _missing([('CLOUDX_APP_KEY', appKey)]),
  };

  List<String> get missingTestValues => switch (platform) {
    AdTestPlatform.pangle => _missing([
      ('PANGLE_APP_ID', appId),
      ('PANGLE_OPEN_SLOT_ID', openId),
      ('PANGLE_INTERSTITIAL_SLOT_ID', interstitialId),
      ('PANGLE_REWARDED_SLOT_ID', rewardedId),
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
    testDeviceAdvertisingIds: _maxTestDeviceIds,
  );
}

const _toponConfig = PlatformTestConfig(
  platform: AdTestPlatform.topon,
  source: 'topon',
  appId: String.fromEnvironment('TOPON_APP_ID'),
  appKey: String.fromEnvironment('TOPON_APP_KEY'),
  debugKey: String.fromEnvironment('TOPON_DEBUG_KEY'),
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

const _cloudxConfig = PlatformTestConfig(
  platform: AdTestPlatform.cloudx,
  source: 'cloudx',
  appKey: String.fromEnvironment('CLOUDX_APP_KEY'),
);

final _admobTestDeviceIds = _parseTestDeviceIds(
  const String.fromEnvironment('ADMOB_TEST_DEVICE_IDS'),
);
final _maxTestDeviceIds = _parseTestDeviceIds(
  const String.fromEnvironment('MAX_TEST_DEVICE_ADVERTISING_IDS'),
);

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

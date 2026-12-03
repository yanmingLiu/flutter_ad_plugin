import 'platform_test_config.dart';

Map<String, dynamic> get localAdConfig => businessAdConfig();

Map<String, dynamic> businessAdConfig({
  bool includeMax = true,
  bool includeTopon = true,
  bool includePangle = true,
  bool includeCloudx = true,
}) {
  final admob = platformTestConfig(AdTestPlatform.admob);
  final max = platformTestConfig(AdTestPlatform.max);
  final topon = platformTestConfig(AdTestPlatform.topon);
  final pangle = platformTestConfig(AdTestPlatform.pangle);
  final cloudx = platformTestConfig(AdTestPlatform.cloudx);

  final hasMax = includeMax && max.missingTestValues.isEmpty;
  final hasTopon = includeTopon && topon.missingTestValues.isEmpty;
  final hasPangle = includePangle && pangle.missingTestValues.isEmpty;
  final hasCloudx = includeCloudx && cloudx.missingTestValues.isEmpty;

  return {
    'ad_cd': 10,
    'load_timeout': 7,
    'rewarded_load_timeout': 20,
    'common_placements': ['behavior', 'behavior2'],
    'high_value_placement': 'level_h',
    'open': [
      if (hasPangle) _unit(pangle, 'open', pangle.openId, 6),
      if (hasTopon) _unit(topon, 'open', topon.openId, 5),
      if (hasMax) _unit(max, 'open', max.openId, 4),
      _unit(admob, 'open', admob.openId, 3),
      _unit(admob, 'interstitial', admob.interstitialId, 2),
      _unit(admob, 'native', admob.nativeId, 1),
    ],
    'home': [
      {..._unit(admob, 'native', admob.nativeId, 3), 'template_type': 'medium'},
      if (hasTopon) _unit(topon, 'native', topon.nativeId, 2),
      if (hasMax) _unit(max, 'native', max.nativeId, 1),
    ],
    'behavior': [
      _unit(admob, 'interstitial', admob.interstitialId, 5),
      if (hasPangle) _unit(pangle, 'interstitial', pangle.interstitialId, 4),
      if (hasTopon) _unit(topon, 'interstitial', topon.interstitialId, 3),
      if (hasCloudx) _unit(cloudx, 'interstitial', cloudx.interstitialId, 2),
      if (hasMax) _unit(max, 'interstitial', max.interstitialId, 1),
    ],
    'behavior2': [
      if (hasTopon) _unit(topon, 'interstitial', topon.interstitialId, 2),
      _unit(admob, 'native', admob.nativeId, 1),
    ],
    'level_h': [
      if (hasPangle) _unit(pangle, 'rewarded', pangle.rewardedId, 4),
      if (hasTopon) _unit(topon, 'rewarded', topon.rewardedId, 3),
      if (hasMax) _unit(max, 'rewarded', max.rewardedId, 2),
      _unit(admob, 'rewarded_interstitial', admob.rewardedInterstitialId, 1),
    ],
    'play_middle': [
      if (hasPangle) _unit(pangle, 'interstitial', pangle.interstitialId, 5),
      if (hasTopon) _unit(topon, 'interstitial', topon.interstitialId, 4),
      if (hasCloudx) _unit(cloudx, 'interstitial', cloudx.interstitialId, 3),
      if (hasMax) _unit(max, 'interstitial', max.interstitialId, 2),
      {
        ..._unit(admob, 'double_native', admob.nativeId, 1),
        'ad_id2': admob.nativeVideoId,
      },
    ],
    'bottom_banner': [
      {..._unit(admob, 'banner', admob.bannerId, 3), 'banner_mode': 'global'},
      if (hasTopon) _unit(topon, 'banner', topon.bannerId, 2),
      if (hasMax) _unit(max, 'banner', max.bannerId, 1),
    ],
    'article_inline_banner': [
      {..._unit(admob, 'banner', admob.bannerId, 3), 'banner_mode': 'inline'},
      if (hasTopon) _unit(topon, 'banner', topon.bannerId, 2),
      if (hasMax) _unit(max, 'banner', max.bannerId, 1),
    ],
  };
}

Map<String, dynamic> _unit(
  PlatformTestConfig config,
  String type,
  String id,
  int weight,
) => {'source': config.source, 'weight': weight, 'type': type, 'id': id};

enum TestAdFormat {
  open('开屏'),
  interstitial('插屏'),
  rewarded('激励视频'),
  rewardedInterstitial('激励插屏', 'rewarded_interstitial'),
  native('原生'),
  nativeVideo('原生视频', 'native'),
  banner('横幅');

  const TestAdFormat(this.label, [this.configType]);

  final String label;
  final String? configType;

  bool get isNative => this == native || this == nativeVideo;

  String unitId(PlatformTestConfig config) => switch (this) {
    open => config.openId,
    interstitial => config.interstitialId,
    rewarded => config.rewardedId,
    rewardedInterstitial => config.rewardedInterstitialId,
    native => config.nativeId,
    nativeVideo => config.nativeVideoId,
    banner => config.bannerId,
  };
}

List<TestAdFormat> testFormats(PlatformTestConfig config) =>
    switch (config.platform) {
      AdTestPlatform.admob => TestAdFormat.values,
      AdTestPlatform.pangle => const [
        TestAdFormat.open,
        TestAdFormat.interstitial,
        TestAdFormat.rewarded,
      ],
      AdTestPlatform.topon => const [
        TestAdFormat.open,
        TestAdFormat.interstitial,
        TestAdFormat.rewarded,
        TestAdFormat.banner,
        TestAdFormat.native,
      ],
      AdTestPlatform.cloudx => const [TestAdFormat.interstitial],
      AdTestPlatform.max => const [
        TestAdFormat.open,
        TestAdFormat.interstitial,
        TestAdFormat.rewarded,
        TestAdFormat.banner,
        TestAdFormat.native,
      ],
    };

Map<String, dynamic> singlePlatformAdConfig(PlatformTestConfig config) => {
  'ad_cd': 0,
  'load_timeout': 7,
  'rewarded_load_timeout': 20,
  for (final format in testFormats(config))
    format.name: [
      {
        ..._unit(
          config,
          format.configType ?? format.name,
          format.unitId(config),
          1,
        ),
        if (format == TestAdFormat.banner) 'banner_mode': 'inline',
        if (format.isNative) 'template_type': 'medium',
      },
    ],
};

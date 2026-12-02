import 'platform_test_config.dart';

Map<String, dynamic> get localAdConfig => businessAdConfig();

Map<String, dynamic> businessAdConfig({bool includePangle = true}) {
  final admob = platformTestConfig(AdTestPlatform.admob);
  final pangle = platformTestConfig(AdTestPlatform.pangle);
  final hasPangle = includePangle && pangle.missingTestValues.isEmpty;

  return {
    'ad_cd': 10,
    'load_timeout': 7,
    'rewarded_load_timeout': 20,
    'common_placements': ['behavior', 'behavior2'],
    'high_value_placement': 'level_h',
    'open': [
      if (hasPangle) _unit(pangle, 'open', pangle.openId, 4),
      _unit(admob, 'open', admob.openId, 3),
      _unit(admob, 'interstitial', admob.interstitialId, 2),
      _unit(admob, 'native', admob.nativeId, 1),
    ],
    'home': [
      {..._unit(admob, 'native', admob.nativeId, 1), 'template_type': 'medium'},
    ],
    'behavior': [
      _unit(admob, 'interstitial', admob.interstitialId, 2),
      if (hasPangle) _unit(pangle, 'interstitial', pangle.interstitialId, 1),
    ],
    'behavior2': [_unit(admob, 'native', admob.nativeId, 1)],
    'level_h': [
      if (hasPangle) _unit(pangle, 'rewarded', pangle.rewardedId, 2),
      _unit(admob, 'rewarded_interstitial', admob.rewardedInterstitialId, 1),
    ],
    'play_middle': [
      if (hasPangle) _unit(pangle, 'interstitial', pangle.interstitialId, 3),
      _unit(admob, 'interstitial', admob.interstitialId, 2),
      {
        ..._unit(admob, 'double_native', admob.nativeId, 1),
        'ad_id2': admob.nativeVideoId,
      },
    ],
    'bottom_banner': [
      {..._unit(admob, 'banner', admob.bannerId, 1), 'banner_mode': 'global'},
    ],
    'article_inline_banner': [
      {..._unit(admob, 'banner', admob.bannerId, 1), 'banner_mode': 'inline'},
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
      AdTestPlatform.max => const [],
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

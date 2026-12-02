part of '../flutter_ad_topon.dart';

/// Fullscreen options read from [AdUnitConfig.options].
class TopOnFullscreenOptions {
  const TopOnFullscreenOptions({required this.extraMap, this.sceneId});

  final Map<String, Object> extraMap;
  final String? sceneId;

  factory TopOnFullscreenOptions.fromUnit(AdUnitConfig unit) {
    return TopOnFullscreenOptions(
      sceneId: unit.options['sceneID'] as String?,
      extraMap: topOnExtraMap(unit.options),
    );
  }
}

/// Banner options read from [AdUnitConfig.options].
class TopOnBannerOptions {
  const TopOnBannerOptions({
    required this.extraMap,
    required this.size,
    this.sceneId,
  });

  final Map<String, Object> extraMap;
  final Map<String, Object> size;
  final String? sceneId;

  factory TopOnBannerOptions.fromUnit(AdUnitConfig unit) {
    final options = unit.options;
    final extraMap = topOnExtraMap(options);
    final sizeKey = ATCommon.getAdSizeKey();
    final size = Map<String, Object>.from(
      extraMap[sizeKey] as Map? ??
          ATBannerManager.createLoadBannerAdSize(320, 50),
    );
    extraMap[sizeKey] = size;

    return TopOnBannerOptions(
      sceneId: options['sceneID'] as String?,
      extraMap: extraMap,
      size: size,
    );
  }
}

/// Native options read from [AdUnitConfig.options].
class TopOnNativeOptions {
  const TopOnNativeOptions({
    required this.extraMap,
    required this.isAdaptiveHeight,
    this.sceneId,
  });

  final Map<String, Object> extraMap;
  final bool isAdaptiveHeight;
  final String? sceneId;

  factory TopOnNativeOptions.fromUnit(AdUnitConfig unit) {
    final options = unit.options;
    final extraMap = topOnExtraMap(options)
      ..[ATCommon.isNativeShow()] = false
      ..putIfAbsent(
        ATCommon.getAdSizeKey(),
        () => ATNativeManager.createNativeSubViewAttribute(300, 250),
      );

    return TopOnNativeOptions(
      sceneId: options['sceneID'] as String?,
      isAdaptiveHeight: extraMap[ATNativeManager.isAdaptiveHeight()] == true,
      extraMap: extraMap,
    );
  }
}

/// Copies the SDK's load parameters from [AdUnitConfig.options].
Map<String, Object> topOnExtraMap(Map<String, Object?> options) {
  final extraMap = options['extraMap'] as Map?;
  return Map<String, Object>.from(extraMap ?? const {});
}

import 'package:flutter_ad_core/flutter_ad_core.dart';
import 'package:secmtp_sdk/at_index.dart';

/// 从 [AdUnitConfig.options] 读取的 TopOn 全屏广告参数。
class TopOnFullscreenOptions {
  /// 创建全屏参数。
  const TopOnFullscreenOptions({required this.extraMap, this.sceneId});

  /// 透传给 TopOn 原生 SDK 的扩展参数映射。
  final Map<String, Object> extraMap;

  /// TopOn 场景 ID。
  final String? sceneId;

  /// 从广告单元配置解析全屏参数。
  factory TopOnFullscreenOptions.fromUnit(AdUnitConfig unit) {
    return TopOnFullscreenOptions(
      sceneId: unit.options['sceneID'] as String?,
      extraMap: topOnExtraMap(unit.options),
    );
  }
}

/// 从 [AdUnitConfig.options] 读取的 TopOn 横幅广告参数。
class TopOnBannerOptions {
  /// 创建横幅参数。
  const TopOnBannerOptions({
    required this.extraMap,
    required this.size,
    this.sceneId,
  });

  /// 透传给 SDK 的加载参数。
  final Map<String, Object> extraMap;

  /// 横幅宽高配置。
  final Map<String, Object> size;

  /// 场景 ID。
  final String? sceneId;

  /// 从广告单元配置解析横幅参数，缺省尺寸为 `320x50`。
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

/// 从 [AdUnitConfig.options] 读取的 TopOn 原生信息流参数。
class TopOnNativeOptions {
  /// 创建原生参数。
  const TopOnNativeOptions({
    required this.extraMap,
    required this.isAdaptiveHeight,
    this.sceneId,
  });

  /// 透传给 SDK 的加载参数。
  final Map<String, Object> extraMap;

  /// 是否自适应原生模板高度。
  final bool isAdaptiveHeight;

  /// 场景 ID。
  final String? sceneId;

  /// 从广告单元配置解析原生参数，缺省渲染宽高为 `300x250`。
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

/// 提取 [AdUnitConfig.options] 中的 `extraMap` 加载参数。
Map<String, Object> topOnExtraMap(Map<String, Object?> options) {
  final extraMap = options['extraMap'] as Map?;
  return Map<String, Object>.from(extraMap ?? const {});
}

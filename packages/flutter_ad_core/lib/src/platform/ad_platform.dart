import 'package:flutter/widgets.dart';

import '../models/ad_identifiers.dart';
import 'ad_adapter.dart';

/// 适配器注册表，按 `(source, type)` 索引全屏与内嵌适配器实例。
class AdAdapterRegistry {
  final Map<String, FullscreenAdAdapter> _fullscreenAdapters = {};
  final Map<String, InlineAdAdapter> _inlineAdapters = {};

  /// 创建适配器注册表。
  AdAdapterRegistry({
    Iterable<FullscreenAdAdapter> fullscreenAdapters = const [],
    Iterable<InlineAdAdapter> inlineAdapters = const [],
  }) {
    for (final adapter in fullscreenAdapters) {
      _fullscreenAdapters[_key(adapter.source, adapter.type)] = adapter;
    }
    for (final adapter in inlineAdapters) {
      _inlineAdapters[_key(adapter.source, adapter.type)] = adapter;
    }
  }

  String _key(AdSource source, AdType type) => '${source.name}_${type.name}';

  /// 获取全屏适配器；未注册时抛出 [StateError]。
  FullscreenAdAdapter getFullscreen(AdSource source, AdType type) {
    final adapter = tryGetFullscreen(source, type);
    if (adapter == null) {
      throw StateError(
        'No fullscreen adapter registered for '
        'source=${source.name}, type=${type.name}',
      );
    }
    return adapter;
  }

  /// 尝试获取全屏适配器。
  FullscreenAdAdapter? tryGetFullscreen(AdSource source, AdType type) =>
      _fullscreenAdapters[_key(source, type)];

  /// 获取内嵌适配器；未注册时抛出 [StateError]。
  InlineAdAdapter getInline(AdSource source, AdType type) {
    final adapter = tryGetInline(source, type);
    if (adapter == null) {
      throw StateError(
        'No inline adapter registered for source=${source.name}, '
        'type=${type.name}',
      );
    }
    return adapter;
  }

  /// 尝试获取内嵌适配器。
  InlineAdAdapter? tryGetInline(AdSource source, AdType type) =>
      _inlineAdapters[_key(source, type)];

  /// 尝试按来源与形式查找适配器（优先匹配全屏适配器，再匹配内嵌适配器）。
  AdAdapter? tryGet(AdSource source, AdType type) =>
      tryGetFullscreen(source, type) ?? tryGetInline(source, type);

  /// 获取任意适配器；未注册时抛出 [StateError]。
  AdAdapter get(AdSource source, AdType type) {
    final adapter = tryGet(source, type);
    if (adapter == null) {
      throw StateError(
        'No adapter registered for source=${source.name}, type=${type.name}',
      );
    }
    return adapter;
  }

  /// 在所属适配器仍注册时尽力释放广告对象，防止销毁期间迟到回调抛异常。
  void dispose(AdSource source, AdType type, Object ad) {
    tryGet(source, type)?.dispose(ad);
  }
}

/// 单个广告平台的装配单元抽象。
///
/// 职责边界：
/// - 核心层负责广告位选择、缓存、超时、冷却策略与跨平台埋点上报；
/// - 各平台分包仅实现一个 [AdPlatform]，负责 SDK 初始化、全局监听分发、
///   句柄生命周期与内嵌组件渲染，宿主直接向 `AdPlugin` 注册平台即可。
abstract class AdPlatform {
  /// 当前平台提供的广告来源标识（如 [AdSource.max]）。
  AdSource get source;

  /// 初始化原生广告 SDK 与平台级事件监听器。
  Future<void> init();

  /// 该平台提供的全屏适配器列表。
  List<FullscreenAdAdapter> get fullscreenAdapters;

  /// 该平台提供的内嵌适配器列表。
  List<InlineAdAdapter> get inlineAdapters;

  /// 若 [ad] 归属当前平台，返回其 Banner 渲染组件，否则返回 `null`。
  Widget? bannerWidget(Object ad) => null;

  /// 若 [ad] 归属当前平台，返回其 Native 渲染组件，否则返回 `null`。
  Widget? nativeWidget(Object ad, {double height = 280, bool expand = false}) =>
      null;

  /// 释放平台级监听器与已分配资源。
  void dispose() {}
}

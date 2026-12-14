import 'dart:async';

import 'package:flutter/widgets.dart';

import 'engine/ad_cache_service.dart';
import 'engine/ad_display_guard.dart';
import 'engine/ad_event_mapper.dart';
import 'engine/ad_loader_service.dart';
import 'engine/ad_presenter.dart';
import 'models/ad_config.dart';
import 'models/ad_events.dart';
import 'models/ad_identifiers.dart';
import 'models/ad_results.dart';
import 'platform/ad_platform.dart';
import 'platform/app_logger.dart';

/// 广告编排插件的统一门面。
///
/// 宿主只需提供广告 JSON 配置、已启用的平台实例及可选事件回调；所有适配器注册、
/// 缓存管理、频次防护及归因上报细节均封装在本类内部。
class AdPlugin {
  /// 创建 [AdPlugin] 实例；[platforms] 不能为空。
  AdPlugin({
    required Map<String, dynamic> config,
    required List<AdPlatform> platforms,
    Future<Map<String, dynamic>> Function()? configLoader,
    void Function(AdEvent event)? onEvent,
    void Function(AdNotReadyEvent event)? onAdNotReady,
    bool verboseLogging = false,
  }) : _config = Map<String, dynamic>.unmodifiable(config),
       _configLoader = configLoader,
       _platforms = List<AdPlatform>.unmodifiable(platforms),
       _onEvent = onEvent,
       _onAdNotReady = onAdNotReady,
       _verboseLogging = verboseLogging {
    if (platforms.isEmpty) {
      throw ArgumentError.value(
        platforms,
        'platforms',
        'At least one platform is required',
      );
    }
  }

  final Map<String, dynamic> _config;
  final Future<Map<String, dynamic>> Function()? _configLoader;
  final List<AdPlatform> _platforms;
  final void Function(AdEvent event)? _onEvent;
  final void Function(AdNotReadyEvent event)? _onAdNotReady;
  final bool _verboseLogging;

  late final AdAdapterRegistry _adapterRegistry;
  late final AdCacheService _cache;
  late final AdDisplayGuard _guard;
  late final AdLoaderService _loader;
  late final AdPresenter _presenter;
  late final _MapConfigRepository _configRepository;

  bool _engineCreated = false;
  final _platformInitializations = <AdSource, Future<void>>{};
  bool _initialized = false;
  bool _disposed = false;
  Future<void>? _initializing;

  /// 插件是否已完成初始化。
  bool get isInitialized => _initialized;

  final Map<AdSource, AdInitializationStatus> _initializationStatuses = {};

  /// 查询指定聚合平台的初始化状态快照；未注册的平台（含 `null`）返回 `null`。
  AdInitializationStatus? initializationStatus(AdSource? source) {
    if (!_platforms.any((platform) => platform.source == source)) {
      return null;
    }
    return _initializationStatuses[source] ??
        const AdInitializationStatus(state: AdInitializationState.notStarted);
  }

  /// 所有已注册平台初始化状态的不可变快照。
  Map<AdSource, AdInitializationStatus> get initializationStatuses =>
      Map.unmodifiable({
        for (final platform in _platforms)
          platform.source: initializationStatus(platform.source)!,
      });

  /// 动态更新运行时广告配置。
  ///
  /// 默认清空库存。指定保留的全屏位在新配置仍启用时优先消费已有库存，
  /// 即使广告单元已变更。旧配置的在途请求不会回填。
  Future<void> updateConfig(
    Map<String, dynamic> config, {
    Set<PlacementType> retainFullscreen = const {},
  }) async {
    _assertInitialized();
    final next = _configRepository.updateConfig(config);
    _loader.invalidateConfiguration();
    final retained = retainFullscreen
        .where(
          (p) =>
              next.hasPlacement(p) &&
              _loader.fullscreenUnits(next, p).isNotEmpty,
        )
        .toSet();
    for (final slot in _cache.drainExcept(retained)) {
      _adapterRegistry.dispose(slot.source, slot.type, slot.ad);
    }
  }

  /// 并行初始化各注册平台 SDK 和广告配置，准备核心编排引擎（并发重入时共享同一 Future）。
  Future<void> init() async {
    if (_initialized) return;
    if (_disposed) {
      throw StateError('AdPlugin has been disposed and cannot be reused.');
    }
    final pending = _initializing;
    if (pending != null) return pending;
    final future = _initialize();
    _initializing = future;
    try {
      await future;
    } finally {
      if (identical(_initializing, future)) _initializing = null;
    }
  }

  Future<void> _initialize() async {
    if (!_engineCreated) _createEngine();
    await Future.wait<void>([
      for (final platform in _platforms)
        _platformInitializations[platform.source] = _initializePlatform(
          platform,
        ),
      _configRepository.getConfig(),
    ]);
    if (!_disposed) _initialized = true;
  }

  void _createEngine() {
    final logger = AppLogger(verboseEnabled: _verboseLogging);
    final adapters = AdAdapterRegistry(
      fullscreenAdapters: [
        for (final platform in _platforms) ...platform.fullscreenAdapters,
      ],
      inlineAdapters: [
        for (final platform in _platforms) ...platform.inlineAdapters,
      ],
    );
    final cache = AdCacheService();
    final guard = AdDisplayGuard();
    final eventMapper = AdEventMapper();
    final reporter = _CallbackEventReporter(_onEvent);
    final configRepository = _MapConfigRepository(_config, _configLoader);
    final loader = AdLoaderService(
      configRepository: configRepository,
      adapterRegistry: adapters,
      cache: cache,
      eventMapper: eventMapper,
      reporter: reporter,
      logger: logger,
      isSourceReady: (source) =>
          initializationStatus(source)?.isSuccess ?? false,
    );
    final presenter = AdPresenter(
      configRepository: configRepository,
      adapterRegistry: adapters,
      cache: cache,
      guard: guard,
      eventMapper: eventMapper,
      reporter: reporter,
      loader: loader,
      logger: logger,
    );

    _adapterRegistry = adapters;
    _cache = cache;
    _guard = guard;
    _loader = loader;
    _presenter = presenter;
    _configRepository = configRepository;
    _engineCreated = true;
  }

  Future<void> _initializePlatform(AdPlatform platform) async {
    _initializationStatuses[platform.source] = const AdInitializationStatus(
      state: AdInitializationState.initializing,
    );
    try {
      await platform.init();
      _initializationStatuses[platform.source] = const AdInitializationStatus(
        state: AdInitializationState.succeeded,
      );
    } catch (error) {
      _initializationStatuses[platform.source] = AdInitializationStatus(
        state: AdInitializationState.failed,
        error: error,
      );
      rethrow;
    }
  }

  /// 释放所有监听器、取消在途加载并清理已缓存的广告资源。
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    if (_engineCreated) _loader.dispose();
    final pending = _initializing;
    if (pending != null) {
      try {
        await pending;
      } catch (_) {
        // 初始化失败时依然继续执行平台清理。
      }
    }
    if (_engineCreated) {
      for (final slot in _cache.drainAll()) {
        _adapterRegistry.dispose(slot.source, slot.type, slot.ad);
      }
      _guard.resetForTesting();
      _initialized = false;
    }
    _disposePlatforms();
  }

  /// 在 [init] 启动后等待开屏候选平台，并使用就绪平台加载开屏库存。
  Future<bool> preloadOpen({
    required String eventName,
    required Duration timeout,
  }) async {
    if (!_engineCreated || _disposed || timeout <= Duration.zero) return false;
    final watch = Stopwatch()..start();
    return _preloadOpen(
      eventName,
      watch,
      timeout,
    ).timeout(timeout, onTimeout: () => false);
  }

  Future<bool> _preloadOpen(
    String eventName,
    Stopwatch watch,
    Duration timeout,
  ) async {
    final placement = PlacementType('open');
    final config = await _configRepository.getConfig();
    final sources = _loader
        .fullscreenUnits(config, placement, requireAdapter: true)
        .map((unit) => unit.source)
        .toSet();
    final remaining = {
      for (final source in sources)
        if (_platformInitializations[source] case final Future<void> future)
          source: future.then((_) => source, onError: (Object _) => source),
    };
    while (!_disposed && watch.elapsed < timeout && remaining.isNotEmpty) {
      final settled = remaining.keys
          .where(
            (source) =>
                initializationStatus(source)?.state !=
                AdInitializationState.initializing,
          )
          .toList();
      if (settled.isEmpty) {
        await Future.any(remaining.values);
        continue;
      }
      for (final source in settled) {
        unawaited(remaining.remove(source));
      }
      if (settled.any((source) => initializationStatus(source)!.isSuccess) &&
          await _loader.preloadPlacement(
            placement,
            eventName: eventName,
            stopAfterFirst: true,
          )) {
        return watch.elapsed < timeout;
      }
    }
    return false;
  }

  /// 展示初始化期间已进入缓存的开屏广告。
  Future<AdShowResult> showCachedOpen({
    BuildContext? context,
    required String eventName,
    Map<String, dynamic>? extras,
  }) {
    final placement = PlacementType('open');
    if (!_engineCreated || _disposed || _cache.countFor(placement) == 0) {
      return Future.value(
        AdShowResult.failure(
          requestedPlacement: placement,
          errorReason: 'no_cache',
        ),
      );
    }
    return _presenter.show(
      placement,
      context: context,
      eventName: eventName,
      extras: extras,
    );
  }

  /// 预加载指定全屏广告位对应的库存。
  Future<bool> preload(Object placement, {required String eventName}) {
    _assertInitialized();
    return _loader.preload(_placement(placement), eventName: eventName);
  }

  /// 批量预加载多个广告位。
  Future<void> preloadPlacements(
    Iterable<Object> placements, {
    required String eventName,
  }) {
    _assertInitialized();
    return _loader.preloadPlacements(
      placements.map(_placement),
      eventName: eventName,
    );
  }

  /// 展示一条全屏广告。
  Future<AdShowResult> show(
    Object placement, {
    BuildContext? context,
    required String eventName,
    Map<String, dynamic>? extras,
    int closePassThroughPercent = 0,
  }) {
    _assertInitialized();
    return _presenter.show(
      _placement(placement),
      context: context,
      eventName: eventName,
      extras: extras,
      closePassThroughPercent: closePassThroughPercent,
      onAdNotReady: _onAdNotReady,
    );
  }

  /// 协同两个公共全屏库存位连续最多展示两条广告。
  Future<AdSequenceShowResult> showSequence(
    Object placement, {
    BuildContext? context,
    required String eventName,
    Map<String, dynamic>? extras,
    int closePassThroughPercent = 0,
  }) {
    _assertInitialized();
    return _presenter.showSequence(
      _placement(placement),
      context: context,
      eventName: eventName,
      extras: extras,
      closePassThroughPercent: closePassThroughPercent,
      onAdNotReady: _onAdNotReady,
    );
  }

  /// 加载指定原生信息流广告位。
  Future<bool> loadNative(
    Object placement, {
    required String eventName,
    String? cacheId,
  }) {
    _assertInitialized();
    return _loader.preloadNative(
      _placement(placement),
      eventName: eventName,
      cacheId: cacheId,
    );
  }

  /// 取出一条已缓存的原生广告实例。
  Object? getNativeAd(
    Object placement, {
    String? cacheId,
    required String eventName,
    Map<String, dynamic>? extras,
  }) {
    _assertInitialized();
    return _presenter.getNativeAd(
      _placement(placement),
      cacheId: cacheId,
      eventName: eventName,
      extras: extras,
    );
  }

  /// 取出多条已缓存的原生广告实例。
  List<Object> getNativeAds(
    Object placement, {
    int count = 2,
    String? cacheId,
    required String eventName,
    Map<String, dynamic>? extras,
  }) {
    _assertInitialized();
    return _presenter.getNativeAds(
      _placement(placement),
      count: count,
      cacheId: cacheId,
      eventName: eventName,
      extras: extras,
    );
  }

  /// 加载横幅广告位。
  Future<bool> loadBanner(Object placement, {required String eventName}) {
    _assertInitialized();
    return _loader.preloadBanner(_placement(placement), eventName: eventName);
  }

  /// 取出一条已缓存的横幅广告实例。
  Object? getBannerAd(
    Object placement, {
    required String eventName,
    Map<String, dynamic>? extras,
  }) {
    _assertInitialized();
    return _presenter.getBannerAd(
      _placement(placement),
      eventName: eventName,
      extras: extras,
    );
  }

  /// 取出多条已缓存的横幅广告实例。
  List<Object> getBannerAds(
    Object placement, {
    int count = 2,
    required String eventName,
    Map<String, dynamic>? extras,
  }) {
    _assertInitialized();
    return _presenter.getBannerAds(
      _placement(placement),
      count: count,
      eventName: eventName,
      extras: extras,
    );
  }

  /// 渲染横幅广告组件；若无对应归属平台返回空占位组件。
  Widget bannerWidget(Object ad) {
    _assertInitialized();
    for (final platform in _platforms) {
      final widget = platform.bannerWidget(ad);
      if (widget != null) return widget;
    }
    return const SizedBox.shrink();
  }

  /// 渲染原生广告组件；若无对应归属平台返回空占位组件。
  Widget nativeWidget(Object ad, {double height = 280, bool expand = false}) {
    _assertInitialized();
    for (final platform in _platforms) {
      final widget = platform.nativeWidget(ad, height: height, expand: expand);
      if (widget != null) return widget;
    }
    return const SizedBox.shrink();
  }

  /// 销毁并移除指定横幅广告位缓存。
  void disposeBannerAd(Object placement) {
    _assertInitialized();
    _presenter.disposeBannerAd(_placement(placement));
  }

  /// 销毁并移除指定原生广告位缓存。
  void disposeNativeAd(Object placement, {String? cacheId}) {
    _assertInitialized();
    _presenter.disposeNativeAd(_placement(placement), cacheId: cacheId);
  }

  void _disposePlatforms() {
    for (final platform in _platforms) {
      platform.dispose();
    }
  }

  void _assertInitialized() {
    if (!_initialized) {
      throw StateError('AdPlugin not initialized. Call init() first.');
    }
  }
}

PlacementType _placement(Object value) =>
    value is PlacementType ? value : PlacementType(value.toString());

class _CallbackEventReporter implements AdEventReporter {
  const _CallbackEventReporter(this._onEvent);

  final void Function(AdEvent event)? _onEvent;

  @override
  Future<void> report(AdEvent event) async {
    _onEvent?.call(event);
  }
}

class _MapConfigRepository implements AdConfigRepository {
  _MapConfigRepository(this._fallback, this._loader);

  final Map<String, dynamic> _fallback;
  final Future<Map<String, dynamic>> Function()? _loader;
  AdConfig? _cached;
  Map<String, dynamic>? _override;
  Future<AdConfig>? _loading;

  @override
  Future<AdConfig> getConfig() {
    final cached = _cached;
    if (cached != null) return Future<AdConfig>.value(cached);
    final pending = _loading;
    if (pending != null) return pending;
    final future = _loadConfig();
    _loading = future;
    return future.whenComplete(() {
      if (identical(_loading, future)) _loading = null;
    });
  }

  Future<AdConfig> _loadConfig() async {
    final override = _override;
    if (override != null) {
      return _cached ??= AdConfigParser().parse(override);
    }
    final loaded = _loader == null ? _fallback : await _loader();
    final json = loaded.isEmpty ? _fallback : loaded;
    return _cached ??= AdConfigParser().parse(json);
  }

  AdConfig updateConfig(Map<String, dynamic> config) {
    final next = Map<String, dynamic>.unmodifiable(config);
    final parsed = AdConfigParser().parse(next);
    _override = next;
    _cached = parsed;
    return parsed;
  }
}

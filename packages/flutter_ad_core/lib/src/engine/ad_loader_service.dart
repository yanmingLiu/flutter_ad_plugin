import 'dart:async';

import '../models/ad_config.dart';
import '../models/ad_events.dart';
import '../models/ad_identifiers.dart';
import '../models/ad_results.dart';
import '../platform/ad_adapter.dart';
import '../platform/ad_platform.dart';
import '../platform/app_logger.dart';
import '../platform/cancellation_token.dart';
import 'ad_cache_service.dart';
import 'ad_event_mapper.dart';

/// 广告加载编排服务：负责预加载去重、按权重瀑布流加载、迟到广告回填及回调转换。
class AdLoaderService {
  final AdConfigRepository _configRepo;
  final AdAdapterRegistry _adapterRegistry;
  final AdCacheService _cache;
  final AdEventMapper _eventMapper;
  final AdEventReporter _reporter;
  final AppLogger _logger;
  final bool Function(AdSource)? _isSourceReady;

  /// 创建加载编排服务。
  AdLoaderService({
    required AdConfigRepository configRepository,
    required AdAdapterRegistry adapterRegistry,
    required AdCacheService cache,
    required AdEventMapper eventMapper,
    required AdEventReporter reporter,
    AppLogger? logger,
    bool Function(AdSource)? isSourceReady,
  }) : _configRepo = configRepository,
       _adapterRegistry = adapterRegistry,
       _cache = cache,
       _eventMapper = eventMapper,
       _reporter = reporter,
       _logger = logger ?? log,
       _isSourceReady = isSourceReady;

  final Map<PlacementType, Future<bool>> _fullscreenLoadingFutures = {};
  final Map<_NativeLoadScope, Future<bool>> _nativeLoadingFutures = {};
  final Map<PlacementType, Future<bool>> _bannerLoadingFutures = {};

  final CancellationToken _cancellationToken = CancellationToken();
  bool _disposed = false;
  int _generation = 0;

  /// 失效当前加载世代，用于动态更新配置后阻止旧加载任务回填缓存。
  void invalidateConfiguration() {
    _generation++;
    _fullscreenLoadingFutures.clear();
    _nativeLoadingFutures.clear();
    _bannerLoadingFutures.clear();
  }

  /// 取消在途加载任务并清空去重表。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _cancellationToken.cancel();
    _fullscreenLoadingFutures.clear();
    _nativeLoadingFutures.clear();
    _bannerLoadingFutures.clear();
  }

  /// 预加载指定广告位对应的全屏库存（含高价值位与公共库存位）。
  Future<bool> preload(
    PlacementType placement, {
    required String eventName,
  }) async {
    if (_disposed) return false;
    final generation = _generation;
    final config = await _configRepo.getConfig();
    if (_disposed || generation != _generation) return false;
    final inventoryPlacement = _fullscreenInventoryPlacement(config, placement);
    final targets = <PlacementType>[
      ?config.highValuePlacement,
      inventoryPlacement,
    ].where(config.hasPlacement).toSet();
    if (targets.isEmpty) return false;

    final results = await Future.wait(
      targets.map((target) => preloadPlacement(target, eventName: eventName)),
    );
    return results.any((loaded) => loaded);
  }

  PlacementType _fullscreenInventoryPlacement(
    AdConfig config,
    PlacementType requested,
  ) {
    if (requested.name == 'open' ||
        config.commonPlacements.contains(requested)) {
      return requested;
    }
    return config.commonPlacements.where(config.hasPlacement).firstOrNull ??
        requested;
  }

  /// 预加载单个全屏广告位。
  Future<bool> preloadPlacement(
    PlacementType placement, {
    required String eventName,
    bool stopAfterFirst = false,
  }) async {
    if (_disposed) return false;
    final generation = _generation;
    final config = await _configRepo.getConfig();
    if (_disposed || generation != _generation) return false;
    if (!config.hasPlacement(placement)) return false;

    if (_fullscreenLoadingFutures.containsKey(placement)) {
      return _fullscreenLoadingFutures[placement]!;
    }

    final targetCount = stopAfterFirst
        ? 1
        : config.fullscreenCacheSizeFor(placement);
    if (_cache.countFor(placement) >= targetCount) return true;

    final future = _loadFullscreen(
      placement,
      eventName: eventName,
      stopAfterFirst: stopAfterFirst,
    );
    _fullscreenLoadingFutures[placement] = future;
    try {
      return await future;
    } finally {
      if (identical(_fullscreenLoadingFutures[placement], future)) {
        unawaited(_fullscreenLoadingFutures.remove(placement));
      }
    }
  }

  /// 预加载原生广告。
  Future<bool> preloadNative(
    PlacementType placement, {
    required String eventName,
    String? cacheId,
  }) async {
    if (_disposed) return false;
    final generation = _generation;
    final config = await _configRepo.getConfig();
    if (_disposed || generation != _generation) return false;
    if (!config.hasPlacement(placement)) {
      var loaded = false;
      for (final common in _configuredCommonPlacements(config, placement)) {
        loaded =
            await preloadNative(
              common,
              eventName: eventName,
              cacheId: cacheId,
            ) ||
            loaded;
      }
      return loaded;
    }

    final scope = _NativeLoadScope(placement, cacheId);
    if (_nativeLoadingFutures.containsKey(scope)) {
      return _nativeLoadingFutures[scope]!;
    }

    final targetCount = config.nativeCacheSizeFor(placement);
    if (_cache.countFor(placement, cacheId: cacheId) >= targetCount) {
      return true;
    }

    final future = _loadNative(
      placement,
      eventName: eventName,
      cacheId: cacheId,
    );
    _nativeLoadingFutures[scope] = future;
    try {
      return await future;
    } finally {
      if (identical(_nativeLoadingFutures[scope], future)) {
        unawaited(_nativeLoadingFutures.remove(scope));
      }
    }
  }

  /// 预加载横幅广告。
  Future<bool> preloadBanner(
    PlacementType placement, {
    required String eventName,
  }) async {
    if (_disposed) return false;
    final generation = _generation;
    final config = await _configRepo.getConfig();
    if (_disposed || generation != _generation) return false;
    if (!config.hasPlacement(placement)) return false;

    if (_bannerLoadingFutures.containsKey(placement)) {
      return _bannerLoadingFutures[placement]!;
    }

    final targetCount = config.cacheSizeFor(placement);
    if (_cache.countFor(placement) >= targetCount) return true;

    final future = _loadBanner(placement, eventName: eventName);
    _bannerLoadingFutures[placement] = future;
    try {
      return await future;
    } finally {
      if (identical(_bannerLoadingFutures[placement], future)) {
        unawaited(_bannerLoadingFutures.remove(placement));
      }
    }
  }

  /// 批量按广告位配置自动识别类型并并发预加载。
  Future<void> preloadPlacements(
    Iterable<PlacementType> placements, {
    required String eventName,
  }) async {
    if (_disposed) return;
    final generation = _generation;
    final config = await _configRepo.getConfig();
    if (_disposed || generation != _generation) return;
    final list = placements.toSet();
    final loads = <Future<bool>>[];

    for (final p in list) {
      final policy = config.getPolicy(p);
      final units = config.getUnits(p);

      if (units.any(
        (u) =>
            u.type.isFullscreen ||
            (policy.isFullscreen && u.type == AdType.native),
      )) {
        loads.add(preload(p, eventName: eventName));
      }
      if (units.any(
        (u) =>
            u.type.isNative && (!policy.isFullscreen || u.type.isDoubleNative),
      )) {
        loads.add(preloadNative(p, eventName: eventName));
      }
      if (units.any((u) => u.type.isBanner)) {
        loads.add(preloadBanner(p, eventName: eventName));
      }
    }
    await Future.wait(loads);
  }

  Future<bool> _loadFullscreen(
    PlacementType placement, {
    required String eventName,
    required bool stopAfterFirst,
  }) async {
    return _waterfallLoad(
      placement: placement,
      eventName: eventName,
      isFullscreen: true,
      targetCountFor: (c) =>
          stopAfterFirst ? 1 : c.fullscreenCacheSizeFor(placement),
      unitFilter: (config) {
        return fullscreenUnits(config, placement)
            .where((u) => _isSourceReady?.call(u.source) ?? true)
            .where((u) => !_cache.hasSlotWithKey(placement, u.cacheKey));
      },
      adapterTypeFor: (u) => u.type.isNative ? AdType.native : u.type,
    );
  }

  Iterable<AdUnitConfig> fullscreenUnits(
    AdConfig config,
    PlacementType placement, {
    bool requireAdapter = false,
  }) {
    final policy = config.getPolicy(placement);
    return config
        .getUnits(placement)
        .where((u) => u.isValid)
        .where((u) => policy.supports(u.type))
        .where(
          (u) =>
              u.type.isFullscreen ||
              (policy.isFullscreen && u.type == AdType.native),
        )
        .where(
          (u) =>
              u.type != AdType.native ||
              _adapterRegistry.tryGet(u.source, u.type)
                  is FullscreenAdPresenter,
        )
        .where(
          (u) =>
              !requireAdapter ||
              _adapterRegistry.tryGet(u.source, u.type) != null,
        );
  }

  Future<bool> _loadNative(
    PlacementType placement, {
    required String eventName,
    String? cacheId,
  }) async {
    return _waterfallLoad(
      placement: placement,
      eventName: eventName,
      isFullscreen: false,
      targetCountFor: (c) => c.nativeCacheSizeFor(placement),
      unitFilter: (config) {
        final policy = config.getPolicy(placement);
        return config
            .getUnits(placement)
            .where((u) => u.isValid && policy.supports(u.type))
            .where((u) => !policy.isFullscreen || u.type.isDoubleNative)
            .where((u) => u.type.isNative)
            .where(
              (u) => !_cache.hasSlotWithKey(
                placement,
                u.cacheKey,
                cacheId: cacheId,
              ),
            );
      },
      adapterTypeFor: (_) => AdType.native,
      cacheId: cacheId,
      requireCompleteDoubleNative: true,
    );
  }

  Future<bool> _loadBanner(
    PlacementType placement, {
    required String eventName,
  }) async {
    return _waterfallLoad(
      placement: placement,
      eventName: eventName,
      isFullscreen: false,
      targetCountFor: (c) => c.cacheSizeFor(placement),
      unitFilter: (config) {
        final policy = config.getPolicy(placement);
        return config
            .getUnits(placement)
            .where((u) => u.isValid)
            .where((u) => policy.supports(u.type))
            .where((u) => u.type.isBanner)
            .where((u) => !_cache.hasSlotWithKey(placement, u.cacheKey));
      },
      adapterTypeFor: (_) => AdType.banner,
    );
  }

  /// 按权重降序依次尝试加载过滤后的广告单元，直到满足目标缓存数量或单元耗尽。
  Future<bool> _waterfallLoad({
    required PlacementType placement,
    required String eventName,
    required bool isFullscreen,
    required int Function(AdConfig) targetCountFor,
    required Iterable<AdUnitConfig> Function(AdConfig) unitFilter,
    required AdType Function(AdUnitConfig) adapterTypeFor,
    String? cacheId,
    bool requireCompleteDoubleNative = false,
  }) async {
    final generation = _generation;
    final config = await _configRepo.getConfig();
    if (_disposed || generation != _generation) return false;
    final targetCount = targetCountFor(config);
    final units = unitFilter(config).toList()
      ..sort((a, b) => b.weight.compareTo(a.weight));

    if (units.isEmpty) {
      _logger.v(
        '📥 [preload] exhausted: placement=${placement.name} '
        'reason=no_units event=$eventName',
      );
      return false;
    }

    final requiredDoubleNativeCount = requireCompleteDoubleNative
        ? config
              .getUnits(placement)
              .where(
                (unit) =>
                    unit.isValid &&
                    unit.type.isDoubleNative &&
                    config.getPolicy(placement).supports(unit.type),
              )
              .fold<int>(
                0,
                (count, unit) => unit.poolSize > count ? unit.poolSize : count,
              )
        : 0;
    final atomicNativeLoad = requiredDoubleNativeCount > 0;
    final commitTarget = targetCount < requiredDoubleNativeCount
        ? requiredDoubleNativeCount
        : targetCount;

    _cache.beginLoading(placement, cacheId: cacheId);
    final loadedSlots = <AdSlotLoaded>[];
    List<AdSlotLoaded> currentSlots() => [
      ..._cache.getSlots(placement, cacheId: cacheId),
      if (atomicNativeLoad) ...loadedSlots,
    ];
    Object? lastError;

    final ct = _cancellationToken;

    for (final unit in units) {
      if (ct.isCancelled || generation != _generation) break;

      _reportEvent(
        AdEventType.loadRequested,
        placement,
        unit.type,
        unit.source,
        unit.id,
        eventName: eventName,
      );

      final adapterType = adapterTypeFor(unit);
      final adapter = _adapterRegistry.tryGet(unit.source, adapterType);
      if (adapter == null) {
        lastError = StateError(
          'No adapter registered for source=${unit.source.name}, '
          'type=${adapterType.name}',
        );
        _reportEvent(
          AdEventType.loadFailed,
          placement,
          unit.type,
          unit.source,
          unit.id,
          errorReason: lastError.toString(),
          eventName: eventName,
        );
        continue;
      }

      Future<AdLoadResult<Object>> prepareAd() {
        if (adapter is InlineAdAdapter) {
          return adapter.prepare(
            placement: placement,
            unit: unit,
            timeout: config.loadTimeoutFor(unit),
            eventName: eventName,
            renderAsFullscreen: isFullscreen && unit.type.isNative,
            cancellationToken: ct,
            onCallback: _wrapCallback(placement, unit, eventName),
            onLateAdLoaded: (ad, type, adUnitId) {
              // 双原生需要原子成对提交，迟到单条直接释放避免半套残留。
              if (atomicNativeLoad) {
                _adapterRegistry.dispose(unit.source, type, ad);
                return;
              }
              _handleLateAd(
                generation,
                placement,
                ad,
                type,
                adUnitId,
                unit.cacheKey,
                unit.source,
                targetCount,
                cacheId,
              );
            },
          );
        }
        if (adapter is FullscreenAdAdapter) {
          return adapter.load(
            placement: placement,
            unit: unit,
            timeout: config.loadTimeoutFor(unit),
            eventName: eventName,
            renderAsFullscreen: isFullscreen && unit.type.isNative,
            cancellationToken: ct,
            onCallback: _wrapCallback(placement, unit, eventName),
            onLateAdLoaded: (ad, type, adUnitId) {
              _handleLateAd(
                generation,
                placement,
                ad,
                type,
                adUnitId,
                unit.cacheKey,
                unit.source,
                targetCount,
                cacheId,
              );
            },
          );
        }
        return Future<AdLoadResult<Object>>.value(
          AdLoadResult.failure(
            type: adapterType,
            adUnitId: unit.id,
            error: StateError(
              'Adapter source=${unit.source.name}, type=${adapterType.name} '
              'does not implement a supported lifecycle',
            ),
          ),
        );
      }

      final result = await prepareAd();

      if (_disposed || ct.isCancelled || generation != _generation) {
        if (result.isSuccess) {
          _adapterRegistry.dispose(unit.source, adapterType, result.ad!);
        }
        break;
      }

      if (result.isSuccess) {
        final slot = AdSlotLoaded(
          placement: placement,
          ad: result.ad!,
          source: unit.source,
          type: adapterType,
          adUnitId: unit.id,
          cacheKey: unit.cacheKey,
          loadedAt: DateTime.now(),
        );
        loadedSlots.add(slot);
        if (!atomicNativeLoad) {
          _cache.addSlot(placement, slot, cacheId: cacheId);
        }
        _cache.setAttribution(slot.ad, placement, eventName: eventName);

        _reportEvent(
          AdEventType.loadSucceeded,
          placement,
          unit.type,
          unit.source,
          unit.id,
          eventName: eventName,
          network: result.network,
          estimatedRevenue: result.estimatedRevenue,
        );

        if (ct.isCancelled || generation != _generation) break;
        if (currentSlots().length >= commitTarget) {
          _cache.commitSlots(placement, currentSlots(), cacheId: cacheId);
          return true;
        }
        continue;
      }

      lastError = result.error;
      _reportEvent(
        AdEventType.loadFailed,
        placement,
        unit.type,
        unit.source,
        unit.id,
        errorReason: lastError?.toString(),
        eventName: eventName,
      );
    }

    if (atomicNativeLoad &&
        (ct.isCancelled ||
            generation != _generation ||
            currentSlots().length < requiredDoubleNativeCount)) {
      for (final slot in loadedSlots) {
        _adapterRegistry.dispose(slot.source, slot.type, slot.ad);
        _cache.removeAttribution(slot.ad);
      }
      if (!ct.isCancelled && generation == _generation) {
        _cache.commitSlots(
          placement,
          _cache.getSlots(placement, cacheId: cacheId),
          lastError: lastError ?? 'double_native_incomplete',
          cacheId: cacheId,
        );
      }
      return false;
    }

    if (ct.isCancelled || generation != _generation) return false;
    _cache.commitSlots(
      placement,
      currentSlots(),
      lastError: lastError,
      cacheId: cacheId,
    );

    if (loadedSlots.isEmpty) {
      _logger.v(
        '❌ [preload] exhausted: placement=${placement.name} '
        'event=$eventName lastError=$lastError',
      );
    }
    return loadedSlots.isNotEmpty;
  }

  void _handleLateAd(
    int generation,
    PlacementType placement,
    Object ad,
    AdType type,
    String adUnitId,
    String cacheKey,
    AdSource source,
    int targetCount,
    String? cacheId,
  ) {
    if (_disposed ||
        generation != _generation ||
        _cancellationToken.isCancelled) {
      _adapterRegistry.dispose(source, type, ad);
      return;
    }
    if (_cache.hasSlotWithKey(placement, cacheKey, cacheId: cacheId) ||
        _cache.countFor(placement, cacheId: cacheId) >= targetCount) {
      _adapterRegistry.dispose(source, type, ad);
      return;
    }

    final slot = AdSlotLoaded(
      placement: placement,
      ad: ad,
      source: source,
      type: type,
      adUnitId: adUnitId,
      cacheKey: cacheKey,
      loadedAt: DateTime.now(),
    );
    _cache.addSlot(placement, slot, cacheId: cacheId);
  }

  void Function(AdRawCallback) _wrapCallback(
    PlacementType placement,
    AdUnitConfig unit,
    String eventName,
  ) {
    return (callback) {
      final attr = _cache.getAttribution(callback.ad);
      final p = attr?.placement ?? placement;
      final en = attr?.eventName ?? eventName;
      final ex = attr?.extras;

      final event = _eventMapper.map(
        callback,
        placement: p,
        eventName: en,
        extras: ex,
        adType: unit.type,
        source: unit.source,
        adUnitId: unit.id,
      );
      _reporter.report(event);
      _logger.event(event);
    };
  }

  Iterable<PlacementType> _configuredCommonPlacements(
    AdConfig config,
    PlacementType requested,
  ) {
    return config.commonPlacements.where(
      (placement) => placement != requested && config.hasPlacement(placement),
    );
  }

  void _reportEvent(
    AdEventType type,
    PlacementType p,
    AdType? t,
    AdSource? s,
    String? id, {
    String? errorReason,
    String? network,
    double? estimatedRevenue,
    required String eventName,
  }) {
    final event = AdEvent(
      eventType: type,
      placement: p,
      adType: t,
      source: s,
      adUnitId: id,
      errorReason: errorReason,
      network: network,
      estimatedRevenue: estimatedRevenue,
      timestamp: DateTime.now(),
      eventName: eventName,
    );
    _logger.event(event);
    _reporter.report(event);
  }
}

class _NativeLoadScope {
  const _NativeLoadScope(this.placement, this.cacheId);

  final PlacementType placement;
  final String? cacheId;

  @override
  bool operator ==(Object other) =>
      other is _NativeLoadScope &&
      other.placement == placement &&
      other.cacheId == cacheId;

  @override
  int get hashCode => Object.hash(placement, cacheId);
}

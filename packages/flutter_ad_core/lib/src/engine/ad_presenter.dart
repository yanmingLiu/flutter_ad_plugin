import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models/ad_config.dart';
import '../models/ad_events.dart';
import '../models/ad_identifiers.dart';
import '../models/ad_results.dart';
import '../platform/ad_adapter.dart';
import '../platform/ad_platform.dart';
import '../platform/app_logger.dart';
import 'ad_cache_service.dart';
import 'ad_display_guard.dart';
import 'ad_event_mapper.dart';
import 'ad_loader_service.dart';

/// 广告展示调度服务，负责全屏展示、双轮序列展示与内嵌广告提取销毁。
class AdPresenter {
  final AdConfigRepository _configRepo;
  final AdAdapterRegistry _adapterRegistry;
  final AdCacheService _cache;
  final AdDisplayGuard _guard;
  final AdEventMapper _eventMapper;
  final AdEventReporter _reporter;
  final AdLoaderService _loader;
  final AppLogger _logger;

  /// 创建展示调度服务。
  AdPresenter({
    required AdConfigRepository configRepository,
    required AdAdapterRegistry adapterRegistry,
    required AdCacheService cache,
    required AdDisplayGuard guard,
    required AdEventMapper eventMapper,
    required AdEventReporter reporter,
    required AdLoaderService loader,
    AppLogger? logger,
  }) : _configRepo = configRepository,
       _adapterRegistry = adapterRegistry,
       _cache = cache,
       _guard = guard,
       _eventMapper = eventMapper,
       _reporter = reporter,
       _loader = loader,
       _logger = logger ?? log;

  /// 展示一次全屏广告，内部执行冷却/互斥守卫检查及池化回退取槽。
  Future<AdShowResult> show(
    PlacementType placement, {
    BuildContext? context,
    required String eventName,
    Map<String, dynamic>? extras,
    VoidCallback? onAdShowed,
    int? closePassThroughPercent,
    AdNotReadyCallback? onAdNotReady,
  }) async {
    final adConfig = await _configRepo.getConfig();
    final poolPlacements = _fullscreenPoolPlacements(adConfig, placement);
    final guardPlacement = poolPlacements.first;
    final guardPolicy = adConfig.getPolicy(guardPlacement);

    _logger.v(
      '🚀 [show] request=${placement.name} '
      'event=$eventName '
      'pool=${poolPlacements.map((p) => p.name).join(',')}',
    );

    final session = Object();
    final guardResult = _guard.tryAcquire(guardPlacement, adConfig, session);
    if (!guardResult.allowed) {
      _logger.v(
        '🚫 [show] blocked: event=$eventName '
        'reason=${guardResult.reason?.name}',
      );
      _reportShowFail(
        placement: placement,
        eventName: eventName,
        extras: extras,
        errorReason: _guardErrorReason(guardResult),
      );
      return AdShowResult.failure(
        requestedPlacement: placement,
        errorReason: _guardErrorReason(guardResult),
      );
    }

    try {
      final slot = _firstPoolSlot(poolPlacements);

      if (slot == null) {
        final lastError = _firstPoolError(poolPlacements);
        _logger.v(
          '❌ [show] failed: reason=no_cache '
          'request=${placement.name} '
          'lastError=$lastError',
        );
        _reportShowFail(
          placement: placement,
          eventName: eventName,
          extras: extras,
          errorReason: 'no_cache',
        );
        unawaited(_loader.preload(placement, eventName: eventName));
        if (guardPolicy.showNotReadyToast && onAdNotReady != null) {
          onAdNotReady(
            AdNotReadyEvent(
              requestedPlacement: placement.name,
              showPlacement: guardPlacement.name,
              eventName: eventName,
              message: _notReadyMessage(guardPolicy, lastError),
            ),
          );
        }
        return AdShowResult.failure(
          error: lastError,
          requestedPlacement: placement,
          errorReason: 'no_cache',
        );
      }

      return await _showSlot(
        slot: slot,
        showPlacement: placement,
        // ignore: use_build_context_synchronously
        context: context,
        eventName: eventName,
        extras: extras,
        onAdShowed: onAdShowed,
        closePassThroughPercent: closePassThroughPercent,
      );
    } finally {
      _guard.release(session);
    }
  }

  List<PlacementType> _fullscreenPoolPlacements(
    AdConfig config,
    PlacementType requested,
  ) {
    final commonInventory = config.commonPlacements
        .where(config.hasPlacement)
        .firstOrNull;
    final inventoryPlacement = requested.name == 'open'
        ? requested
        : commonInventory ?? requested;
    final placements = <PlacementType>[
      ?config.highValuePlacement,
      inventoryPlacement,
    ].where(config.hasPlacement).toSet().toList();
    return placements.isEmpty ? [requested] : placements;
  }

  AdSlotLoaded? _firstPoolSlot(Iterable<PlacementType> placements) {
    for (final placement in placements) {
      final slot = _cache.firstSlot(placement);
      if (slot != null) return slot;
    }
    return null;
  }

  Object? _firstPoolError(Iterable<PlacementType> placements) {
    for (final placement in placements) {
      final error = _cache.lastErrorFor(placement);
      if (error != null) return error;
    }
    return null;
  }

  String _guardErrorReason(AdGuardResult result) {
    return switch (result.reason) {
      AdGuardBlockReason.samePlacementCooldown ||
      AdGuardBlockReason.differentPlacementCooldown => 'in_cd',
      _ => 'guard_blocked: ${result.reason?.name ?? 'unknown'}',
    };
  }

  /// 协同两个公共全屏广告位依次最多各展示一条缓存广告。
  Future<AdSequenceShowResult> showSequence(
    PlacementType placement, {
    BuildContext? context,
    required String eventName,
    Map<String, dynamic>? extras,
    VoidCallback? onAdShowed,
    int? closePassThroughPercent,
    AdNotReadyCallback? onAdNotReady,
  }) async {
    final adConfig = await _configRepo.getConfig();
    final sequencePlacements = adConfig.commonPlacements
        .where(adConfig.hasPlacement)
        .toSet()
        .take(2)
        .toList();
    if (sequencePlacements.length < 2) {
      final result = await show(
        placement,
        // ignore: use_build_context_synchronously
        context: context,
        eventName: eventName,
        extras: extras,
        onAdShowed: onAdShowed,
        closePassThroughPercent: closePassThroughPercent,
        onAdNotReady: onAdNotReady,
      );
      return AdSequenceShowResult(
        requestedPlacement: placement,
        results: [result],
        errorReason: result.errorReason,
      );
    }

    final guardPlacement = sequencePlacements.first;
    final guardPolicy = adConfig.getPolicy(guardPlacement);
    final session = Object();
    final guardResult = _guard.tryAcquire(guardPlacement, adConfig, session);
    if (!guardResult.allowed) {
      _reportShowFail(
        placement: placement,
        eventName: eventName,
        extras: extras,
        errorReason: _guardErrorReason(guardResult),
      );
      return AdSequenceShowResult(
        requestedPlacement: placement,
        errorReason: _guardErrorReason(guardResult),
      );
    }

    try {
      final initiallyAvailable = sequencePlacements
          .where(_cache.hasSlot)
          .toList();
      final highValue = adConfig.highValuePlacement;
      final highValueSlot = highValue == null
          ? null
          : _cache.firstSlot(highValue);
      if (initiallyAvailable.isEmpty && highValueSlot == null) {
        final lastError = _firstPoolError(sequencePlacements);
        _reportShowFail(
          placement: placement,
          eventName: eventName,
          extras: extras,
          errorReason: 'no_cache',
        );
        _preloadSequenceTargets(sequencePlacements, highValue, eventName);
        if (guardPolicy.showNotReadyToast && onAdNotReady != null) {
          onAdNotReady(
            AdNotReadyEvent(
              requestedPlacement: placement.name,
              showPlacement: guardPlacement.name,
              eventName: eventName,
              message: _notReadyMessage(guardPolicy, lastError),
            ),
          );
        }
        return AdSequenceShowResult(
          requestedPlacement: placement,
          errorReason: 'no_cache',
        );
      }

      final startedWithoutCommonInventory = initiallyAvailable.isEmpty;
      final firstTarget =
          initiallyAvailable.firstOrNull ?? sequencePlacements.first;
      final secondTarget = sequencePlacements.firstWhere(
        (candidate) => candidate != firstTarget,
      );
      final firstSlot = highValueSlot ?? _cache.firstSlot(firstTarget);
      if (firstSlot == null) {
        return AdSequenceShowResult(
          requestedPlacement: placement,
          errorReason: 'no_cache',
        );
      }
      final usedHighValueFirst =
          highValue != null && firstSlot.placement == highValue;

      _cache.setAttribution(
        firstSlot.ad,
        firstSlot.placement,
        eventName: eventName,
        extras: extras,
      );

      final firstShown = await _showSlot(
        slot: firstSlot,
        showPlacement: placement,
        // ignore: use_build_context_synchronously
        context: context,
        eventName: eventName,
        extras: extras,
        onAdShowed: onAdShowed,
        closePassThroughPercent: closePassThroughPercent,
        autoPreloadOnClose: false,
      );
      if (!firstShown.shown || startedWithoutCommonInventory) {
        _preloadSequenceTargets(sequencePlacements, highValue, eventName);
        return AdSequenceShowResult(
          requestedPlacement: placement,
          results: [firstShown],
          errorReason: firstShown.shown ? null : firstShown.errorReason,
        );
      }

      final secondSlot = usedHighValueFirst
          ? _cache.firstSlot(secondTarget)
          : _highValueOrPlacementSlot(adConfig, secondTarget);
      if (secondSlot == null) {
        _preloadSequenceTargets(sequencePlacements, highValue, eventName);
        return AdSequenceShowResult(
          requestedPlacement: placement,
          results: [firstShown],
        );
      }

      _cache.setAttribution(
        secondSlot.ad,
        secondSlot.placement,
        eventName: eventName,
        extras: extras,
      );
      final secondShown = await _showSlot(
        slot: secondSlot,
        showPlacement: placement,
        // ignore: use_build_context_synchronously
        context: context,
        eventName: eventName,
        extras: extras,
        onAdShowed: onAdShowed,
        closePassThroughPercent: closePassThroughPercent,
        autoPreloadOnClose: false,
      );

      _preloadSequenceTargets(sequencePlacements, highValue, eventName);

      return AdSequenceShowResult(
        requestedPlacement: placement,
        results: [firstShown, secondShown],
        errorReason: secondShown.shown ? null : secondShown.errorReason,
      );
    } finally {
      _guard.release(session);
    }
  }

  void _preloadSequenceTargets(
    List<PlacementType> sequencePlacements,
    PlacementType? highValue,
    String eventName,
  ) {
    for (final target in sequencePlacements) {
      unawaited(_loader.preloadPlacement(target, eventName: eventName));
    }
    if (highValue != null) {
      unawaited(_loader.preloadPlacement(highValue, eventName: eventName));
    }
  }

  AdSlotLoaded? _highValueOrPlacementSlot(
    AdConfig config,
    PlacementType placement,
  ) {
    final highValue = config.highValuePlacement;
    return (highValue == null ? null : _cache.firstSlot(highValue)) ??
        _cache.firstSlot(placement);
  }

  String _notReadyMessage(PlacementPolicy policy, Object? lastError) {
    final base =
        policy.notReadyMsg ?? 'The ad is not ready, please try again later.';
    if (lastError == null) return base;
    return '$base Last load error: $lastError';
  }

  /// 获取一条已缓存的原生广告实例并更新其展示归因。
  Object? getNativeAd(
    PlacementType placement, {
    String? cacheId,
    required String eventName,
    Map<String, dynamic>? extras,
  }) {
    final slot = _cache.firstSlot(placement, cacheId: cacheId);
    if (slot == null) return null;

    _cache.setAttribution(
      slot.ad,
      placement,
      eventName: eventName,
      extras: extras,
    );
    _reportRetrieval(slot, eventName: eventName, extras: extras);
    return slot.ad;
  }

  /// 获取多条已缓存的原生广告实例并更新其展示归因。
  List<Object> getNativeAds(
    PlacementType placement, {
    int count = 2,
    String? cacheId,
    required String eventName,
    Map<String, dynamic>? extras,
  }) {
    final slots = _cache
        .getSlots(placement, cacheId: cacheId)
        .take(count)
        .toList();
    for (final slot in slots) {
      _cache.setAttribution(
        slot.ad,
        placement,
        eventName: eventName,
        extras: extras,
      );
      _reportRetrieval(slot, eventName: eventName, extras: extras);
    }
    return slots.map((s) => s.ad).toList();
  }

  /// 获取一条已缓存的横幅广告实例并更新其展示归因。
  Object? getBannerAd(
    PlacementType placement, {
    required String eventName,
    Map<String, dynamic>? extras,
  }) {
    final slot = _cache.firstSlot(placement);
    if (slot == null) return null;
    _cache.setAttribution(
      slot.ad,
      placement,
      eventName: eventName,
      extras: extras,
    );
    _reportRetrieval(slot, eventName: eventName, extras: extras);
    return slot.ad;
  }

  /// 获取多条已缓存的横幅广告实例并更新其展示归因。
  List<Object> getBannerAds(
    PlacementType placement, {
    int count = 2,
    required String eventName,
    Map<String, dynamic>? extras,
  }) {
    final slots = _cache.getSlots(placement).take(count).toList();
    for (final slot in slots) {
      _cache.setAttribution(
        slot.ad,
        placement,
        eventName: eventName,
        extras: extras,
      );
      _reportRetrieval(slot, eventName: eventName, extras: extras);
    }
    return slots.map((s) => s.ad).toList();
  }

  /// 释放并清理指定广告位下的全部横幅缓存。
  void disposeBannerAd(PlacementType placement) {
    final slots = List<AdSlotLoaded>.of(_cache.getSlots(placement));
    for (final slot in slots) {
      _adapterRegistry.dispose(slot.source, slot.type, slot.ad);
    }
    _cache.clear(placement);
  }

  /// 释放并清理指定作用域下的全部原生广告缓存。
  void disposeNativeAd(PlacementType placement, {String? cacheId}) {
    final slots = List<AdSlotLoaded>.of(
      _cache.getSlots(placement, cacheId: cacheId),
    );
    for (final slot in slots) {
      _adapterRegistry.dispose(slot.source, slot.type, slot.ad);
    }
    _cache.clear(placement, cacheId: cacheId);
  }

  Future<AdShowResult> _showSlot({
    required AdSlotLoaded slot,
    required PlacementType showPlacement,
    BuildContext? context,
    required String eventName,
    Map<String, dynamic>? extras,
    VoidCallback? onAdShowed,
    int? closePassThroughPercent,
    bool autoPreloadOnClose = true,
  }) async {
    _cache.removeSlot(slot.placement, slot);
    _cache.setAttribution(
      slot.ad,
      slot.placement,
      eventName: eventName,
      extras: extras,
    );
    final adapter = _adapterRegistry.tryGet(slot.source, slot.type);
    if (adapter == null) {
      _cache.removeAttribution(slot.ad);
      return _slotFailure(slot, showPlacement, errorReason: 'missing_adapter');
    }

    var reportedShowFailure = false;
    final callback = _showCallback(
      requestedPlacement: showPlacement,
      eventName: eventName,
      extras: extras,
      slot: slot,
    );

    _reportEvent(
      AdEventType.show,
      slot.placement,
      slot.type,
      slot.source,
      slot.adUnitId,
      eventName: eventName,
      extras: extras,
      requestedPlacement: showPlacement,
    );

    if (adapter is! FullscreenAdPresenter) {
      _adapterRegistry.dispose(slot.source, slot.type, slot.ad);
      _cache.removeAttribution(slot.ad);
      _reportEvent(
        AdEventType.showFail,
        slot.placement,
        slot.type,
        slot.source,
        slot.adUnitId,
        requestedPlacement: showPlacement,
        eventName: eventName,
        extras: extras,
        errorReason: 'unsupported_fullscreen_adapter',
      );
      return _slotFailure(
        slot,
        showPlacement,
        errorReason: 'unsupported_fullscreen_adapter',
      );
    }

    late final AdShowResult result;
    try {
      result = await adapter.show(
        placement: showPlacement,
        context: context,
        eventName: eventName,
        ad: slot.ad,
        onAdShowed: onAdShowed,
        onClosed: () {
          if (autoPreloadOnClose) {
            unawaited(_loader.preload(slot.placement, eventName: eventName));
          }
        },
        closePassThroughPercent: closePassThroughPercent ?? 0,
        onCallback: (event) {
          if (event is AdShowFailedCallback) reportedShowFailure = true;
          callback(event);
        },
      );
    } catch (error) {
      _adapterRegistry.dispose(slot.source, slot.type, slot.ad);
      if (!reportedShowFailure) {
        _reportEvent(
          AdEventType.showFail,
          slot.placement,
          slot.type,
          slot.source,
          slot.adUnitId,
          requestedPlacement: showPlacement,
          eventName: eventName,
          extras: extras,
          errorReason: error.toString(),
        );
      }
      return _slotFailure(
        slot,
        showPlacement,
        error: error,
        errorReason: 'show_failed',
      );
    } finally {
      _cache.removeAttribution(slot.ad);
    }

    if (result.shown) {
      _guard.markShowCompleted(slot.placement);
      return _slotSuccess(slot, showPlacement);
    }

    _adapterRegistry.dispose(slot.source, slot.type, slot.ad);
    if (!reportedShowFailure) {
      _reportEvent(
        AdEventType.showFail,
        slot.placement,
        slot.type,
        slot.source,
        slot.adUnitId,
        requestedPlacement: showPlacement,
        eventName: eventName,
        extras: extras,
        errorReason:
            result.errorReason ?? result.error?.toString() ?? 'show_failed',
      );
    }
    _logger.v(
      '❌ [show] failed: showPlacement=${showPlacement.name} '
      'cachePlacement=${slot.placement.name} id=${slot.adUnitId} '
      'error=${result.error}',
    );
    return _slotFailure(
      slot,
      showPlacement,
      error: result.error,
      errorReason: result.errorReason ?? 'show_failed',
    );
  }

  AdShowResult _slotSuccess(
    AdSlotLoaded slot,
    PlacementType requestedPlacement,
  ) {
    return AdShowResult.success(
      requestedPlacement: requestedPlacement,
      shownPlacement: slot.placement,
      source: slot.source,
      type: slot.type,
      adUnitId: slot.adUnitId,
    );
  }

  AdShowResult _slotFailure(
    AdSlotLoaded slot,
    PlacementType requestedPlacement, {
    Object? error,
    required String errorReason,
  }) {
    return AdShowResult.failure(
      error: error,
      requestedPlacement: requestedPlacement,
      shownPlacement: slot.placement,
      source: slot.source,
      type: slot.type,
      adUnitId: slot.adUnitId,
      errorReason: errorReason,
    );
  }

  void Function(AdRawCallback) _showCallback({
    required PlacementType requestedPlacement,
    required String eventName,
    Map<String, dynamic>? extras,
    required AdSlotLoaded slot,
  }) {
    return (callback) {
      final event = _eventMapper.map(
        callback,
        placement: slot.placement,
        requestedPlacement: requestedPlacement,
        eventName: eventName,
        extras: extras,
        adType: slot.type,
        source: slot.source,
        adUnitId: slot.adUnitId,
      );
      _reporter.report(event);
      _logger.event(event);
    };
  }

  void _reportRetrieval(
    AdSlotLoaded slot, {
    required String eventName,
    Map<String, dynamic>? extras,
  }) {
    _reportEvent(
      AdEventType.show,
      slot.placement,
      slot.type,
      slot.source,
      slot.adUnitId,
      eventName: eventName,
      extras: extras,
    );
  }

  void _reportShowFail({
    required PlacementType placement,
    required String eventName,
    Map<String, dynamic>? extras,
    required String errorReason,
  }) {
    _reportEvent(
      AdEventType.show,
      placement,
      null,
      null,
      null,
      eventName: eventName,
      extras: extras,
    );
    _reportEvent(
      AdEventType.showFail,
      placement,
      null,
      null,
      null,
      errorReason: errorReason,
      eventName: eventName,
      extras: extras,
    );
  }

  void _reportEvent(
    AdEventType type,
    PlacementType p,
    AdType? t,
    AdSource? s,
    String? id, {
    String? errorReason,
    required String eventName,
    Map<String, dynamic>? extras,
    PlacementType? requestedPlacement,
  }) {
    final event = AdEvent(
      eventType: type,
      requestedPlacement: requestedPlacement,
      placement: p,
      adType: t,
      source: s,
      adUnitId: id,
      errorReason: errorReason,
      timestamp: DateTime.now(),
      eventName: eventName,
      extras: extras,
    );
    _logger.event(event);
    _reporter.report(event);
  }
}

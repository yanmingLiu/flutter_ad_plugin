part of '../flutter_ad_cloudx.dart';

class _CloudXFullscreenAdapter implements FullscreenAdAdapter {
  _CloudXFullscreenAdapter({
    required this.type,
    required _CloudXEventHub eventHub,
    AppLogger? logger,
  }) : _eventHub = eventHub,
       _logger = logger ?? log {
    if (type != AdType.interstitial && type != AdType.rewarded) {
      throw ArgumentError.value(
        type,
        'type',
        'CloudX only supports interstitial and rewarded fullscreen ads',
      );
    }
  }

  @override
  final AdType type;

  final _CloudXEventHub _eventHub;
  final AppLogger _logger;

  @override
  AdSource get source => AdSource.cloudx;

  @override
  Future<AdLoadResult<Object>> load({
    required PlacementType placement,
    required AdUnitConfig unit,
    required Duration timeout,
    required String eventName,
    bool renderAsFullscreen = false,
    CancellationToken? cancellationToken,
    void Function(AdRawCallback callback)? onCallback,
    void Function(Object ad, AdType type, String adUnitId)? onLateAdLoaded,
  }) async {
    final unitId = unit.id.trim();
    if (unitId.isEmpty) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: ArgumentError.value(
          unit.id,
          'unit.id',
          'CloudX ad unit id must not be empty',
        ),
      );
    }
    if (_eventHub._disposed) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: StateError('CloudXPlatform has been disposed'),
      );
    }
    if (cancellationToken?.isCancelled ?? false) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: 'cancelled',
      );
    }
    if (!_eventHub.canStartLoad(unitId)) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: StateError(
          'CloudX ad unit "$unitId" already has a load in flight or an '
          'unconsumed ad. CloudX callbacks are keyed by ad unit id, so a '
          'second request for the same unit is rejected.',
        ),
      );
    }

    final adHandle = _eventHub.nextHandleId(type);
    final completer = Completer<AdLoadResult<Object>>();

    final pending = _CloudXPendingLoad(
      handleId: adHandle,
      type: type,
      unitId: unitId,
      onCallback: onCallback,
      onLoaded: (handle) {
        if (completer.isCompleted) {
          if (!(cancellationToken?.isCancelled ?? false) &&
              onLateAdLoaded != null) {
            onLateAdLoaded(handle, type, unit.id);
          } else {
            _eventHub.releaseHandle(handle);
          }
          return;
        }
        completer.complete(
          AdLoadResult.success(
            ad: handle,
            type: type,
            adUnitId: unit.id,
            network: handle.loadedNetwork,
            estimatedRevenue: handle.estimatedRevenue,
          ),
        );
      },
      onFailed: (error) {
        if (completer.isCompleted) return;
        completer.complete(
          AdLoadResult.failure(type: type, adUnitId: unit.id, error: error),
        );
      },
    );
    _eventHub.registerPending(pending);

    final timer = Timer(timeout, () {
      if (completer.isCompleted) return;
      _logger.v(
        '❌ [adapter_load] timeout: source=$source type=${type.name} '
        'id=$unitId timeout=${timeout.inSeconds}s',
      );
      completer.complete(
        AdLoadResult.failure(
          type: type,
          adUnitId: unit.id,
          error: TimeoutException('${type.name} ad load timeout'),
        ),
      );
    });

    final removeCancellationListener = cancellationToken?.addListener(() {
      if (completer.isCompleted) return;
      completer.complete(
        AdLoadResult.failure(type: type, adUnitId: unit.id, error: 'cancelled'),
      );
    });

    try {
      _eventHub.loadSdk(type, unitId);
    } catch (error) {
      _logger.v(
        '❌ [adapter_load] failed: source=$source type=${type.name} '
        'id=$unitId error=$error',
      );
      _eventHub.abortPending(unitId, adHandle);
      if (!completer.isCompleted) {
        completer.complete(
          AdLoadResult.failure(type: type, adUnitId: unit.id, error: error),
        );
      }
    }

    return completer.future.whenComplete(() {
      timer.cancel();
      removeCancellationListener?.call();
    });
  }

  @override
  Future<AdShowResult> show({
    required PlacementType placement,
    BuildContext? context,
    required String eventName,
    required Object ad,
    VoidCallback? onAdShowed,
    VoidCallback? onClosed,
    int closePassThroughPercent = 0,
    void Function(AdRawCallback callback)? onCallback,
  }) async {
    if (ad is! CloudXAdHandle ||
        ad.disposed ||
        ad.dismissed ||
        ad.showFailed ||
        ad.type != type ||
        !_eventHub.ownsActiveHandle(ad)) {
      return AdShowResult.failure(
        error: StateError('Invalid or disposed CloudX fullscreen handle'),
        errorReason: 'invalid_cloudx_fullscreen_handle',
      );
    }

    final handle = ad;
    final ready = await _eventHub.isReady(handle);
    if (!_eventHub.ownsActiveHandle(handle)) {
      return AdShowResult.failure(errorReason: 'cloudx_handle_disposed');
    }
    if (handle.showPlacement != null) {
      return AdShowResult.failure(errorReason: 'cloudx_handle_already_showing');
    }
    if (!ready) {
      handle.onCallback = onCallback;
      _eventHub.failShow(handle, message: 'CloudX ad is not ready');
      return AdShowResult.failure(
        error: StateError('CloudX ad is not ready'),
        errorReason: 'ad_not_ready',
      );
    }

    final completer = Completer<AdShowResult>();
    // CloudX echoes this tracking field in its show callbacks. Core retains
    // the original business placement independently.
    final showPlacement = '${placement.name}:${handle.adHandle}';
    handle.showPlacement = showPlacement;
    handle.attachShow(
      onCallback: onCallback,
      onAdShowed: onAdShowed,
      onClosed: onClosed,
      onDismissedComplete: () {
        if (!completer.isCompleted) completer.complete(AdShowResult.success());
      },
      onShowFailedComplete: (code, message) {
        if (completer.isCompleted) return;
        final reason = message ?? 'show_failed';
        completer.complete(
          AdShowResult.failure(
            error: CloudXAdError(reason, code: code),
            errorReason: reason,
          ),
        );
      },
      watchdog: _eventHub.displayWatchdog,
      onWatchdog: () {
        _eventHub.failShow(handle, message: 'cloudx_show_timeout');
      },
    );

    try {
      _eventHub.showSdk(handle, showPlacement);
    } catch (error) {
      _eventHub.failShow(handle, message: error.toString());
    }

    return completer.future;
  }

  @override
  void dispose(Object ad) {
    if (ad is CloudXAdHandle) _eventHub.releaseHandle(ad);
  }
}

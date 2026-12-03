import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';

import 'ad_callbacks.dart';
import 'ad_metadata.dart';
import 'configuration.dart';

/// Pangle 全屏广告适配器（支持 `open`、`interstitial` 与 `rewarded`）。
class PangleFullscreenAdapter implements FullscreenAdAdapter {
  /// 创建 Pangle 全屏适配器。
  PangleFullscreenAdapter({
    required this.type,
    required PangleEventHub eventHub,
    AppLogger? logger,
  }) : _eventHub = eventHub,
       _logger = logger ?? log;

  @override
  final AdType type;

  final PangleEventHub _eventHub;
  final AppLogger _logger;

  @override
  AdSource get source => AdSource.pangle;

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
    final slotId = unit.id.trim();
    if (slotId.isEmpty) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: ArgumentError.value(
          unit.id,
          'unit.id',
          'Pangle slotId must not be empty',
        ),
      );
    }
    if (_eventHub.isDisposed) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: StateError('PanglePlatform has been disposed'),
      );
    }
    if (cancellationToken?.isCancelled ?? false) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: 'cancelled',
      );
    }

    final adHandle = _eventHub.nextHandleId(type);
    final completer = Completer<AdLoadResult<Object>>();
    var timedOut = false;
    var cancelled = false;

    final timer = Timer(timeout, () {
      if (!completer.isCompleted) {
        timedOut = true;
        _logger.v(
          '❌ [adapter_load] timeout: source=${source.name} type=${type.name} '
          'id=$slotId timeout=${timeout.inSeconds}s',
        );
        completer.complete(
          AdLoadResult.failure(
            type: type,
            adUnitId: unit.id,
            error: TimeoutException('${type.name} ad load timeout'),
          ),
        );
      }
    });

    final removeCancellationListener = cancellationToken?.addListener(() {
      if (!completer.isCompleted) {
        cancelled = true;
        completer.complete(
          AdLoadResult.failure(
            type: type,
            adUnitId: unit.id,
            error: 'cancelled',
          ),
        );
      }
    });

    unawaited(
      _eventHub
          .invokeLoadAd(
            adHandle: adHandle,
            type: type,
            slotId: slotId,
            timeout: timeout,
          )
          .then(
            (payload) {
              final hardCancelled =
                  cancelled ||
                  (cancellationToken?.isCancelled ?? false) ||
                  _eventHub.isDisposed;
              if (hardCancelled) {
                _eventHub.disposeHandleById(adHandle);
                if (!completer.isCompleted) {
                  completer.complete(
                    AdLoadResult.failure(
                      type: type,
                      adUnitId: unit.id,
                      error: 'cancelled',
                    ),
                  );
                }
                return;
              }

              final network = pangleTrimmedString(payload?['network']);
              final estimatedMicros = parsePangleRevenueMicros(
                payload?['revenue'],
              );
              final currency = pangleTrimmedString(payload?['currency']);

              final handle = PangleAdHandle(
                adHandle: adHandle,
                type: type,
                slotId: slotId,
                loadedNetwork: network,
                estimatedRevenue: estimatedMicros,
                loadedCurrency: currency,
              )..onCallback = onCallback;

              if (timedOut || completer.isCompleted) {
                if (onLateAdLoaded != null) {
                  _eventHub.register(handle);
                  onLateAdLoaded(handle, type, unit.id);
                } else {
                  _eventHub.disposeHandleById(adHandle);
                }
                return;
              }

              _eventHub.register(handle);
              completer.complete(
                AdLoadResult.success(
                  ad: handle,
                  type: type,
                  adUnitId: unit.id,
                  network: network,
                  estimatedRevenue: estimatedMicros,
                ),
              );
            },
            onError: (Object error, StackTrace stackTrace) {
              _logger.v(
                '❌ [adapter_load] failed: source=${source.name} '
                'type=${type.name} id=$slotId error=$error',
              );
              if (!completer.isCompleted) {
                completer.complete(
                  AdLoadResult.failure(
                    type: type,
                    adUnitId: unit.id,
                    error: error,
                  ),
                );
              }
            },
          ),
    );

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
    if (ad is! PangleAdHandle ||
        ad.disposed ||
        ad.type != type ||
        _eventHub.isDisposed) {
      return AdShowResult.failure(
        error: StateError('Invalid or disposed Pangle fullscreen handle'),
        errorReason: 'invalid_pangle_fullscreen_handle',
      );
    }

    final handle = ad;
    try {
      final ready = await _eventHub.isReady(handle.adHandle);
      // 跨异步等待后必须二次校验销毁状态，防止平台在 isReady 返回前已释放。
      if (_eventHub.isDisposed || handle.disposed) {
        return AdShowResult.failure(
          error: StateError('Invalid or disposed Pangle fullscreen handle'),
          errorReason: 'invalid_pangle_fullscreen_handle',
        );
      }
      if (!ready) {
        const message = 'Pangle ad is not ready';
        handle.onCallback = onCallback;
        handle.emitShowFailed(
          errorCode: null,
          errorMessage: message,
          eventNetwork: null,
        );
        _eventHub.disposeHandle(handle);
        return AdShowResult.failure(
          error: StateError(message),
          errorReason: 'ad_not_ready',
        );
      }
    } catch (error) {
      if (_eventHub.isDisposed || handle.disposed) {
        return AdShowResult.failure(
          error: StateError('Invalid or disposed Pangle fullscreen handle'),
          errorReason: 'invalid_pangle_fullscreen_handle',
        );
      }
      handle.onCallback = onCallback;
      final reason = error is PlatformException
          ? (error.message ?? error.code)
          : error.toString();
      handle.emitShowFailed(
        errorCode: null,
        errorMessage: reason,
        eventNetwork: null,
      );
      _eventHub.disposeHandle(handle);
      return AdShowResult.failure(error: error, errorReason: reason);
    }

    final completer = Completer<AdShowResult>();

    handle.attachShow(
      onCallback: onCallback,
      onAdShowed: onAdShowed,
      onClosed: onClosed,
      onDismissedComplete: () {
        if (!completer.isCompleted) {
          completer.complete(AdShowResult.success());
        }
      },
      onShowFailedComplete: (code, message) {
        if (!completer.isCompleted) {
          final reason = message ?? 'show_failed';
          completer.complete(
            AdShowResult.failure(
              error: PangleAdError(reason, code: code),
              errorReason: reason,
            ),
          );
        }
      },
    );
    _eventHub.register(handle);

    try {
      final started = await _eventHub.showAd(handle.adHandle, type);
      if (!started && !completer.isCompleted) {
        const message = 'Pangle showAd returned false';
        handle.emitShowFailed(
          errorCode: null,
          errorMessage: message,
          eventNetwork: null,
        );
        _eventHub.disposeHandle(handle);
      }
    } catch (error) {
      if (!completer.isCompleted) {
        final reason = error is PlatformException
            ? (error.message ?? error.code)
            : error.toString();
        handle.emitShowFailed(
          errorCode: null,
          errorMessage: reason,
          eventNetwork: null,
        );
        _eventHub.disposeHandle(handle);
      }
    }

    return completer.future;
  }

  @override
  void dispose(Object ad) {
    if (ad is PangleAdHandle) {
      _eventHub.disposeHandle(ad);
    }
  }
}

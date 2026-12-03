import 'dart:async';

import '../models/ad_config.dart';
import '../models/ad_identifiers.dart';
import '../models/ad_results.dart';
import 'app_logger.dart';
import 'cancellation_token.dart';

/// 公共异步加载超时控制混入。
///
/// 统一封装 `Completer + Timer + CancellationToken` 逻辑，并在超时或取消后
/// 将迟到的成功广告转交 `onLateAdLoaded` 处理（回填缓存或即时销毁）。
mixin CommonLoaderMixin<TAd extends Object> {
  /// 使用统一的超时与取消保护执行一次底层广告加载。
  Future<AdLoadResult<Object>> loadWithCompleter({
    required AdUnitConfig unit,
    required Duration timeout,
    required String loadTimeoutLabel,
    required String sourceName,
    required String typeName,
    AppLogger? logger,
    required Future<void> Function(
      void Function(TAd ad) onLoaded,
      void Function(Object error) onFailed,
    )
    startLoad,
    CancellationToken? cancellationToken,
    void Function(TAd ad)? onLateAdLoaded,
    String? Function(TAd ad)? networkOf,
    double? Function(TAd ad)? estimatedRevenueOf,
  }) async {
    final effectiveLogger = logger ?? log;
    final completer = Completer<AdLoadResult<Object>>();

    final timer = Timer(timeout, () {
      if (!completer.isCompleted) {
        effectiveLogger.v(
          '❌ [adapter_load] timeout: source=$sourceName type=$typeName '
          'id=${unit.id} timeout=${timeout.inSeconds}s',
        );
        completer.complete(
          AdLoadResult.failure(
            type: AdType(unit.type.name),
            adUnitId: unit.id,
            error: TimeoutException('$loadTimeoutLabel ad load timeout'),
          ),
        );
      }
    });

    if (cancellationToken?.isCancelled ?? false) {
      timer.cancel();
      return AdLoadResult.failure(
        type: AdType(unit.type.name),
        adUnitId: unit.id,
        error: 'cancelled',
      );
    }

    final removeCancellationListener = cancellationToken?.addListener(() {
      if (!completer.isCompleted) {
        completer.complete(
          AdLoadResult.failure(
            type: AdType(unit.type.name),
            adUnitId: unit.id,
            error: 'cancelled',
          ),
        );
      }
    });

    // 不等待 startLoad 完成，避免挂起的 SDK 启动 Future 阻塞超时定时器与业务侧返回。
    // Future.sync 会在返回 Future 前同步执行注册回调等启动前序逻辑。
    unawaited(
      Future<void>.sync(
        () => startLoad(
          (ad) {
            if (!completer.isCompleted) {
              if (cancellationToken?.isCancelled ?? false) {
                completer.complete(
                  AdLoadResult.failure(
                    type: AdType(unit.type.name),
                    adUnitId: unit.id,
                    error: 'cancelled',
                  ),
                );
                onLateAdLoaded?.call(ad);
                return;
              }
              completer.complete(
                AdLoadResult.success(
                  ad: ad,
                  network: networkOf?.call(ad),
                  estimatedRevenue: estimatedRevenueOf?.call(ad),
                  type: AdType(unit.type.name),
                  adUnitId: unit.id,
                ),
              );
            } else {
              onLateAdLoaded?.call(ad);
            }
          },
          (error) {
            effectiveLogger.v(
              '❌ [adapter_load] failed: source=$sourceName type=$typeName '
              'id=${unit.id} error=$error',
            );
            if (!completer.isCompleted) {
              completer.complete(
                AdLoadResult.failure(
                  type: AdType(unit.type.name),
                  adUnitId: unit.id,
                  error: error,
                ),
              );
            }
          },
        ),
      ).catchError((Object e, StackTrace _) {
        effectiveLogger.v(
          '❌ [adapter_load] failed: source=$sourceName type=$typeName '
          'id=${unit.id} error=$e',
        );
        if (!completer.isCompleted) {
          completer.complete(
            AdLoadResult.failure(
              type: AdType(unit.type.name),
              adUnitId: unit.id,
              error: e,
            ),
          );
        }
      }),
    );

    return completer.future.whenComplete(() {
      timer.cancel();
      removeCancellationListener?.call();
    });
  }
}

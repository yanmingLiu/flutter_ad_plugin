import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';

import 'ad_metadata.dart';
import 'configuration.dart';

/// 单条 Pangle 已加载广告的稳定句柄，通过 [adHandle] 彻底隔离多请求归属。
class PangleAdHandle {
  /// 创建 Pangle 广告句柄。
  PangleAdHandle({
    required this.adHandle,
    required this.type,
    required this.slotId,
    this.loadedNetwork,
    this.estimatedRevenue,
    this.loadedCurrency,
  });

  /// 原生与 Dart 共享的唯一句柄标识。
  final String adHandle;

  /// 广告形式。
  final AdType type;

  /// Pangle 广告位 ID。
  final String slotId;

  /// 加载成功时获取到的填充网络名。
  final String? loadedNetwork;

  /// 加载成功时获取到的预估收益（micros）。
  final double? estimatedRevenue;

  /// 加载成功时获取到的货币代码。
  final String? loadedCurrency;

  String? _latestNetwork;

  /// 核心引擎注入的原始回调转发器。
  void Function(AdRawCallback callback)? onCallback;

  /// 展示开始回调。
  VoidCallback? onAdShowed;

  /// 关闭回调。
  VoidCallback? onClosed;

  void Function()? _onDismissedComplete;
  void Function(int? code, String? message)? _onShowFailedComplete;

  /// 是否已触发展示。
  bool showed = false;

  /// 是否已关闭。
  bool dismissed = false;

  /// 是否已上报过展示收益（单条句柄防重）。
  bool paid = false;

  /// 是否已发放过激励奖励。
  bool rewarded = false;

  /// 是否已发生展示失败。
  bool showFailed = false;

  /// 是否已销毁。
  bool disposed = false;

  Timer? _retentionTimer;

  String? _effectiveNetwork(Object? eventNetwork) {
    final trimmed = pangleTrimmedString(eventNetwork);
    if (trimmed != null) {
      _latestNetwork = trimmed;
    }
    return _latestNetwork ?? loadedNetwork;
  }

  /// 绑定本次展示过程的回调完成处理器（包内使用）。
  void attachShow({
    required void Function(AdRawCallback callback)? onCallback,
    required VoidCallback? onAdShowed,
    required VoidCallback? onClosed,
    required void Function() onDismissedComplete,
    required void Function(int? code, String? message) onShowFailedComplete,
  }) {
    this.onCallback = onCallback;
    this.onAdShowed = onAdShowed;
    this.onClosed = onClosed;
    _onDismissedComplete = onDismissedComplete;
    _onShowFailedComplete = onShowFailedComplete;
  }

  void _emitShowed(Object? eventNetwork) {
    if (disposed || dismissed || showFailed || showed) return;
    showed = true;
    onAdShowed?.call();
    onCallback?.call(AdShowedCallback(this, _effectiveNetwork(eventNetwork)));
  }

  void _emitClicked(Object? eventNetwork) {
    if (disposed || dismissed || showFailed) return;
    onCallback?.call(AdClickedCallback(this, _effectiveNetwork(eventNetwork)));
  }

  void _emitPaid({
    required Object? rawRevenue,
    required Object? rawCurrency,
    required Object? eventNetwork,
  }) {
    if (disposed || showFailed || paid) return;
    final valueMicros = parsePangleRevenueMicros(rawRevenue);
    final currency = pangleTrimmedString(rawCurrency);
    if (valueMicros == null || valueMicros < 0 || currency == null) {
      return;
    }
    paid = true;
    onCallback?.call(
      AdPaidCallback(
        this,
        valueMicros,
        currency,
        _effectiveNetwork(eventNetwork),
        estimatedRevenue: estimatedRevenue,
      ),
    );
  }

  void _emitRewarded({
    required Object? rawAmount,
    required Object? rawName,
    required Object? eventNetwork,
  }) {
    if (disposed || dismissed || showFailed || rewarded) return;
    rewarded = true;
    final amount = pangleParseInt(rawAmount) ?? 0;
    final label = pangleTrimmedString(rawName);
    onCallback?.call(
      AdRewardedCallback(this, amount, label, _effectiveNetwork(eventNetwork)),
    );
  }

  void _emitDismissed(Object? eventNetwork) {
    if (disposed || dismissed || showFailed) return;
    dismissed = true;
    onClosed?.call();
    onCallback?.call(AdClosedCallback(this, _effectiveNetwork(eventNetwork)));
    final complete = _onDismissedComplete;
    _onDismissedComplete = null;
    _onShowFailedComplete = null;
    complete?.call();
  }

  /// 派发展示失败事件并触发失败完成回调（包内使用）。
  void emitShowFailed({
    required int? errorCode,
    required String? errorMessage,
    required Object? eventNetwork,
  }) {
    if (disposed || showFailed || dismissed) return;
    showFailed = true;
    onCallback?.call(
      AdShowFailedCallback(
        this,
        errorCode,
        errorMessage,
        _effectiveNetwork(eventNetwork),
      ),
    );
    final complete = _onShowFailedComplete;
    _onDismissedComplete = null;
    _onShowFailedComplete = null;
    complete?.call(errorCode, errorMessage);
  }

  void _clearContext() {
    disposed = true;
    _retentionTimer?.cancel();
    _retentionTimer = null;
    onCallback = null;
    onAdShowed = null;
    onClosed = null;
    _onDismissedComplete = null;
    _onShowFailedComplete = null;
  }
}

/// 管理 Pangle `MethodChannel`/`EventChannel` 通信，严格按 `adHandle` 分发回调。
class PangleEventHub {
  /// 创建 Pangle 事件中心。
  PangleEventHub({
    required MethodChannel methodChannel,
    required EventChannel eventChannel,
    required this.lateRevenueRetention,
    AppLogger? logger,
  }) : _methodChannel = methodChannel,
       _eventChannel = eventChannel,
       _logger = logger ?? log;

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;

  /// 关闭展示后保留句柄用于接收迟到收益事件的时间窗口。
  final Duration lateRevenueRetention;

  final AppLogger _logger;
  final Map<String, PangleAdHandle> _handles = {};
  StreamSubscription<dynamic>? _subscription;
  int _nextHandleSequence = 0;
  bool _disposed = false;

  /// 事件中心是否已销毁。
  bool get isDisposed => _disposed;

  /// 检查指定 [adHandle] 是否仍处于活跃或迟到收益保留窗口中（仅供测试）。
  @visibleForTesting
  bool hasHandle(String adHandle) => _handles.containsKey(adHandle);

  /// 生成下一个全局唯一句柄标识。
  String nextHandleId(AdType type) =>
      'pangle_${type.name}_${++_nextHandleSequence}';

  /// 开始监听原生事件流（幂等）。
  void install() {
    if (_disposed || _subscription != null) return;
    _subscription = _eventChannel.receiveBroadcastStream().listen(
      _onEvent,
      onError: (Object error, StackTrace stackTrace) {
        _logger.v('[pangle] event stream error: $error');
      },
    );
  }

  /// 调用原生 `loadAd` 加载广告。
  Future<Map<String, dynamic>?> invokeLoadAd({
    required String adHandle,
    required AdType type,
    required String slotId,
    required Duration timeout,
  }) {
    return _methodChannel
        .invokeMapMethod<String, dynamic>('loadAd', <String, Object?>{
          'adHandle': adHandle,
          'adType': type.name,
          'slotId': slotId,
          'timeoutMs': timeout.inMilliseconds,
        });
  }

  /// 查询原生句柄广告是否仍处于就绪状态。
  Future<bool> isReady(String adHandle) async {
    final ready = await _methodChannel.invokeMethod<bool>(
      'isReady',
      <String, Object?>{'adHandle': adHandle},
    );
    return ready == true;
  }

  /// 调用原生展示指定句柄的广告。
  Future<bool> showAd(String adHandle, AdType type) async {
    final started = await _methodChannel.invokeMethod<bool>(
      'showAd',
      <String, Object?>{'adHandle': adHandle, 'adType': type.name},
    );
    return started == true;
  }

  /// 注册句柄以便接收后续生命周期事件。
  void register(PangleAdHandle handle) {
    if (_disposed || handle.disposed) return;
    _handles[handle.adHandle] = handle;
  }

  /// 根据 ID 销毁并通知原生清理对应句柄。
  void disposeHandleById(String adHandle) {
    final handle = _handles.remove(adHandle);
    handle?._clearContext();
    if (!_disposed) {
      unawaited(
        _methodChannel
            .invokeMethod<void>('disposeAd', <String, Object?>{
              'adHandle': adHandle,
            })
            .catchError((_) {}),
      );
    }
  }

  /// 销毁指定广告句柄。
  void disposeHandle(PangleAdHandle handle) {
    if (handle.disposed && !_handles.containsKey(handle.adHandle)) return;
    disposeHandleById(handle.adHandle);
  }

  void _retainForLateRevenue(PangleAdHandle handle) {
    if (_disposed || handle.disposed) return;
    if (lateRevenueRetention <= Duration.zero) {
      disposeHandle(handle);
      return;
    }
    handle._retentionTimer?.cancel();
    handle._retentionTimer = Timer(lateRevenueRetention, () {
      if (identical(_handles[handle.adHandle], handle)) {
        disposeHandle(handle);
      }
    });
  }

  void _onEvent(dynamic rawEvent) {
    if (_disposed || rawEvent is! Map) return;
    final adHandle = pangleTrimmedString(rawEvent['adHandle']);
    final eventName = pangleTrimmedString(rawEvent['event']);
    if (adHandle == null || eventName == null) return;

    final handle = _handles[adHandle];
    if (handle == null || handle.disposed) return;

    switch (eventName) {
      case 'showed':
        handle._emitShowed(rawEvent['network']);
        break;
      case 'clicked':
        handle._emitClicked(rawEvent['network']);
        break;
      case 'paid':
        handle._emitPaid(
          rawRevenue: rawEvent['revenue'],
          rawCurrency: rawEvent['currency'],
          eventNetwork: rawEvent['network'],
        );
        break;
      case 'rewarded':
        handle._emitRewarded(
          rawAmount: rawEvent['rewardAmount'],
          rawName: rawEvent['rewardName'],
          eventNetwork: rawEvent['network'],
        );
        break;
      case 'rewardFailed':
        _logger.v(
          '[pangle] rewardFailed handle=$adHandle '
          'code=${rawEvent['errorCode']} msg=${rawEvent['errorMessage']}',
        );
        break;
      case 'dismissed':
        final wasDismissed = handle.dismissed || handle.showFailed;
        handle._emitDismissed(rawEvent['network']);
        if (!wasDismissed) {
          _retainForLateRevenue(handle);
        }
        break;
      case 'showFailed':
        handle.emitShowFailed(
          errorCode: pangleParseInt(rawEvent['errorCode']),
          errorMessage: pangleTrimmedString(rawEvent['errorMessage']),
          eventNetwork: rawEvent['network'],
        );
        disposeHandle(handle);
        break;
      default:
        break;
    }
  }

  /// 释放事件订阅与全部托管句柄，并通知原生侧全量销毁。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_subscription?.cancel());
    _subscription = null;

    final handles = List<PangleAdHandle>.of(_handles.values);
    _handles.clear();
    for (final handle in handles) {
      final failComplete = handle._onShowFailedComplete;
      handle._clearContext();
      failComplete?.call(null, 'PanglePlatform disposed');
    }

    unawaited(
      _methodChannel
          .invokeMethod<void>('disposeAll', const <String, Object?>{})
          .catchError((_) {}),
    );
  }
}

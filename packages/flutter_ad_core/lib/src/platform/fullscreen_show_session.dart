import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/ad_results.dart';

/// 统一的全屏广告展示生命周期会话控制器。
///
/// 收口全屏展示阶段的公共状态机，包括：
/// - 启动看门狗超时与超时后的原生终止排空保护（避免过早释放占用引发错位路由）；
/// - 正常关闭与前后台恢复兜底关闭（`recoverDismissed`）状态协同；
/// - 引擎销毁时安全结束挂起的 `show()` Future。
class FullscreenShowSession {
  /// 创建全屏展示会话控制器。
  FullscreenShowSession({
    required String disposedReason,
    required VoidCallback onRelease,
    VoidCallback? onAdShowed,
    VoidCallback? onClosed,
    VoidCallback? onEnterDrain,
  }) : _disposedReason = disposedReason,
       _onRelease = onRelease,
       _onAdShowed = onAdShowed,
       _onClosed = onClosed,
       _onEnterDrain = onEnterDrain;

  final String _disposedReason;
  final VoidCallback _onRelease;
  final VoidCallback? _onAdShowed;
  final VoidCallback? _onClosed;
  final VoidCallback? _onEnterDrain;

  final Completer<AdShowResult> _completer = Completer<AdShowResult>();
  Timer? _startTimer;
  bool _awaitingNativeTermination = false;
  bool _recoveredDismissal = false;

  /// 当前展示操作的异步结果。
  Future<AdShowResult> get future => _completer.future;

  /// `show()` 是否已经完成（成功、失败或恢复）。
  bool get isCompleted => _completer.isCompleted;

  /// 是否已向业务侧结算，但仍在保留句柄以等待原生最终关闭/失败事件排空。
  bool get isAwaitingNativeTermination => _awaitingNativeTermination;

  /// 启动展示启动阶段的看门狗计时器；超时后以 `show_timeout` 结算并进入排空态。
  void startWatchdog({
    required Duration timeout,
    required String timeoutMessage,
    void Function(Object error, String reason)? onTimeoutCallback,
  }) {
    _startTimer?.cancel();
    _startTimer = Timer(timeout, () {
      final error = TimeoutException(timeoutMessage);
      completeFailed(
        error,
        errorReason: 'show_timeout',
        awaitNativeTermination: true,
        onFailedCallback: () => onTimeoutCallback?.call(error, 'show_timeout'),
      );
    });
  }

  /// 取消展示看门狗计时器。
  void cancelWatchdog() {
    _startTimer?.cancel();
    _startTimer = null;
  }

  /// 收到原生展示成功回调时调用，取消看门狗并在触发宿主 `onAdShowed` 前执行 [onBeforeShowed]。
  void markDisplayed({
    VoidCallback? onBeforeShowed,
    VoidCallback? onAfterDisplayed,
  }) {
    cancelWatchdog();
    onBeforeShowed?.call();
    _onAdShowed?.call();
    onAfterDisplayed?.call();
  }

  /// App 回到前台但 SDK 仍未补发关闭回调时，先向业务侧恢复解锁并保留原生句柄排空。
  void recoverDismissed({VoidCallback? onRecoveredCloseCallback}) {
    if (_completer.isCompleted) return;
    _recoveredDismissal = true;
    _enterDrain();
    _completer.complete(AdShowResult.success());
    onRecoveredCloseCallback?.call();
  }

  /// 收到原生广告关闭回调时调用。
  void completeClosed({VoidCallback? onCloseCallback}) {
    if (_completer.isCompleted) {
      if (_awaitingNativeTermination) {
        final recovered = _recoveredDismissal;
        _release();
        if (recovered) {
          _onClosed?.call();
        }
      }
      return;
    }
    cancelWatchdog();
    // 先完成 _completer 再释放句柄，避免 onRelease() 触发 handleDisposed() 误覆盖结果。
    _awaitingNativeTermination = false;
    _completer.complete(AdShowResult.success());
    _onRelease();
    onCloseCallback?.call();
    _onClosed?.call();
  }

  /// 收到展示准备/展示失败回调时调用。
  void completeFailed(
    Object error, {
    String? errorReason,
    bool awaitNativeTermination = false,
    VoidCallback? onFailedCallback,
  }) {
    if (_completer.isCompleted) {
      if (_awaitingNativeTermination) {
        final recovered = _recoveredDismissal;
        _release();
        if (recovered) {
          _onClosed?.call();
        }
      }
      return;
    }
    cancelWatchdog();
    final failure = AdShowResult.failure(
      error: error,
      errorReason: errorReason ?? error.toString(),
    );
    if (awaitNativeTermination) {
      _enterDrain();
      _completer.complete(failure);
    } else {
      _awaitingNativeTermination = false;
      _completer.complete(failure);
      _onRelease();
    }
    onFailedCallback?.call();
  }

  /// 引擎或平台句柄在展示期间被销毁时调用，确保挂起的 `show()` 不会永久悬空。
  void handleDisposed() {
    cancelWatchdog();
    if (_completer.isCompleted) return;
    _completer.complete(AdShowResult.failure(errorReason: _disposedReason));
  }

  void _enterDrain() {
    _awaitingNativeTermination = true;
    _onEnterDrain?.call();
  }

  void _release() {
    _awaitingNativeTermination = false;
    _onRelease();
  }
}

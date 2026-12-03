import 'package:flutter/widgets.dart';

import '../models/ad_events.dart';

/// 全局默认日志实例。
final log = AppLogger();

abstract final class _LogColors {
  static const green = '\x1B[32m';
  static const red = '\x1B[31m';
  static const reset = '\x1B[0m';
}

/// 广告组件统一日志输出器。
///
/// 默认输出纯文本日志（[colorEnabled] 为 `false`），避免在 Xcode / Android Logcat
/// 或线上日志平台中产生 ANSI 转义字符乱码。
class AppLogger {
  /// 创建日志输出器。
  AppLogger({this.verboseEnabled = true, this.colorEnabled = false});

  /// 是否打印常规加载/展示过程日志。
  final bool verboseEnabled;

  /// 是否为成功/失败日志附加终端 ANSI 颜色。
  final bool colorEnabled;

  /// 输出一条常规调试日志。
  void d(Object message) {
    debugPrint('[ad] $message');
  }

  /// 输出一条广告埋点事件日志；未开启详细日志时默认仅打印加载/展示失败事件。
  void event(AdEvent event) {
    final type = event.eventType;
    if (!verboseEnabled && !(type?._printsByDefault ?? false)) {
      return;
    }

    final line = '[ad] ${event.toJson()}';
    final color = type == AdEventType.loadFailed || type == AdEventType.showFail
        ? _LogColors.red
        : type == AdEventType.loadSucceeded || type == AdEventType.showSuccess
        ? _LogColors.green
        : null;
    debugPrint(color == null || !colorEnabled ? line : _colorize(line, color));
  }

  /// 仅当开启详细日志时输出。
  void v(Object message) {
    if (verboseEnabled) {
      debugPrint('[ad] $message');
    }
  }

  /// 输出一条错误日志。
  void e(Object message, {Object? error, StackTrace? stackTrace}) {
    debugPrint(
      colorEnabled
          ? _colorize('[ad] $message', _LogColors.red)
          : '[ad] $message',
    );
    if (error != null) {
      debugPrint(
        colorEnabled
            ? _colorize('[ad] error=$error', _LogColors.red)
            : '[ad] error=$error',
      );
    }
    if (stackTrace != null) {
      debugPrint(stackTrace.toString());
    }
  }

  static String _colorize(Object message, String color) =>
      '$color$message${_LogColors.reset}';
}

extension on AdEventType {
  bool get _printsByDefault =>
      this == AdEventType.loadFailed || this == AdEventType.showFail;
}

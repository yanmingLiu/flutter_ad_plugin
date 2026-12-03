/// Pangle `MethodChannel` 默认通道名。
const String pangleMethodChannelName = 'flutter_ad_pangle/methods';

/// Pangle `EventChannel` 默认通道名。
const String pangleEventChannelName = 'flutter_ad_pangle/events';

/// Pangle SDK 初始化可选隐私配置。
///
/// 所有字段均可空；未设置时保持原生 SDK 默认隐私策略不变，不在插件内硬编码合规结论。
class PanglePrivacyConfig {
  /// 创建隐私配置。
  const PanglePrivacyConfig({
    this.childDirected,
    this.gdprConsent,
    this.doNotSell,
    this.paConsent,
  });

  /// 儿童隐私标记（COPPA）。
  final int? childDirected;

  /// GDPR 同意状态。
  final int? gdprConsent;

  /// CCPA Do-Not-Sell 标记。
  final int? doNotSell;

  /// PA 个性化广告同意状态。
  final int? paConsent;

  /// 转为仅包含非空字段的映射；全为空时返回 `null`。
  Map<String, int>? toMap() {
    final map = <String, int>{
      'childDirected': ?childDirected,
      'gdprConsent': ?gdprConsent,
      'doNotSell': ?doNotSell,
      'paConsent': ?paConsent,
    };
    return map.isEmpty ? null : map;
  }
}

/// Pangle 原生初始化返回的 SDK 版本与聚合状态信息。
class PangleInitializationInfo {
  /// 创建初始化结果信息。
  const PangleInitializationInfo({
    this.sdkVersion,
    this.mediationVersion,
    this.isMediationWorkable = false,
  });

  /// Pangle SDK 版本号。
  final String? sdkVersion;

  /// Pangle Mediation 聚合版本号。
  final String? mediationVersion;

  /// 当前聚合模块是否可用。
  final bool isMediationWorkable;

  /// 从原生返回字典解析初始化信息。
  factory PangleInitializationInfo.fromMap(Map<Object?, Object?>? map) {
    if (map == null) {
      return const PangleInitializationInfo();
    }
    return PangleInitializationInfo(
      sdkVersion: pangleTrimmedString(map['sdkVersion']),
      mediationVersion: pangleTrimmedString(map['mediationVersion']),
      isMediationWorkable: map['isMediationWorkable'] == true,
    );
  }
}

/// [PanglePlatform.showDebugger] 的返回结果。
class PangleDebuggerResult {
  /// 创建调试面板启动结果。
  const PangleDebuggerResult({required this.supported, this.message});

  /// 当前构建是否链接了调试套件并成功打开。
  final bool supported;

  /// 附加提示或不可用说明。
  final String? message;

  /// 从原生返回字典解析调试结果。
  factory PangleDebuggerResult.fromMap(Map<Object?, Object?>? map) {
    return PangleDebuggerResult(
      supported: map?['supported'] == true,
      message: pangleTrimmedString(map?['message']),
    );
  }
}

/// Pangle 加载或展示阶段封装的异常对象。
class PangleAdError implements Exception {
  /// 创建 Pangle 异常对象。
  const PangleAdError(this.message, {this.code});

  /// 错误码（可选）。
  final int? code;

  /// 错误描述。
  final String message;

  @override
  String toString() => code == null
      ? 'PangleAdError($message)'
      : 'PangleAdError($code, $message)';
}

/// 去除首尾空白并在空串时返回 `null`（包内辅助方法）。
String? pangleTrimmedString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// CloudX 加载、展示或初始化失败的统一异常对象。
class CloudXAdError implements Exception {
  /// 创建 CloudX 异常。
  const CloudXAdError(this.message, {this.code, this.codeName});

  /// SDK 上报的数字错误码（如有）。
  final int? code;

  /// SDK 错误码枚举名（如 `NO_FILL`）。
  final String? codeName;

  /// 错误描述信息。
  final String message;

  @override
  String toString() => code == null
      ? 'CloudXAdError($message)'
      : 'CloudXAdError(${codeName == null ? code : '$codeName[$code]'}: $message)';
}

/// 将 CloudX 上报的美元收益（支持数字或字符串）换算为 micros（`raw * 1e6`）。
///
/// 合法的 `0` 保留返回 `0.0`；`null`、空字符串、负数、`NaN` 与 `Infinity` 返回 `null`。
double? parseCloudXRevenueMicros(Object? raw) {
  final double? parsed;
  if (raw == null) {
    return null;
  } else if (raw is num) {
    parsed = raw.toDouble();
  } else if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    parsed = double.tryParse(trimmed);
  } else {
    return null;
  }

  if (parsed == null || !parsed.isFinite || parsed < 0) {
    return null;
  }
  if (parsed == 0) {
    return 0.0;
  }
  return parsed * 1000000.0;
}

/// 去除首尾空白并在空串时返回 `null`（包内辅助方法）。
String? cloudXNormalizedString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// CloudX 初始化前转发的可选隐私合规配置。
///
/// 为空字段保持原生默认行为，插件内部不硬编码任何合规同意值。
class CloudXPrivacyConfig {
  /// 创建隐私合规配置。
  const CloudXPrivacyConfig({this.hasUserConsent, this.doNotSell});

  /// 是否获得用户广告隐私授权。
  final bool? hasUserConsent;

  /// CCPA Do-Not-Sell 状态。
  final bool? doNotSell;
}

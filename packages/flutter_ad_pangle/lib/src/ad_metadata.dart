/// 解析 Pangle 原生上报的收益字段（单位元）并统一换算为 micros（`raw * 1e6`）。
///
/// 拒绝 `null`、空字符串、负数、`NaN` 和 `Infinity`；合法的 `0` 返回 `0.0`。
double? parsePangleRevenueMicros(Object? raw) {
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

/// 将动态字段解析为整型（包内辅助方法）。
int? pangleParseInt(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

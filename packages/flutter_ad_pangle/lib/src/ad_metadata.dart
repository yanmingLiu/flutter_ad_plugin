part of '../flutter_ad_pangle.dart';

/// Parses a raw native `revenue` (`num` or `String`) into micros (`raw * 1e6`).
///
/// Rejects `null`, empty strings, negative numbers, `NaN`, and `Infinity`.
/// Valid `0` returns `0.0`. Conversion happens only once here in Dart.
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

String? _trimmedString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

int? _parseInt(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

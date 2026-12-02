part of '../flutter_ad_cloudx.dart';

/// Normalized error surfaced by CloudX load, show, or initialization.
class CloudXAdError implements Exception {
  const CloudXAdError(this.message, {this.code, this.codeName});

  /// Numeric CloudX error code when the SDK reported one.
  final int? code;

  /// CloudX's own name for [code], such as `NO_FILL`.
  final String? codeName;

  final String message;

  @override
  String toString() => code == null
      ? 'CloudXAdError($message)'
      : 'CloudXAdError(${codeName == null ? code : '$codeName[$code]'}: $message)';
}

/// Parses a raw CloudX revenue value into micros (`raw * 1e6`).
///
/// CloudX reports revenue in USD. A valid `0` is preserved; `null`, empty
/// strings, negative numbers, `NaN`, and `Infinity` return `null`.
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

String? _normalizedString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// Optional privacy values forwarded to the CloudX SDK before initialization.
///
/// A null field is left untouched; no consent value is hardcoded by this
/// package. CloudX also reads IAB TCF/GPP/US Privacy strings written by the
/// host's CMP.
class CloudXPrivacyConfig {
  const CloudXPrivacyConfig({this.hasUserConsent, this.doNotSell});

  final bool? hasUserConsent;
  final bool? doNotSell;
}

part of '../flutter_ad_pangle.dart';

/// Default MethodChannel name shared with native iOS and Android plugins.
const String pangleMethodChannelName = 'flutter_ad_pangle/methods';

/// Default EventChannel name shared with native iOS and Android plugins.
const String pangleEventChannelName = 'flutter_ad_pangle/events';

/// Optional privacy configuration forwarded to Pangle SDK initialization.
///
/// All fields are nullable so unset fields leave native SDK defaults untouched
/// and no consent value is ever hardcoded.
class PanglePrivacyConfig {
  const PanglePrivacyConfig({
    this.childDirected,
    this.gdprConsent,
    this.doNotSell,
    this.paConsent,
  });

  final int? childDirected;
  final int? gdprConsent;
  final int? doNotSell;
  final int? paConsent;

  /// Returns a map containing only non-null fields, or `null` if empty.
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

/// Metadata returned by native Pangle SDK initialization.
class PangleInitializationInfo {
  const PangleInitializationInfo({
    this.sdkVersion,
    this.mediationVersion,
    this.isMediationWorkable = false,
  });

  final String? sdkVersion;
  final String? mediationVersion;
  final bool isMediationWorkable;

  factory PangleInitializationInfo.fromMap(Map<Object?, Object?>? map) {
    if (map == null) {
      return const PangleInitializationInfo();
    }
    return PangleInitializationInfo(
      sdkVersion: _trimmedString(map['sdkVersion']),
      mediationVersion: _trimmedString(map['mediationVersion']),
      isMediationWorkable: map['isMediationWorkable'] == true,
    );
  }
}

/// Result returned by [PanglePlatform.showDebugger].
class PangleDebuggerResult {
  const PangleDebuggerResult({required this.supported, this.message});

  final bool supported;
  final String? message;

  factory PangleDebuggerResult.fromMap(Map<Object?, Object?>? map) {
    return PangleDebuggerResult(
      supported: map?['supported'] == true,
      message: _trimmedString(map?['message']),
    );
  }
}

/// Normalized error surfaced by Pangle load or show operations.
class PangleAdError implements Exception {
  const PangleAdError(this.message, {this.code});

  final int? code;
  final String message;

  @override
  String toString() => code == null
      ? 'PangleAdError($message)'
      : 'PangleAdError($code, $message)';
}

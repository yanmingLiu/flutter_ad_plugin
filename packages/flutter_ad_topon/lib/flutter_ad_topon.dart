/// TopOn SDK initialization and adapter registration.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:secmtp_sdk/at_index.dart';

import 'package:flutter_ad_core/models.dart';
import 'package:flutter_ad_core/platform.dart';

export 'package:flutter_ad_core/flutter_ad_core.dart';

part 'src/options.dart';
part 'src/ad_callbacks.dart';
part 'src/adapters.dart';
part 'src/ad_views.dart';

/// TopOn platform bundle.
///
/// TopOn installs a process-global MethodChannel handler, so only one live
/// [TopOnPlatform] may exist per process.
class TopOnPlatform implements AdPlatform {
  TopOnPlatform({
    required this.appId,
    required this.appKey,
    this.debugKey,
    this.logEnabled = false,
    AppLogger? logger,
  }) : _logger = logger ?? log {
    if (appId.trim().isEmpty) {
      throw ArgumentError.value(appId, 'appId', 'TopOn app id is required');
    }
    if (appKey.trim().isEmpty) {
      throw ArgumentError.value(appKey, 'appKey', 'TopOn app key is required');
    }
    if (_active != null) {
      throw StateError(
        'Only one live TopOnPlatform is supported per process because '
        'secmtp_sdk installs a process-global MethodChannel handler.',
      );
    }

    _active = this;
    _eventHub = TopOnEventHub(logger: _logger);
  }

  static TopOnPlatform? _active;
  static const _debuggerChannel = MethodChannel('flutter_ad_topon/debugger');

  final String appId;
  final String appKey;
  final String? debugKey;
  final bool logEnabled;
  final AppLogger _logger;
  late final TopOnEventHub _eventHub;

  /// Opens the TopOn Debugger UI when a debug key is configured.
  Future<void> showDebugger() {
    final key = debugKey?.trim();
    if (key == null || key.isEmpty) {
      throw StateError('TopOn debugKey is required to open the Debugger UI.');
    }
    return _debuggerChannel.invokeMethod<void>('open', key);
  }

  /// Releases the host show session after confirming this ad was dismissed.
  ///
  /// The placement remains reserved until the SDK sends a terminal event.
  bool recoverDismissedShow(String placementId) =>
      _eventHub.recoverDismissedShow(placementId);

  @override
  AdSource get source => AdSource.topon;

  @override
  Future<void> init() async {
    _eventHub.install();
    final configureLogging = ATInitManger.setLogEnabled(logEnabled: logEnabled);
    if (defaultTargetPlatform == TargetPlatform.android) {
      // secmtp_sdk 1.0.18 applies the setting on Android without replying.
      unawaited(
        configureLogging.then<void>(
          (_) {},
          onError: (Object error, StackTrace stackTrace) {
            _logger.v('[topon] Failed to set SDK logging: $error');
          },
        ),
      );
    } else {
      await configureLogging;
    }
    final result = await ATInitManger.initSDK(
      appidStr: appId,
      appidkeyStr: appKey,
    );
    // Android acknowledges the init call with an empty string; iOS returns
    // 'succeed' or an error description through the same success channel.
    if (result.isNotEmpty && result != 'succeed') {
      throw StateError('TopOn initialization failed: $result');
    }
  }

  @override
  List<FullscreenAdAdapter> get fullscreenAdapters => [
    TopOnFullscreenAdapter(
      type: AdType.open,
      eventHub: _eventHub,
      logger: _logger,
    ),
    TopOnFullscreenAdapter(
      type: AdType.interstitial,
      eventHub: _eventHub,
      logger: _logger,
    ),
    TopOnFullscreenAdapter(
      type: AdType.rewarded,
      eventHub: _eventHub,
      logger: _logger,
    ),
  ];

  @override
  List<InlineAdAdapter> get inlineAdapters => [
    TopOnBannerAdapter(eventHub: _eventHub, logger: _logger),
    TopOnNativeAdapter(eventHub: _eventHub, logger: _logger),
  ];

  @override
  Widget? bannerWidget(Object ad) {
    return ad is TopOnBannerHandle ? TopOnBannerView(handle: ad) : null;
  }

  @override
  Widget? nativeWidget(Object ad, {double height = 280, bool expand = false}) {
    return ad is TopOnNativeHandle
        ? TopOnNativeView(handle: ad, height: height, expand: expand)
        : null;
  }

  @override
  void dispose() {
    _eventHub.dispose();
    if (identical(_active, this)) _active = null;
  }
}

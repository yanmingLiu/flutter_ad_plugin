/// CloudX（cloudx_flutter）聚合平台适配器库。
library;

import 'dart:async';

import 'package:cloudx_flutter/cloudx.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';

import 'src/ad_callbacks.dart';
import 'src/configuration.dart';
import 'src/fullscreen_adapter.dart';
import 'src/gateway.dart';

export 'package:flutter_ad_core/flutter_ad_core.dart';

export 'src/ad_callbacks.dart' show CloudXAdHandle;
export 'src/configuration.dart'
    show CloudXAdError, CloudXPrivacyConfig, parseCloudXRevenueMicros;
export 'src/gateway.dart' show CloudXGateway;

/// CloudX 平台装配单元（目前支持插屏与激励视频）。
///
/// 原生监听为进程全局注册，同一进程仅允许存在一个活跃的 [CloudXPlatform]。
class CloudXPlatform implements AdPlatform {
  /// 创建 CloudX 平台实例；测试可通过 [gateway] 注入模拟网关。
  CloudXPlatform({
    required this.appKey,
    this.logEnabled = false,
    this.privacy,
    this.lateRevenueRetention = const Duration(seconds: 30),
    this.displayWatchdog = const Duration(seconds: 10),
    @visibleForTesting CloudXGateway? gateway,
    AppLogger? logger,
  }) : _logger = logger ?? log {
    if (appKey.trim().isEmpty) {
      throw ArgumentError.value(appKey, 'appKey', 'CloudX app key is required');
    }
    if (lateRevenueRetention.isNegative) {
      throw ArgumentError.value(
        lateRevenueRetention,
        'lateRevenueRetention',
        'Retention duration must not be negative',
      );
    }
    if (displayWatchdog <= Duration.zero) {
      throw ArgumentError.value(
        displayWatchdog,
        'displayWatchdog',
        'Display watchdog must be positive',
      );
    }
    if (_active != null) {
      throw StateError(
        'Only one live CloudXPlatform is supported per process because '
        'cloudx_flutter installs process-global interstitial/rewarded listeners.',
      );
    }

    _active = this;
    _gateway = gateway ?? const NativeCloudXGateway();
    _eventHub = CloudXEventHub(
      gateway: _gateway,
      lateRevenueRetention: lateRevenueRetention,
      displayWatchdog: displayWatchdog,
      logger: _logger,
    );
  }

  static CloudXPlatform? _active;

  /// CloudX App Key。
  final String appKey;

  /// 是否开启原生调试日志。
  final bool logEnabled;

  /// 可选隐私合规设置。
  final CloudXPrivacyConfig? privacy;

  /// 关闭展示后保留句柄用于接收迟到收益的时间窗口。
  final Duration lateRevenueRetention;

  /// 展示启动看门狗超时时长。
  final Duration displayWatchdog;

  final AppLogger _logger;
  late final CloudXGateway _gateway;
  late final CloudXEventHub _eventHub;

  AdInitializationStatus _initializationStatus = const AdInitializationStatus(
    state: AdInitializationState.notStarted,
  );
  String? _sdkVersion;
  Future<void>? _initializing;
  bool _disposed = false;

  /// 最近一次 SDK 初始化状态快照。
  AdInitializationStatus get initializationStatus => _initializationStatus;

  /// 最近一次初始化成功后读取到的原生 SDK 版本号。
  String? get sdkVersion => _sdkVersion;

  @override
  AdSource get source => AdSource.cloudx;

  @override
  Future<void> init() async {
    if (_disposed) {
      throw StateError(
        'CloudXPlatform has been disposed and cannot be reused.',
      );
    }
    if (_initializationStatus.isSuccess) return;
    final pending = _initializing;
    if (pending != null) return pending;

    final future = _performInit();
    _initializing = future;
    try {
      await future;
    } finally {
      if (identical(_initializing, future)) _initializing = null;
    }
  }

  Future<void> _performInit() async {
    _initializationStatus = const AdInitializationStatus(
      state: AdInitializationState.initializing,
    );
    _eventHub.install();
    _gateway.setMinLogLevel(
      logEnabled ? CloudXLogLevel.verbose : CloudXLogLevel.none,
    );

    final privacy = this.privacy;
    if (privacy?.hasUserConsent != null) {
      _gateway.setHasUserConsent(privacy!.hasUserConsent);
    }
    if (privacy?.doNotSell != null) {
      _gateway.setDoNotSell(privacy!.doNotSell);
    }

    try {
      final result = await _gateway.initialize(appKey: appKey);
      if (_disposed) {
        throw StateError('CloudXPlatform was disposed during initialization.');
      }
      if (!result.success) {
        throw CloudXAdError(
          result.message ?? 'CloudX initialization failed',
          code: result.errorCode,
          codeName: result.errorCodeName,
        );
      }

      try {
        _sdkVersion = cloudXNormalizedString(await _gateway.getVersion());
      } catch (_) {
        // 版本号仅用于诊断，读取失败不阻塞初始化流程。
      }
      _initializationStatus = const AdInitializationStatus(
        state: AdInitializationState.succeeded,
      );
    } catch (error) {
      if (!_disposed) {
        _initializationStatus = AdInitializationStatus(
          state: AdInitializationState.failed,
          error: error,
        );
      }
      rethrow;
    }
  }

  /// 在确认原生广告界面已关闭但未收到隐藏回调时，主动释放宿主展示会话。
  bool recoverDismissedShow() => _eventHub.recoverDismissedShow();

  /// 打开 CloudX 原生 Mediation Debugger 调试面板。
  Future<bool> showDebugger() async {
    if (_disposed) {
      throw StateError('CloudXPlatform has been disposed.');
    }
    return _gateway.showMediationDebugger();
  }

  @override
  List<FullscreenAdAdapter> get fullscreenAdapters => [
    CloudXFullscreenAdapter(
      type: AdType.interstitial,
      eventHub: _eventHub,
      logger: _logger,
    ),
    CloudXFullscreenAdapter(
      type: AdType.rewarded,
      eventHub: _eventHub,
      logger: _logger,
    ),
  ];

  @override
  List<InlineAdAdapter> get inlineAdapters => const [];

  @override
  Widget? bannerWidget(Object ad) => null;

  @override
  Widget? nativeWidget(Object ad, {double height = 280, bool expand = false}) =>
      null;

  @override
  void dispose() {
    if (_disposed) {
      if (identical(_active, this)) _active = null;
      return;
    }
    _disposed = true;
    _initializing = null;
    _sdkVersion = null;
    _initializationStatus = const AdInitializationStatus(
      state: AdInitializationState.notStarted,
    );
    _eventHub.dispose();
    if (identical(_active, this)) _active = null;
  }
}

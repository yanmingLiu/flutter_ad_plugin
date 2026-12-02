part of '../flutter_ad_pangle.dart';

/// Handle representing one loaded Pangle ad instance isolated by [adHandle].
class PangleAdHandle {
  PangleAdHandle({
    required this.adHandle,
    required this.type,
    required this.slotId,
    this.loadedNetwork,
    this.estimatedRevenue,
    this.loadedCurrency,
  });

  final String adHandle;
  final AdType type;
  final String slotId;
  final String? loadedNetwork;
  final double? estimatedRevenue;
  final String? loadedCurrency;

  String? _latestNetwork;
  void Function(AdRawCallback callback)? onCallback;
  VoidCallback? onAdShowed;
  VoidCallback? onClosed;
  void Function()? _onDismissedComplete;
  void Function(int? code, String? message)? _onShowFailedComplete;

  bool showed = false;
  bool dismissed = false;
  bool paid = false;
  bool rewarded = false;
  bool showFailed = false;
  bool disposed = false;
  Timer? _retentionTimer;

  /// Uses the current SDK callback network when present, then falls back to
  /// the latest network already known for this ad handle.
  String? _effectiveNetwork(Object? eventNetwork) {
    final trimmed = _trimmedString(eventNetwork);
    if (trimmed != null) {
      _latestNetwork = trimmed;
    }
    return _latestNetwork ?? loadedNetwork;
  }

  void _attachShow({
    required void Function(AdRawCallback callback)? onCallback,
    required VoidCallback? onAdShowed,
    required VoidCallback? onClosed,
    required void Function() onDismissedComplete,
    required void Function(int? code, String? message) onShowFailedComplete,
  }) {
    this.onCallback = onCallback;
    this.onAdShowed = onAdShowed;
    this.onClosed = onClosed;
    _onDismissedComplete = onDismissedComplete;
    _onShowFailedComplete = onShowFailedComplete;
  }

  void _emitShowed(Object? eventNetwork) {
    if (disposed || dismissed || showFailed || showed) return;
    showed = true;
    onAdShowed?.call();
    onCallback?.call(AdShowedCallback(this, _effectiveNetwork(eventNetwork)));
  }

  void _emitClicked(Object? eventNetwork) {
    if (disposed || dismissed || showFailed) return;
    onCallback?.call(AdClickedCallback(this, _effectiveNetwork(eventNetwork)));
  }

  void _emitPaid({
    required Object? rawRevenue,
    required Object? rawCurrency,
    required Object? eventNetwork,
  }) {
    if (disposed || showFailed || paid) return;
    final valueMicros = parsePangleRevenueMicros(rawRevenue);
    final currency = _trimmedString(rawCurrency);
    if (valueMicros == null || valueMicros < 0 || currency == null) {
      return;
    }
    paid = true;
    onCallback?.call(
      AdPaidCallback(
        this,
        valueMicros,
        currency,
        _effectiveNetwork(eventNetwork),
        estimatedRevenue: estimatedRevenue,
      ),
    );
  }

  void _emitRewarded({
    required Object? rawAmount,
    required Object? rawName,
    required Object? eventNetwork,
  }) {
    if (disposed || dismissed || showFailed || rewarded) return;
    rewarded = true;
    final amount = _parseInt(rawAmount) ?? 0;
    final label = _trimmedString(rawName);
    onCallback?.call(
      AdRewardedCallback(this, amount, label, _effectiveNetwork(eventNetwork)),
    );
  }

  void _emitDismissed(Object? eventNetwork) {
    if (disposed || dismissed || showFailed) return;
    dismissed = true;
    onClosed?.call();
    onCallback?.call(AdClosedCallback(this, _effectiveNetwork(eventNetwork)));
    final complete = _onDismissedComplete;
    _onDismissedComplete = null;
    _onShowFailedComplete = null;
    complete?.call();
  }

  void _emitShowFailed({
    required int? errorCode,
    required String? errorMessage,
    required Object? eventNetwork,
  }) {
    if (disposed || showFailed || dismissed) return;
    showFailed = true;
    onCallback?.call(
      AdShowFailedCallback(
        this,
        errorCode,
        errorMessage,
        _effectiveNetwork(eventNetwork),
      ),
    );
    final complete = _onShowFailedComplete;
    _onDismissedComplete = null;
    _onShowFailedComplete = null;
    complete?.call(errorCode, errorMessage);
  }

  void _clearContext() {
    disposed = true;
    _retentionTimer?.cancel();
    _retentionTimer = null;
    onCallback = null;
    onAdShowed = null;
    onClosed = null;
    _onDismissedComplete = null;
    _onShowFailedComplete = null;
  }
}

/// Manages Pangle `MethodChannel`/`EventChannel` communication and routes
/// events strictly by `adHandle`.
class PangleEventHub {
  PangleEventHub({
    required MethodChannel methodChannel,
    required EventChannel eventChannel,
    required this.lateRevenueRetention,
    AppLogger? logger,
  }) : _methodChannel = methodChannel,
       _eventChannel = eventChannel,
       _logger = logger ?? log;

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final Duration lateRevenueRetention;
  final AppLogger _logger;

  final Map<String, PangleAdHandle> _handles = {};
  StreamSubscription<dynamic>? _subscription;
  int _nextHandleSequence = 0;
  bool _disposed = false;

  bool get isDisposed => _disposed;

  /// Whether [adHandle] still has an active or retained routing context.
  @visibleForTesting
  bool hasHandle(String adHandle) => _handles.containsKey(adHandle);

  String nextHandleId(AdType type) =>
      'pangle_${type.name}_${++_nextHandleSequence}';

  void install() {
    if (_disposed || _subscription != null) return;
    _subscription = _eventChannel.receiveBroadcastStream().listen(
      _onEvent,
      onError: (Object error, StackTrace stackTrace) {
        _logger.v('[pangle] event stream error: $error');
      },
    );
  }

  Future<Map<String, dynamic>?> invokeLoadAd({
    required String adHandle,
    required AdType type,
    required String slotId,
    required Duration timeout,
  }) {
    return _methodChannel
        .invokeMapMethod<String, dynamic>('loadAd', <String, Object?>{
          'adHandle': adHandle,
          'adType': type.name,
          'slotId': slotId,
          'timeoutMs': timeout.inMilliseconds,
        });
  }

  Future<bool> isReady(String adHandle) async {
    final ready = await _methodChannel.invokeMethod<bool>(
      'isReady',
      <String, Object?>{'adHandle': adHandle},
    );
    return ready == true;
  }

  Future<bool> showAd(String adHandle, AdType type) async {
    final started = await _methodChannel.invokeMethod<bool>(
      'showAd',
      <String, Object?>{'adHandle': adHandle, 'adType': type.name},
    );
    return started == true;
  }

  void register(PangleAdHandle handle) {
    if (_disposed || handle.disposed) return;
    _handles[handle.adHandle] = handle;
  }

  void disposeHandleById(String adHandle) {
    final handle = _handles.remove(adHandle);
    handle?._clearContext();
    if (!_disposed) {
      unawaited(
        _methodChannel
            .invokeMethod<void>('disposeAd', <String, Object?>{
              'adHandle': adHandle,
            })
            .catchError((_) {}),
      );
    }
  }

  void disposeHandle(PangleAdHandle handle) {
    if (handle.disposed && !_handles.containsKey(handle.adHandle)) return;
    disposeHandleById(handle.adHandle);
  }

  void _retainForLateRevenue(PangleAdHandle handle) {
    if (_disposed || handle.disposed) return;
    if (lateRevenueRetention <= Duration.zero) {
      disposeHandle(handle);
      return;
    }
    handle._retentionTimer?.cancel();
    handle._retentionTimer = Timer(lateRevenueRetention, () {
      if (identical(_handles[handle.adHandle], handle)) {
        disposeHandle(handle);
      }
    });
  }

  void _onEvent(dynamic rawEvent) {
    if (_disposed || rawEvent is! Map) return;
    final adHandle = _trimmedString(rawEvent['adHandle']);
    final eventName = _trimmedString(rawEvent['event']);
    if (adHandle == null || eventName == null) return;

    final handle = _handles[adHandle];
    if (handle == null || handle.disposed) return;

    switch (eventName) {
      case 'showed':
        handle._emitShowed(rawEvent['network']);
        break;
      case 'clicked':
        handle._emitClicked(rawEvent['network']);
        break;
      case 'paid':
        handle._emitPaid(
          rawRevenue: rawEvent['revenue'],
          rawCurrency: rawEvent['currency'],
          eventNetwork: rawEvent['network'],
        );
        break;
      case 'rewarded':
        handle._emitRewarded(
          rawAmount: rawEvent['rewardAmount'],
          rawName: rawEvent['rewardName'],
          eventNetwork: rawEvent['network'],
        );
        break;
      case 'rewardFailed':
        _logger.v(
          '[pangle] rewardFailed handle=$adHandle '
          'code=${rawEvent['errorCode']} msg=${rawEvent['errorMessage']}',
        );
        break;
      case 'dismissed':
        final wasDismissed = handle.dismissed || handle.showFailed;
        handle._emitDismissed(rawEvent['network']);
        if (!wasDismissed) {
          _retainForLateRevenue(handle);
        }
        break;
      case 'showFailed':
        handle._emitShowFailed(
          errorCode: _parseInt(rawEvent['errorCode']),
          errorMessage: _trimmedString(rawEvent['errorMessage']),
          eventNetwork: rawEvent['network'],
        );
        disposeHandle(handle);
        break;
      default:
        break;
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_subscription?.cancel());
    _subscription = null;

    final handles = List<PangleAdHandle>.of(_handles.values);
    _handles.clear();
    for (final handle in handles) {
      final failComplete = handle._onShowFailedComplete;
      handle._clearContext();
      failComplete?.call(null, 'PanglePlatform disposed');
    }

    unawaited(
      _methodChannel
          .invokeMethod<void>('disposeAll', const <String, Object?>{})
          .catchError((_) {}),
    );
  }
}

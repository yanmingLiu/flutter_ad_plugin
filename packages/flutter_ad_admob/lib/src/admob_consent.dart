import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// AdMob UMP 调试地理区域模拟选项（仅配合测试设备哈希 ID 生效）。
enum AdmobConsentDebugGeography {
  /// 关闭地理模拟，使用真实地区。
  disabled,

  /// 模拟位于受 GDPR 管制的欧洲经济区（EEA）。
  eea,

  /// 模拟位于受美国州级隐私法规管制的地区。
  regulatedUsState,

  /// 模拟位于无特定管制的其他地区。
  other,
}

/// UMP 同意流程操作异常或表单错误。
class AdmobConsentError implements Exception {
  /// 创建 UMP 同意错误对象。
  const AdmobConsentError({required this.code, required this.message});

  /// 原生平台或 Flutter 插件返回的错误码（`0` 表示通用或通道异常）。
  final int code;

  /// 错误描述信息。
  final String message;

  @override
  String toString() => 'AdmobConsentError(code: $code, message: $message)';
}

/// 单次 UMP 同意同步（[AdmobConsent.gatherConsent]）的执行结果。
class AdmobConsentResult {
  /// 创建同意流程结果快照。
  const AdmobConsentResult({
    required this.canRequestAds,
    required this.isPrivacyOptionsRequired,
    this.error,
  });

  /// 当前是否满足广告初始化与请求条件（来自 `ConsentInformation.canRequestAds()`）。
  final bool canRequestAds;

  /// 是否需要在宿主设置页展示“隐私设置”重选入口。
  final bool isPrivacyOptionsRequired;

  /// 后台同步或表单展示期间发生的错误；成功完成时为 `null`。
  final AdmobConsentError? error;

  /// 本次同意流程是否在无报错情况下完成。
  bool get isSuccess => error == null;
}

/// 隔离 `google_mobile_ads` UMP 单例调用的网关接口，便于单元测试注入假实现。
@visibleForTesting
abstract interface class AdmobConsentGateway {
  /// 查询本地缓存的是否可请求广告状态（毫秒级返回，不发起网络请求）。
  Future<bool> canRequestAds();

  /// 查询是否要求宿主展示“隐私设置”入口。
  Future<PrivacyOptionsRequirementStatus> getPrivacyOptionsRequirementStatus();

  /// 向 Google UMP 服务端请求最新的同意状态；成功返回 `null`。
  Future<FormError?> requestConsentInfoUpdate(ConsentRequestParameters params);

  /// 在需要时加载并展示用户同意表单；关闭或无需展示时返回 `null`。
  Future<FormError?> loadAndShowConsentFormIfRequired();

  /// 打开隐私设置表单供用户修改同意选项。
  Future<FormError?> showPrivacyOptionsForm();

  /// 重置 UMP 本地缓存（仅限测试调试）。
  Future<void> reset();
}

class _NativeAdmobConsentGateway implements AdmobConsentGateway {
  const _NativeAdmobConsentGateway();

  @override
  Future<bool> canRequestAds() => ConsentInformation.instance.canRequestAds();

  @override
  Future<PrivacyOptionsRequirementStatus>
  getPrivacyOptionsRequirementStatus() =>
      ConsentInformation.instance.getPrivacyOptionsRequirementStatus();

  @override
  Future<FormError?> requestConsentInfoUpdate(ConsentRequestParameters params) {
    final completer = Completer<FormError?>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      params,
      () {
        if (!completer.isCompleted) completer.complete(null);
      },
      (error) {
        if (!completer.isCompleted) completer.complete(error);
      },
    );
    return completer.future;
  }

  @override
  Future<FormError?> loadAndShowConsentFormIfRequired() async {
    FormError? result;
    await ConsentForm.loadAndShowConsentFormIfRequired((error) {
      result = error;
    });
    return result;
  }

  @override
  Future<FormError?> showPrivacyOptionsForm() async {
    FormError? result;
    await ConsentForm.showPrivacyOptionsForm((error) {
      result = error;
    });
    return result;
  }

  @override
  Future<void> reset() => ConsentInformation.instance.reset();
}

/// Google UMP（User Messaging Platform）同意流程轻量封装。
///
/// 仅在宿主接入 `flutter_ad_admob` 时使用；采用官方推荐的**双轨并发模式**：
/// 1. 先立即发起 `requestConsentInfoUpdate()` 同步最新同意状态；
/// 2. 在更新返回前随即检查一次 `canRequestAds()`，已通过上一次会话缓存的用户 0 阻塞立即放行；
/// 3. 待更新及按需表单关闭后再次复查 `canRequestAds()` 并去重触发。
class AdmobConsent {
  /// 创建 UMP 同意管理器；可选传入儿童标记与调试地理配置。
  AdmobConsent({
    this.tagForUnderAgeOfConsent,
    this.debugGeography,
    this.testDeviceHashedIds = const [],
    AppLogger? logger,
    @visibleForTesting AdmobConsentGateway? gateway,
  }) : _logger = logger ?? log,
       _gateway = gateway ?? const _NativeAdmobConsentGateway();

  /// 是否标记为未达法定同意年龄（对应 UMP `tagForUnderAgeOfConsent`）。
  final bool? tagForUnderAgeOfConsent;

  /// 可选调试模拟地理区域（需配合 [testDeviceHashedIds] 生效）。
  final AdmobConsentDebugGeography? debugGeography;

  /// UMP 测试设备哈希 ID 列表（可在原生 Logcat / Xcode 日志中查看）。
  final List<String> testDeviceHashedIds;

  final AppLogger _logger;
  final AdmobConsentGateway _gateway;

  final ValueNotifier<bool> _privacyOptionsRequired = ValueNotifier<bool>(
    false,
  );
  bool _isShowingForm = false;
  bool _adStartDispatched = false;
  Future<void>? _activeForm;
  Future<AdmobConsentResult>? _inFlightGather;

  /// 是否需要在设置/菜单页面展示“隐私设置（查看协议）”入口的响应式状态（如欧盟地区）。
  ///
  /// 每次调用 [isPrivacyOptionsRequired]、[gatherConsent] 或 [reset] 后会自动刷新。
  ValueListenable<bool> get privacyOptionsRequired => _privacyOptionsRequired;

  /// 当前是否正在展示 UMP 同意或隐私设置表单。
  ///
  /// 若宿主需要避免广告遮挡 UMP 表单，可检查此标记。
  bool get isShowingForm => _isShowingForm;

  /// 当前会话是否已经触发过 `onCanRequestAds` 启动回调。
  bool get hasTriggeredAdStart => _adStartDispatched;

  /// 查询当前是否满足广告请求前提。
  Future<bool> canRequestAds() => _gateway.canRequestAds();

  /// 查询设置页是否需要向用户展示“隐私设置”入口，并同步刷新 [privacyOptionsRequired]。
  Future<bool> isPrivacyOptionsRequired() async {
    final status = await _gateway.getPrivacyOptionsRequirementStatus();
    final required = status == PrivacyOptionsRequirementStatus.required;
    _privacyOptionsRequired.value = required;
    return required;
  }

  /// 执行 UMP 双轨同意收集流程。
  ///
  /// - 轨道 1：先发起 `requestConsentInfoUpdate()`（不等待完成），随即检查一次
  ///   `canRequestAds()`；若上一次会话已缓存授权则返回 `true`，立刻触发一次 [onCanRequestAds]。
  /// - 轨道 2：等待状态更新并在需要时展示同意表单；结束后再次检查 `canRequestAds()`，
  ///   若为 `true` 且此前尚未触发，再补触发一次 [onCanRequestAds]。
  ///
  /// 并发重复调用会复用同一个进行中的 [Future]，且 [onCanRequestAds] 在调用
  /// [reset] 前最多只会触发一次。
  Future<AdmobConsentResult> gatherConsent({
    FutureOr<void> Function()? onCanRequestAds,
  }) {
    final pending = _inFlightGather;
    if (pending != null) return pending;

    final future = _gatherConsentInternal(onCanRequestAds: onCanRequestAds);
    _inFlightGather = future;
    future.whenComplete(() {
      if (identical(_inFlightGather, future)) {
        _inFlightGather = null;
      }
    });
    return future;
  }

  Future<AdmobConsentResult> _gatherConsentInternal({
    FutureOr<void> Function()? onCanRequestAds,
  }) async {
    Future<(FormError?, Object?)> runUpdate() async {
      try {
        final updateError = await _gateway.requestConsentInfoUpdate(
          _buildRequestParameters(),
        );
        return (updateError, null);
      } catch (caught) {
        return (null, caught);
      }
    }

    // 轨道 1：按 Google UMP 规范，必须先发起 requestConsentInfoUpdate()，
    // 紧接着立即检查一次 canRequestAds() 才可能对老用户快速放行。
    final updateFuture = runUpdate();
    final cachedCanRequest = await _safeCanRequestAds();
    if (cachedCanRequest) {
      _dispatchAdStartOnce(onCanRequestAds);
    }

    // 轨道 2：等待远程状态更新并在需要时展示表单。
    AdmobConsentError? error;
    final (updateError, updateException) = await updateFuture;
    if (updateException != null) {
      error = _mapException(updateException);
      _logger.e('[admob_ump] gatherConsent threw: $updateException');
    } else if (updateError != null) {
      error = _mapFormError(updateError);
      _logger.e(
        '[admob_ump] requestConsentInfoUpdate failed: ${error.code} ${error.message}',
      );
    } else {
      while (_activeForm != null) {
        await _activeForm;
      }
      try {
        final formError = await _withFormPresentationLock(
          _gateway.loadAndShowConsentFormIfRequired,
        );
        if (formError != null) {
          error = _mapFormError(formError);
          _logger.e(
            '[admob_ump] consent form error: ${error.code} ${error.message}',
          );
        }
      } catch (caught) {
        error = _mapException(caught);
        _logger.e('[admob_ump] gatherConsent threw: $caught');
      }
    }

    final finalCanRequest = await _safeCanRequestAds();
    if (finalCanRequest) {
      _dispatchAdStartOnce(onCanRequestAds);
    }
    final privacyRequired = await _safeIsPrivacyOptionsRequired();

    return AdmobConsentResult(
      canRequestAds: finalCanRequest,
      isPrivacyOptionsRequired: privacyRequired,
      error: error,
    );
  }

  /// 在设置页展示“隐私设置”重选表单；成功关闭返回 `null`，失败或已有表单展示时返回 [AdmobConsentError]。
  Future<AdmobConsentError?> showPrivacyOptionsForm() async {
    if (_isShowingForm || _activeForm != null) {
      return const AdmobConsentError(
        code: 0,
        message: 'A consent form is already being presented.',
      );
    }
    try {
      final formError = await _withFormPresentationLock(
        _gateway.showPrivacyOptionsForm,
      );
      if (formError == null) return null;
      final mapped = _mapFormError(formError);
      _logger.e(
        '[admob_ump] privacy options form error: ${mapped.code} ${mapped.message}',
      );
      return mapped;
    } catch (caught) {
      final mapped = _mapException(caught);
      _logger.e('[admob_ump] privacy options form threw: $caught');
      return mapped;
    }
  }

  Future<T> _withFormPresentationLock<T>(Future<T> Function() run) async {
    final completer = Completer<void>();
    _activeForm = completer.future;
    _isShowingForm = true;
    try {
      return await run();
    } finally {
      _isShowingForm = false;
      if (identical(_activeForm, completer.future)) {
        _activeForm = null;
      }
      if (!completer.isCompleted) {
        completer.complete();
      }
    }
  }

  /// 重置本地 UMP 同意缓存与启动触发状态（仅限开发联调使用）。
  Future<void> reset() async {
    await _gateway.reset();
    _adStartDispatched = false;
    _privacyOptionsRequired.value = false;
  }

  ConsentRequestParameters _buildRequestParameters() {
    final cleanedIds = testDeviceHashedIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    final hasDebug = debugGeography != null || cleanedIds.isNotEmpty;
    return ConsentRequestParameters(
      tagForUnderAgeOfConsent: tagForUnderAgeOfConsent,
      consentDebugSettings: hasDebug
          ? ConsentDebugSettings(
              debugGeography: switch (debugGeography) {
                AdmobConsentDebugGeography.disabled =>
                  DebugGeography.debugGeographyDisabled,
                AdmobConsentDebugGeography.eea =>
                  DebugGeography.debugGeographyEea,
                AdmobConsentDebugGeography.regulatedUsState =>
                  DebugGeography.debugGeographyRegulatedUsState,
                AdmobConsentDebugGeography.other =>
                  DebugGeography.debugGeographyOther,
                null => null,
              },
              testIdentifiers: cleanedIds.isEmpty ? null : cleanedIds,
            )
          : null,
    );
  }

  void _dispatchAdStartOnce(FutureOr<void> Function()? callback) {
    if (_adStartDispatched || callback == null) return;
    _adStartDispatched = true;
    unawaited(
      Future<void>.sync(callback).catchError((Object error, StackTrace stack) {
        _logger.e('[admob_ump] onCanRequestAds callback error: $error');
      }),
    );
  }

  Future<bool> _safeCanRequestAds() async {
    try {
      return await _gateway.canRequestAds();
    } catch (error) {
      _logger.e('[admob_ump] canRequestAds failed: $error');
      return false;
    }
  }

  Future<bool> _safeIsPrivacyOptionsRequired() async {
    try {
      return await isPrivacyOptionsRequired();
    } catch (error) {
      _logger.e(
        '[admob_ump] getPrivacyOptionsRequirementStatus failed: $error',
      );
      return false;
    }
  }

  static AdmobConsentError _mapFormError(FormError error) =>
      AdmobConsentError(code: error.errorCode, message: error.message);

  static AdmobConsentError _mapException(Object error) {
    if (error is PlatformException) {
      return AdmobConsentError(
        code: int.tryParse(error.code) ?? 0,
        message: error.message ?? error.code,
      );
    }
    return AdmobConsentError(code: 0, message: error.toString());
  }
}

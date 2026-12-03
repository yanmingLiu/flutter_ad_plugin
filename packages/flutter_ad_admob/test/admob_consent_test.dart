import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_ad_admob/flutter_ad_admob.dart';
// ignore: implementation_imports
import 'package:flutter_ad_admob/src/admob_consent.dart'
    show AdmobConsentGateway;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class _FakeConsentGateway implements AdmobConsentGateway {
  bool cachedCanRequestAds = false;
  PrivacyOptionsRequirementStatus privacyStatus =
      PrivacyOptionsRequirementStatus.notRequired;

  int updateCalls = 0;
  int formCalls = 0;
  int privacyFormCalls = 0;
  int resetCalls = 0;
  final List<String> callLog = [];

  ConsentRequestParameters? lastParams;
  Completer<FormError?>? pendingUpdate;
  Completer<FormError?>? pendingForm;
  Completer<FormError?>? pendingPrivacyForm;

  FormError? nextUpdateError;
  Object? nextUpdateException;
  FormError? nextFormError;
  bool? canRequestAdsAfterForm;
  FormError? nextPrivacyFormError;

  @override
  Future<bool> canRequestAds() async {
    callLog.add('canRequestAds');
    // 与 Google UMP 一致：当前会话未调用 requestConsentInfoUpdate 前始终返回 false。
    return updateCalls > 0 && cachedCanRequestAds;
  }

  @override
  Future<PrivacyOptionsRequirementStatus>
  getPrivacyOptionsRequirementStatus() async => privacyStatus;

  @override
  Future<FormError?> requestConsentInfoUpdate(
    ConsentRequestParameters params,
  ) async {
    callLog.add('requestConsentInfoUpdate');
    updateCalls += 1;
    lastParams = params;
    if (nextUpdateException != null) {
      throw nextUpdateException!;
    }
    if (pendingUpdate != null) {
      return pendingUpdate!.future;
    }
    return nextUpdateError;
  }

  @override
  Future<FormError?> loadAndShowConsentFormIfRequired() async {
    callLog.add('loadAndShowConsentFormIfRequired');
    formCalls += 1;
    if (pendingForm != null) {
      return pendingForm!.future;
    }
    if (canRequestAdsAfterForm case final updated?) {
      cachedCanRequestAds = updated;
    }
    return nextFormError;
  }

  @override
  Future<FormError?> showPrivacyOptionsForm() async {
    callLog.add('showPrivacyOptionsForm');
    privacyFormCalls += 1;
    if (pendingPrivacyForm != null) {
      return pendingPrivacyForm!.future;
    }
    return nextPrivacyFormError;
  }

  @override
  Future<void> reset() async {
    callLog.add('reset');
    resetCalls += 1;
    updateCalls = 0;
    cachedCanRequestAds = false;
    privacyStatus = PrivacyOptionsRequirementStatus.notRequired;
  }
}

void main() {
  test(
    'starts requestConsentInfoUpdate before canRequestAds and fast-starts ads without waiting for update completion',
    () async {
      final gateway = _FakeConsentGateway()
        ..cachedCanRequestAds = true
        ..privacyStatus = PrivacyOptionsRequirementStatus.notRequired
        ..pendingUpdate = Completer<FormError?>();
      final consent = AdmobConsent(gateway: gateway);

      // 未调用 requestConsentInfoUpdate 前，真机与假网关均返回 false。
      expect(await consent.canRequestAds(), isFalse);
      gateway.callLog.clear();

      var startedCount = 0;
      final future = consent.gatherConsent(
        onCanRequestAds: () {
          startedCount += 1;
        },
      );

      // 给微任务让位：应已先发起 requestConsentInfoUpdate，随即查询 canRequestAds 并立即放行。
      await Future<void>.delayed(Duration.zero);
      expect(gateway.callLog, ['requestConsentInfoUpdate', 'canRequestAds']);
      expect(startedCount, 1);
      expect(consent.hasTriggeredAdStart, isTrue);

      gateway.pendingUpdate!.complete(null);
      final result = await future;
      expect(result.isSuccess, isTrue);
      expect(result.canRequestAds, isTrue);
      expect(result.isPrivacyOptionsRequired, isFalse);
      // 更新及表单结束后不再重复触发。
      expect(startedCount, 1);
      expect(gateway.formCalls, 1);
    },
  );

  test(
    'first launch waits for consent form dismissal and updates isShowingForm',
    () async {
      final gateway = _FakeConsentGateway()
        ..cachedCanRequestAds = false
        ..privacyStatus = PrivacyOptionsRequirementStatus.required
        ..pendingForm = Completer<FormError?>();
      final consent = AdmobConsent(gateway: gateway);
      expect(consent.privacyOptionsRequired.value, isFalse);

      var startedCount = 0;
      final future = consent.gatherConsent(
        onCanRequestAds: () {
          startedCount += 1;
        },
      );

      await Future<void>.delayed(Duration.zero);
      expect(startedCount, 0);
      expect(consent.isShowingForm, isTrue);

      gateway.cachedCanRequestAds = true;
      gateway.pendingForm!.complete(null);
      final result = await future;

      expect(consent.isShowingForm, isFalse);
      expect(startedCount, 1);
      expect(result.isSuccess, isTrue);
      expect(result.canRequestAds, isTrue);
      expect(result.isPrivacyOptionsRequired, isTrue);
      expect(consent.privacyOptionsRequired.value, isTrue);

      await consent.reset();
      expect(consent.privacyOptionsRequired.value, isFalse);
    },
  );

  test(
    'maps FormError on update failure and avoids triggering ads until consent granted',
    () async {
      final gateway = _FakeConsentGateway()
        ..cachedCanRequestAds = false
        ..nextUpdateError = FormError(
          errorCode: 101,
          message: 'network offline',
        );
      final consent = AdmobConsent(gateway: gateway);

      var startedCount = 0;
      final failedResult = await consent.gatherConsent(
        onCanRequestAds: () {
          startedCount += 1;
        },
      );

      expect(startedCount, 0);
      expect(consent.hasTriggeredAdStart, isFalse);
      expect(failedResult.isSuccess, isFalse);
      expect(failedResult.canRequestAds, isFalse);
      expect(failedResult.error?.code, 101);
      expect(failedResult.error?.message, 'network offline');
      expect(gateway.formCalls, 0);

      // 网络恢复后重新同步并获得同意，仍可触发广告初始化。
      gateway
        ..nextUpdateError = null
        ..canRequestAdsAfterForm = true;
      final retryResult = await consent.gatherConsent(
        onCanRequestAds: () {
          startedCount += 1;
        },
      );
      expect(retryResult.isSuccess, isTrue);
      expect(retryResult.canRequestAds, isTrue);
      expect(startedCount, 1);
    },
  );

  test(
    'privacy options form tracks isShowingForm and maps errors cleanly',
    () async {
      final gateway = _FakeConsentGateway()
        ..privacyStatus = PrivacyOptionsRequirementStatus.required
        ..pendingPrivacyForm = Completer<FormError?>();
      final consent = AdmobConsent(gateway: gateway);

      expect(await consent.isPrivacyOptionsRequired(), isTrue);

      final formFuture = consent.showPrivacyOptionsForm();
      expect(consent.isShowingForm, isTrue);

      gateway.pendingPrivacyForm!.complete(
        FormError(errorCode: 7, message: 'form unavailable'),
      );
      final error = await formFuture;
      expect(consent.isShowingForm, isFalse);
      expect(error, isNotNull);
      expect(error!.code, 7);
      expect(error.message, 'form unavailable');

      // 捕获 PlatformException 并映射为 AdmobConsentError。
      final throwingConsent = AdmobConsent(gateway: _ThrowingPrivacyGateway());
      final platformError = await throwingConsent.showPrivacyOptionsForm();
      expect(throwingConsent.isShowingForm, isFalse);
      expect(platformError?.code, 5);
      expect(platformError?.message, 'channel boom');
    },
  );

  test(
    'showPrivacyOptionsForm rejects while gatherConsent form is active without clearing flag',
    () async {
      final gateway = _FakeConsentGateway()
        ..cachedCanRequestAds = false
        ..pendingForm = Completer<FormError?>();
      final consent = AdmobConsent(gateway: gateway);

      final gatherFuture = consent.gatherConsent();
      await Future<void>.delayed(Duration.zero);
      expect(consent.isShowingForm, isTrue);

      // 正在展示同意窗时调隐私设置，应被互斥拦截且不复位 isShowingForm。
      final busyError = await consent.showPrivacyOptionsForm();
      expect(busyError, isNotNull);
      expect(gateway.privacyFormCalls, 0);
      expect(consent.isShowingForm, isTrue);

      gateway.cachedCanRequestAds = true;
      gateway.pendingForm!.complete(null);
      await gatherFuture;
      expect(consent.isShowingForm, isFalse);
    },
  );

  test(
    'gatherConsent waits for active privacy options form before presenting consent form',
    () async {
      final gateway = _FakeConsentGateway()
        ..cachedCanRequestAds = false
        ..canRequestAdsAfterForm = true
        ..pendingPrivacyForm = Completer<FormError?>();
      final consent = AdmobConsent(gateway: gateway);

      final privacyFuture = consent.showPrivacyOptionsForm();
      expect(consent.isShowingForm, isTrue);

      // 并发再次调隐私设置也应被拒绝并保留 isShowingForm。
      final duplicatePrivacyError = await consent.showPrivacyOptionsForm();
      expect(duplicatePrivacyError, isNotNull);
      expect(gateway.privacyFormCalls, 1);
      expect(consent.isShowingForm, isTrue);

      // 隐私设置仍在展示期间，gatherConsent 完成更新后应等待其关闭再弹窗。
      final gatherFuture = consent.gatherConsent();
      await Future<void>.delayed(Duration.zero);
      expect(gateway.updateCalls, 1);
      expect(gateway.formCalls, 0);
      expect(consent.isShowingForm, isTrue);

      gateway.pendingPrivacyForm!.complete(null);
      expect(await privacyFuture, isNull);
      final gatherResult = await gatherFuture;
      expect(gatherResult.isSuccess, isTrue);
      expect(gateway.formCalls, 1);
      expect(consent.isShowingForm, isFalse);
    },
  );

  test(
    'forwards request parameters, cleans test device ids, resets state and deduplicates concurrent gather',
    () async {
      final gateway = _FakeConsentGateway()
        ..cachedCanRequestAds = false
        ..canRequestAdsAfterForm = true
        ..pendingUpdate = Completer<FormError?>();
      final consent = AdmobConsent(
        tagForUnderAgeOfConsent: false,
        debugGeography: AdmobConsentDebugGeography.eea,
        testDeviceHashedIds: const [' HASH_A ', '', 'HASH_B'],
        gateway: gateway,
      );

      var startedCount = 0;
      final first = consent.gatherConsent(
        onCanRequestAds: () {
          startedCount += 1;
        },
      );
      final second = consent.gatherConsent(
        onCanRequestAds: () {
          startedCount += 1;
        },
      );

      expect(identical(first, second), isTrue);
      await Future<void>.delayed(Duration.zero);
      gateway.pendingUpdate!.complete(null);
      await Future.wait([first, second]);

      expect(gateway.updateCalls, 1);
      expect(startedCount, 1);
      expect(gateway.lastParams?.tagForUnderAgeOfConsent, isFalse);
      expect(
        gateway.lastParams?.consentDebugSettings?.debugGeography,
        DebugGeography.debugGeographyEea,
      );
      expect(gateway.lastParams?.consentDebugSettings?.testIdentifiers, [
        'HASH_A',
        'HASH_B',
      ]);

      await consent.reset();
      expect(gateway.resetCalls, 1);
      expect(consent.hasTriggeredAdStart, isFalse);
      expect(consent.privacyOptionsRequired.value, isFalse);
      expect(await consent.canRequestAds(), isFalse);
    },
  );
}

class _ThrowingPrivacyGateway extends _FakeConsentGateway {
  @override
  Future<FormError?> showPrivacyOptionsForm() {
    throw PlatformException(code: '5', message: 'channel boom');
  }
}

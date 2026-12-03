import 'package:flutter_ad_core/flutter_ad_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normal display and native close releases and notifies onClosed', () {
    var released = 0;
    var showed = 0;
    var closed = 0;
    var enteredDrain = 0;

    final session = FullscreenShowSession(
      disposedReason: 'disposed',
      onRelease: () => released++,
      onAdShowed: () => showed++,
      onClosed: () => closed++,
      onEnterDrain: () => enteredDrain++,
    );

    session.startWatchdog(
      timeout: const Duration(seconds: 5),
      timeoutMessage: 'timeout',
    );
    session.markDisplayed();
    session.completeClosed();

    expect(showed, 1);
    expect(closed, 1);
    expect(released, 1);
    expect(enteredDrain, 0);
    expect(session.isCompleted, isTrue);
    expect(session.isAwaitingNativeTermination, isFalse);
  });

  testWidgets(
    'watchdog timeout enters drain state and releases on late close',
    (tester) async {
      var released = 0;
      var closed = 0;
      var enteredDrain = 0;
      String? timeoutReason;

      final session = FullscreenShowSession(
        disposedReason: 'disposed',
        onRelease: () => released++,
        onClosed: () => closed++,
        onEnterDrain: () => enteredDrain++,
      );

      session.startWatchdog(
        timeout: const Duration(seconds: 3),
        timeoutMessage: 'show timed out',
        onTimeoutCallback: (_, reason) => timeoutReason = reason,
      );

      await tester.pump(const Duration(seconds: 3));
      expect(session.isCompleted, isTrue);
      expect(session.isAwaitingNativeTermination, isTrue);
      expect(enteredDrain, 1);
      expect(released, 0);
      expect(timeoutReason, 'show_timeout');

      // 迟到的原生关闭信号负责释放句柄，但不应补发 onClosed（非恢复关闭）。
      session.completeClosed();
      expect(released, 1);
      expect(closed, 0);
      expect(session.isAwaitingNativeTermination, isFalse);
    },
  );

  test(
    'recoverDismissed drains until native termination and notifies onClosed',
    () {
      var released = 0;
      var closed = 0;
      var recoveredCallback = 0;
      var enteredDrain = 0;

      final session = FullscreenShowSession(
        disposedReason: 'disposed',
        onRelease: () => released++,
        onClosed: () => closed++,
        onEnterDrain: () => enteredDrain++,
      );

      session.markDisplayed();
      session.recoverDismissed(
        onRecoveredCloseCallback: () => recoveredCallback++,
      );

      expect(session.isCompleted, isTrue);
      expect(session.isAwaitingNativeTermination, isTrue);
      expect(enteredDrain, 1);
      expect(recoveredCallback, 1);
      expect(released, 0);
      expect(closed, 0);

      session.completeClosed();
      expect(released, 1);
      expect(closed, 1);
      expect(session.isAwaitingNativeTermination, isFalse);
    },
  );

  test('handleDisposed completes pending future with disposedReason', () async {
    final session = FullscreenShowSession(
      disposedReason: 'test_show_disposed',
      onRelease: () {},
    );

    session.handleDisposed();
    final result = await session.future;
    expect(result.shown, isFalse);
    expect(result.errorReason, 'test_show_disposed');
  });

  test(
    'markDisplayed runs onBeforeShowed before onAdShowed so sync recover works',
    () async {
      final order = <String>[];
      var canRecover = false;
      var syncRecoverResult = false;
      var released = 0;

      late final FullscreenShowSession session;
      session = FullscreenShowSession(
        disposedReason: 'disposed',
        onRelease: () => released++,
        onAdShowed: () {
          order.add('onAdShowed');
          if (canRecover) {
            session.recoverDismissed(
              onRecoveredCloseCallback: () => syncRecoverResult = true,
            );
          }
        },
      );

      session.markDisplayed(
        onBeforeShowed: () {
          canRecover = true;
          order.add('onBeforeShowed');
        },
        onAfterDisplayed: () => order.add('onAfterDisplayed'),
      );

      expect(order, ['onBeforeShowed', 'onAdShowed', 'onAfterDisplayed']);
      expect(syncRecoverResult, isTrue);
      expect((await session.future).shown, isTrue);
      expect(session.isAwaitingNativeTermination, isTrue);
      expect(released, 0);
      session.completeClosed();
      expect(released, 1);
    },
  );
}

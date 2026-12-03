/// 轻量级取消令牌，用于中止正在进行中的广告加载任务。
class CancellationToken {
  bool _cancelled = false;
  final Set<void Function()> _listeners = {};

  /// 是否已被触发取消。
  bool get isCancelled => _cancelled;

  /// 注册取消监听回调，返回用于移除该监听的注销函数；若已取消则立即同步执行一次。
  void Function() addListener(void Function() listener) {
    if (_cancelled) {
      listener();
      return () {};
    }
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  /// 触发取消并通知所有已注册的监听回调（幂等）。
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final listeners = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final listener in listeners) {
      listener();
    }
  }
}

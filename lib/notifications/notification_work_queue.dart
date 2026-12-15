/// Serial work with deduplication while queued or active. Each instance has
/// an independent lifetime: a presented alarm must not block dose actions.
class NotificationWorkQueue<T> {
  final Map<String, T> _pending = {};
  String? _active;
  bool _draining = false;

  bool add(String key, T item) {
    if (_active == key || _pending.containsKey(key)) return false;
    _pending[key] = item;
    return true;
  }

  Future<void> drain(Future<void> Function(T item) handle) async {
    if (_draining) return;
    _draining = true;
    try {
      while (_pending.isNotEmpty) {
        final key = _pending.keys.first;
        final item = _pending.remove(key) as T;
        _active = key;
        await handle(item);
      }
    } finally {
      _active = null;
      _draining = false;
    }
  }
}

/// Serialize dose actions originating from the foreground notifications and
/// alarm controls, including a snooze racing with Tomei/Pulei.
class SerialDoseActions {
  Future<void> _tail = Future<void>.value();

  Future<void> run(Future<void> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }
}

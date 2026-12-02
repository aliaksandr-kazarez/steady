import 'dart:async';

/// Holds the latest value of something and lets any number of listeners
/// follow it. Every new listener first receives the current value, then
/// each change. Setting an equal value emits nothing.
///
/// Sources use it for their status, stores for their settings.
final class Latest<T> {
  Latest(T initial) : _value = initial;

  T _value;
  final _changes = StreamController<T>.broadcast(sync: true);

  T get value => _value;

  set value(T next) {
    if (next == _value) return;
    _value = next;
    if (!_changes.isClosed) _changes.add(next);
  }

  Stream<T> get stream => Stream<T>.multi((listener) {
    listener.add(_value);
    final sub = _changes.stream.listen(
      listener.add,
      onError: listener.addError,
      onDone: listener.close,
    );
    listener.onCancel = sub.cancel;
  });

  Future<void> close() => _changes.close();
}

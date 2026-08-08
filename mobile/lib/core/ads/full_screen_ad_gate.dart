class FullScreenAdGate {
  FullScreenAdGate._();

  static final FullScreenAdGate instance = FullScreenAdGate._();

  Object? _owner;

  bool get isLocked => _owner != null;

  bool tryAcquire(Object owner) {
    if (_owner != null) return false;
    _owner = owner;
    return true;
  }

  void release(Object owner) {
    if (identical(_owner, owner)) {
      _owner = null;
    }
  }
}

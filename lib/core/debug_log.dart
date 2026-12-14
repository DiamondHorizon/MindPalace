class DebugLog {
  static final DebugLog _instance = DebugLog._internal();
  factory DebugLog() => _instance;
  DebugLog._internal();

  final List<String> _logs = [];
  final List<void Function(String)> _listeners = [];
  static const int _maxLines = 500;

  /// Call this instead of print() to log to the debug screen.
  void log(String line) {
    _logs.add(line);
    if (_logs.length > _maxLines) {
      _logs.removeRange(0, _logs.length - _maxLines);
    }
    for (final l in _listeners) {
      l(line);
    }
  }

  List<String> get logs => List.unmodifiable(_logs);

  void clear() => _logs.clear();

  void addListener(void Function(String) listener) => _listeners.add(listener);
  void removeListener(void Function(String) listener) => _listeners.remove(listener);
}
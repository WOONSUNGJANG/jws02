import 'dart:collection';
import 'dart:developer' as dev;

class AppLog {
  AppLog._();
  static final AppLog instance = AppLog._();

  final Queue<String> _lines = Queue<String>();
  static const int _maxLines = 400;

  List<String> get lines => List.unmodifiable(_lines);

  void i(String msg) => _add('I', msg);
  void w(String msg) => _add('W', msg);
  void e(String msg, [Object? error, StackTrace? st]) {
    _add('E', '$msg${error == null ? '' : '\n$error'}${st == null ? '' : '\n$st'}');
  }

  void _add(String level, String msg) {
    final line = '[${DateTime.now().toIso8601String()}][$level] $msg';
    _lines.addLast(line);
    while (_lines.length > _maxLines) {
      _lines.removeFirst();
    }
    dev.log(line, name: 'JWS_ALARM');
  }
}


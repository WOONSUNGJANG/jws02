import 'package:flutter/foundation.dart';

class RouteIntents extends ChangeNotifier {
  RouteIntents._();
  static final RouteIntents instance = RouteIntents._();

  String? _ringAlarmId;

  String? get ringAlarmId => _ringAlarmId;

  void requestRing(String alarmId) {
    _ringAlarmId = alarmId;
    notifyListeners();
  }

  void clearRingRequest() {
    if (_ringAlarmId == null) return;
    _ringAlarmId = null;
    notifyListeners();
  }
}


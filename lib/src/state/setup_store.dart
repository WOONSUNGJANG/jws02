import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SetupStore extends ChangeNotifier {
  SetupStore._();
  static final SetupStore instance = SetupStore._();

  static const _prefsKey = 'setup_completed_v1';

  SharedPreferences? _prefs;
  bool _completed = false;

  bool get completed => _completed;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _completed = _prefs?.getBool(_prefsKey) ?? false;
    notifyListeners();
  }

  Future<void> markCompleted(bool v) async {
    _completed = v;
    notifyListeners();
    await _prefs?.setBool(_prefsKey, v);
  }
}


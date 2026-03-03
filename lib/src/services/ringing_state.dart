import 'package:shared_preferences/shared_preferences.dart';

class RingingState {
  RingingState._();
  static final RingingState instance = RingingState._();

  static const _kCurrentRingingAlarmId = 'current_ringing_alarm_id_v1';

  Future<void> setCurrent(String? alarmId) async {
    final prefs = await SharedPreferences.getInstance();
    if (alarmId == null || alarmId.isEmpty) {
      await prefs.remove(_kCurrentRingingAlarmId);
    } else {
      await prefs.setString(_kCurrentRingingAlarmId, alarmId);
    }
  }

  Future<String?> getCurrent() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_kCurrentRingingAlarmId);
    if (id == null || id.isEmpty) return null;
    return id;
  }
}


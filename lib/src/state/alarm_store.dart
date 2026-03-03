import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'package:jws_alarm/src/models/alarm.dart';
import 'package:jws_alarm/src/services/alarm_scheduler.dart';

class AlarmStore extends ChangeNotifier {
  AlarmStore._();
  static final AlarmStore instance = AlarmStore._();

  static const _prefsKey = 'alarms_v1';

  final _uuid = const Uuid();

  SharedPreferences? _prefs;
  List<Alarm> _alarms = const [];

  List<Alarm> get alarms => _alarms;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs!.getString(_prefsKey);
    _alarms = raw == null ? const [] : Alarm.decodeList(raw);
    notifyListeners();

    // 앱 시작 시 켜져있는 알람은 다시 예약(기기 재부팅/업데이트 대비).
    for (final a in _alarms) {
      if (a.enabled) {
        await AlarmScheduler.instance.schedule(a);
      }
    }
  }

  Alarm? byId(String id) {
    for (final a in _alarms) {
      if (a.id == id) return a;
    }
    return null;
  }

  Future<void> upsert({
    String? id,
    required int hour,
    required int minute,
    required String phrase,
    required AlarmIntensity intensity,
    required AlarmSoundType soundType,
    String? soundUri,
    required bool enabled,
  }) async {
    final alarmId = id ?? _uuid.v4();
    final existing = byId(alarmId);
    final next = Alarm(
      id: alarmId,
      hour: hour,
      minute: minute,
      phrase: phrase,
      intensity: intensity,
      soundType: soundType,
      soundUri: soundUri,
      enabled: enabled,
    );

    final updated = [..._alarms.where((a) => a.id != alarmId), next]
      ..sort((a, b) {
        final ta = a.hour * 60 + a.minute;
        final tb = b.hour * 60 + b.minute;
        return ta.compareTo(tb);
      });

    _alarms = List.unmodifiable(updated);
    await _persist();
    notifyListeners();

    if (existing != null) {
      await AlarmScheduler.instance.cancel(existing);
    }
    if (enabled) {
      await AlarmScheduler.instance.schedule(next);
    }
  }

  Future<void> rescheduleAllEnabled() async {
    for (final a in _alarms) {
      if (a.enabled) {
        await AlarmScheduler.instance.schedule(a);
      }
    }
  }

  Future<void> setEnabled(String id, bool enabled) async {
    final a = byId(id);
    if (a == null) return;
    final next = a.copyWith(enabled: enabled);
    _alarms = List.unmodifiable([for (final x in _alarms) x.id == id ? next : x]);
    await _persist();
    notifyListeners();
    if (enabled) {
      await AlarmScheduler.instance.schedule(next);
    } else {
      await AlarmScheduler.instance.cancel(a);
    }
  }

  Future<void> remove(String id) async {
    final a = byId(id);
    if (a == null) return;
    _alarms = List.unmodifiable(_alarms.where((x) => x.id != id));
    await _persist();
    notifyListeners();
    await AlarmScheduler.instance.cancel(a);
  }

  Future<void> _persist() async {
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.setString(_prefsKey, Alarm.encodeList(_alarms));
  }
}


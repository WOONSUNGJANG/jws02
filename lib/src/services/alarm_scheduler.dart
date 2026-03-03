import 'dart:io';

import 'package:timezone/timezone.dart' as tz;

import 'package:jws_alarm/src/models/alarm.dart';
import 'package:jws_alarm/src/services/alarm_notifications.dart';
import 'package:jws_alarm/src/services/android_alarm_platform.dart';
import 'package:jws_alarm/src/state/settings_store.dart';

class AlarmScheduler {
  AlarmScheduler._();
  static final AlarmScheduler instance = AlarmScheduler._();

  tz.TZDateTime nextOccurrence(Alarm alarm, tz.Location location) {
    final now = tz.TZDateTime.now(location);
    var when = tz.TZDateTime(location, now.year, now.month, now.day, alarm.hour, alarm.minute);
    if (!when.isAfter(now)) {
      when = when.add(const Duration(days: 1));
    }
    return when;
  }

  int notificationIdFor(String alarmId) {
    // Stable-ish int for local notification id.
    return alarmId.hashCode & 0x7fffffff;
  }

  Future<void> schedule(Alarm alarm) async {
    final loc = tz.local;
    final when = nextOccurrence(alarm, loc);

    // Android는 네이티브 알람(포그라운드 서비스/전체화면)만 사용.
    // flutter_local_notifications 알림을 함께 쓰면 탭 시 launch intent로 들어오며
    // 일부 기기에서 빈 화면/라우팅 이슈가 발생할 수 있어 Android에서는 비활성화한다.
    if (Platform.isAndroid) {
      // 혹시 과거에 예약된 로컬 알림이 남아있을 수 있어 미리 제거.
      await AlarmNotifications.instance.cancel(notificationIdFor(alarm.id));
      await AndroidAlarmPlatform.instance.schedule(
        id: alarm.id,
        triggerAt: when.toLocal(),
        soundType: alarm.soundType,
        // 등록된 알람 목록/알림에서 문장이 노출되지 않도록 네이티브 알림 텍스트에는 문장을 싣지 않는다.
        phrase: '',
        lockVolumeWhileRinging: SettingsStore.instance.lockAlarmVolumeWhileRinging,
        soundUri: alarm.soundUri,
      );
      return;
    }

    // iOS(및 기타): 로컬 알림 사용.
    await AlarmNotifications.instance.scheduleAlarmNotification(
      notificationId: notificationIdFor(alarm.id),
      alarmId: alarm.id,
      title: '알람',
      // 문장 노출 방지: 로컬 알림에는 문장을 넣지 않는다.
      body: '알람 시간이 되었어요.',
      when: when,
    );
  }

  Future<void> cancel(Alarm alarm) async {
    await AlarmNotifications.instance.cancel(notificationIdFor(alarm.id));
    if (Platform.isAndroid) {
      await AndroidAlarmPlatform.instance.cancel(alarm.id);
    }
  }
}


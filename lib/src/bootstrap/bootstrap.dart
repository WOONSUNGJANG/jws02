import 'package:flutter/foundation.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'package:jws_alarm/src/services/alarm_notifications.dart';
import 'package:jws_alarm/src/services/digital_ink_prefetcher.dart';
import 'package:jws_alarm/src/services/ringing_guard.dart';
import 'package:jws_alarm/src/state/alarm_store.dart';
import 'package:jws_alarm/src/state/settings_store.dart';
import 'package:jws_alarm/src/state/setup_store.dart';

class AlarmBootstrap {
  static Future<void> init() async {
    tz.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('Failed to set local timezone. Falling back to UTC.');
      }
      tz.setLocalLocation(tz.UTC);
    }

    await AlarmNotifications.instance.init();
    await SetupStore.instance.init();
    await SettingsStore.instance.init();
    await AlarmStore.instance.init();
    await RingingGuard.instance.start();

    // 필기 인식(디지털 잉크) 모델은 원격 다운로드라, 앱 시작 시 미리 받아두면
    // 알람 해제 화면에서 "모델 준비 중" 대기가 크게 줄어듭니다.
    // ignore: discarded_futures
    DigitalInkPrefetcher.instance.prefetchInBackground();
  }
}


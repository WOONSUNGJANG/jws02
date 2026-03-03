import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'package:jws_alarm/src/state/route_intents.dart';
import 'package:jws_alarm/src/services/app_log.dart';

class AlarmNotifications {
  AlarmNotifications._();
  static final AlarmNotifications instance = AlarmNotifications._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings();
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
      macOS: iosSettings,
    );

    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (resp) {
        final alarmId = resp.payload;
        AppLog.instance.i('notification response payload=$alarmId');
        if (alarmId != null && alarmId.isNotEmpty) {
          RouteIntents.instance.requestRing(alarmId);
        }
      },
    );

    // 앱이 "알림 탭으로 처음 실행"된 경우에는 위 콜백이 바로 오지 않을 수 있어
    // launch details에서 payload를 읽어 /ring으로 연결한다.
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      final resp = details?.notificationResponse;
      final alarmId = resp?.payload;
      AppLog.instance.i('launchDetails didLaunch=${details?.didNotificationLaunchApp} payload=$alarmId');
      if (details?.didNotificationLaunchApp == true && alarmId != null && alarmId.isNotEmpty) {
        RouteIntents.instance.requestRing(alarmId);
      }
    } catch (_) {
      // 플랫폼/테스트 환경에서는 무시
    }

    if (Platform.isAndroid) {
      const channel = AndroidNotificationChannel(
        'alarm_channel',
        '알람',
        description: '알람 울림 및 전체화면 알림',
        importance: Importance.max,
      );
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);
    }
  }

  Future<void> requestPermissionsIfNeeded() async {
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();

      await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (_) {
      // 위젯 테스트/지원되지 않는 플랫폼에서는 no-op.
    }
  }

  Future<void> scheduleAlarmNotification({
    required int notificationId,
    required String alarmId,
    required String title,
    required String body,
    required tz.TZDateTime when,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'alarm_channel',
      '알람',
      channelDescription: '알람 울림 및 전체화면 알림',
      importance: Importance.max,
      priority: Priority.high,
      category: AndroidNotificationCategory.alarm,
      fullScreenIntent: true,
      visibility: NotificationVisibility.public,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentSound: true,
    );

    await _plugin.zonedSchedule(
      id: notificationId,
      title: title,
      body: body,
      scheduledDate: when,
      notificationDetails: const NotificationDetails(android: androidDetails, iOS: iosDetails),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: alarmId,
    );
  }

  Future<void> cancel(int notificationId) => _plugin.cancel(id: notificationId);
}


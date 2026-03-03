import 'dart:io';

import 'package:flutter/services.dart';

import 'package:jws_alarm/src/models/alarm.dart';

class AndroidAlarmPlatform {
  AndroidAlarmPlatform._();
  static final AndroidAlarmPlatform instance = AndroidAlarmPlatform._();

  static const MethodChannel _ch = MethodChannel('jws_alarm/alarm');

  Future<void> schedule({
    required String id,
    required DateTime triggerAt,
    required AlarmSoundType soundType,
    required String phrase,
    required bool lockVolumeWhileRinging,
    String? soundUri,
  }) async {
    if (!Platform.isAndroid) return;
    await _ch.invokeMethod<void>('scheduleAlarm', {
      'id': id,
      'triggerAtMillis': triggerAt.millisecondsSinceEpoch,
      'soundType': soundType.name,
      'phrase': phrase,
      'lockVolumeWhileRinging': lockVolumeWhileRinging,
      'soundUri': soundUri,
    });
  }

  Future<void> cancel(String id) async {
    if (!Platform.isAndroid) return;
    await _ch.invokeMethod<void>('cancelAlarm', {'id': id});
  }

  Future<void> stopCurrent() async {
    if (!Platform.isAndroid) return;
    await _ch.invokeMethod<void>('stopCurrentAlarm');
  }

  Future<void> openExactAlarmSettings() async {
    if (!Platform.isAndroid) return;
    await _ch.invokeMethod<void>('openExactAlarmSettings');
  }

  Future<void> openIgnoreBatteryOptimizations() async {
    if (!Platform.isAndroid) return;
    await _ch.invokeMethod<void>('openIgnoreBatteryOptimizations');
  }

  Future<void> openDndAccessSettings() async {
    if (!Platform.isAndroid) return;
    await _ch.invokeMethod<void>('openDndAccessSettings');
  }

  Future<String?> pickRingtoneUri() async {
    if (!Platform.isAndroid) return null;
    final uri = await _ch.invokeMethod<String>('pickRingtoneUri');
    return uri;
  }

  Future<String?> pickAudioFileUri() async {
    if (!Platform.isAndroid) return null;
    final uri = await _ch.invokeMethod<String>('pickAudioFileUri');
    return uri;
  }

  Future<void> playPreview({
    required AlarmSoundType soundType,
    required String? soundUri,
    required bool forceMaxVolume,
  }) async {
    if (!Platform.isAndroid) return;
    await _ch.invokeMethod<void>('playPreview', {
      'soundType': soundType.name,
      'soundUri': soundUri,
      'forceMaxVolume': forceMaxVolume,
    });
  }

  Future<void> stopPreview() async {
    if (!Platform.isAndroid) return;
    await _ch.invokeMethod<void>('stopPreview');
  }

  Future<String?> getCurrentAlarmId() async {
    if (!Platform.isAndroid) return null;
    return await _ch.invokeMethod<String>('getCurrentAlarmId');
  }
}


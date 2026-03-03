import 'dart:io';

import 'package:flutter/widgets.dart';

import 'package:jws_alarm/src/services/android_alarm_platform.dart';
import 'package:jws_alarm/src/services/app_log.dart';
import 'package:jws_alarm/src/services/ringing_state.dart';
import 'package:jws_alarm/src/state/route_intents.dart';

/// 잠금 해제/앱 복귀 시 "현재 알람이 울리는지" 확인해서
/// 자동으로 `/ring` 화면으로 보내기 위한 가드.
class RingingGuard with WidgetsBindingObserver {
  RingingGuard._();
  static final RingingGuard instance = RingingGuard._();

  bool _started = false;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    await _checkAndRoute();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAndRoute();
    }
  }

  Future<void> _checkAndRoute() async {
    try {
      final id = Platform.isAndroid
          ? await AndroidAlarmPlatform.instance.getCurrentAlarmId()
          : await RingingState.instance.getCurrent();
      AppLog.instance.i('RingingGuard currentAlarmId=$id');
      if (id != null && id.isNotEmpty) {
        RouteIntents.instance.requestRing(id);
      }
    } catch (e, st) {
      AppLog.instance.e('RingingGuard check failed', e, st);
    }
  }
}


import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:ui';

import 'package:jws_alarm/src/app/app.dart';
import 'package:jws_alarm/src/bootstrap/bootstrap.dart';
import 'package:jws_alarm/src/services/app_log.dart';

Future<void> main() async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    FlutterError.onError = (details) {
      AppLog.instance.e('FlutterError', details.exception, details.stack);
      FlutterError.presentError(details);
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      AppLog.instance.e('PlatformDispatcher error', error, stack);
      return true;
    };

    AppLog.instance.i('bootstrap start');
    await AlarmBootstrap.init();
    AppLog.instance.i('bootstrap done -> runApp');
    runApp(const AlarmApp());
  }, (error, stack) {
    AppLog.instance.e('runZonedGuarded uncaught', error, stack);
  });
}

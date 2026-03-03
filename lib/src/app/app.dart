import 'package:flutter/material.dart';

import 'package:jws_alarm/src/app/router.dart';
import 'package:jws_alarm/src/theme/theme.dart';

class AlarmApp extends StatelessWidget {
  const AlarmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'JWS Alarm',
      theme: buildAlarmTheme(Brightness.light),
      darkTheme: buildAlarmTheme(Brightness.dark),
      themeMode: ThemeMode.system,
      routerConfig: buildRouter(),
    );
  }
}


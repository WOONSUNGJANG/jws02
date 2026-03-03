import 'package:go_router/go_router.dart';
import 'package:flutter/widgets.dart';

import 'package:jws_alarm/src/ui/screens/alarm_edit_screen.dart';
import 'package:jws_alarm/src/ui/screens/alarm_list_screen.dart';
import 'package:jws_alarm/src/ui/screens/alarm_ringing_screen.dart';
import 'package:jws_alarm/src/ui/screens/debug_screen.dart';
import 'package:jws_alarm/src/ui/screens/settings_screen.dart';
import 'package:jws_alarm/src/ui/screens/setup_screen.dart';
import 'package:jws_alarm/src/state/route_intents.dart';
import 'package:jws_alarm/src/state/setup_store.dart';
import 'package:jws_alarm/src/services/app_log.dart';

GoRouter buildRouter() {
  final platformInitial = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
  final initial = platformInitial.startsWith('/') ? platformInitial : '/';
  AppLog.instance.i('router initialLocation=$initial (platform=$platformInitial)');
  return GoRouter(
    initialLocation: initial,
    refreshListenable: Listenable.merge([RouteIntents.instance, SetupStore.instance]),
    redirect: (context, state) {
      final ringId = RouteIntents.instance.ringAlarmId;
      if (ringId != null && state.matchedLocation != '/ring') {
        AppLog.instance.i('redirect to /ring from ${state.matchedLocation} ringId=$ringId');
        return '/ring?id=$ringId&compact=1';
      }
      final setupDone = SetupStore.instance.completed;
      if (!setupDone && state.matchedLocation != '/setup' && state.matchedLocation != '/ring') {
        AppLog.instance.i('redirect to /setup from ${state.matchedLocation}');
        return '/setup';
      }
      return null;
    },
    errorBuilder: (context, state) {
      AppLog.instance.e('router error', state.error ?? 'unknown');
      return const DebugScreen();
    },
    routes: [
      GoRoute(
        path: '/setup',
        builder: (context, state) => const SetupScreen(),
      ),
      GoRoute(
        path: '/',
        builder: (context, state) => const AlarmListScreen(),
      ),
      GoRoute(
        path: '/edit',
        builder: (context, state) {
          final id = state.uri.queryParameters['id'];
          return AlarmEditScreen(alarmId: id);
        },
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/debug',
        builder: (context, state) => const DebugScreen(),
      ),
      GoRoute(
        path: '/ring',
        builder: (context, state) {
          final id = state.uri.queryParameters['id'];
          final phrase = state.uri.queryParameters['phrase'];
          final compact = state.uri.queryParameters['compact'] == '1';
          final auto = state.uri.queryParameters['auto'] == '1';
          return AlarmRingingScreen(
            alarmId: id,
            phraseOverride: phrase,
            compactUi: compact,
            autoStartCamera: auto,
          );
        },
      ),
    ],
  );
}


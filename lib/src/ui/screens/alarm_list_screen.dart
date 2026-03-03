import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart';

import 'package:jws_alarm/src/services/alarm_notifications.dart';
import 'package:jws_alarm/src/services/android_alarm_platform.dart';
import 'package:jws_alarm/src/state/alarm_store.dart';
import 'package:jws_alarm/src/ui/widgets/nav_safe_scaffold.dart';

class AlarmListScreen extends StatefulWidget {
  const AlarmListScreen({super.key});

  @override
  State<AlarmListScreen> createState() => _AlarmListScreenState();
}

class _AlarmListScreenState extends State<AlarmListScreen> {
  @override
  void initState() {
    super.initState();
    // 초기 권한은 앱 실행 시 한 번만 가볍게 요청.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await AlarmNotifications.instance.requestPermissionsIfNeeded();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return NavSafeScaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/app_icon.png',
                width: 28,
                height: 28,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            const Text('글쓰기알람'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '설정',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_rounded),
          ),
          if (kDebugMode)
            IconButton(
              tooltip: '디버그',
              onPressed: () => context.push('/debug'),
              icon: const Icon(Icons.bug_report_rounded),
            ),
          if (Platform.isAndroid)
            IconButton(
              tooltip: 'Android 설정 도움',
              onPressed: () => _openAndroidHelp(context),
              icon: const Icon(Icons.tune_rounded),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/edit'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('알람 추가'),
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              'SCR2.png',
              fit: BoxFit.cover,
              alignment: Alignment.bottomCenter,
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    cs.surface.withValues(alpha: 0.10),
                    cs.surface.withValues(alpha: 0.72),
                    cs.surface,
                  ],
                ),
              ),
            ),
          ),
          AnimatedBuilder(
            animation: AlarmStore.instance,
            builder: (context, _) {
              final alarms = AlarmStore.instance.alarms;
              if (alarms.isEmpty) {
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '첫 알람을 만들어보세요',
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '시간, 문장, 소리를 설정하고\n종이에 문장을 적어 찍으면 알람이 꺼집니다.',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 12),
                              FilledButton(
                                onPressed: () => context.push('/edit'),
                                child: const Text('알람 추가'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
                itemCount: alarms.length,
                separatorBuilder: (context, index) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final a = alarms[index];
                  final time = DateFormat('HH:mm').format(DateTime(2000, 1, 1, a.hour, a.minute));
                  return Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => context.push('/edit?id=${a.id}'),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    time,
                                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                          fontWeight: FontWeight.w900,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Switch.adaptive(
                              value: a.enabled,
                              onChanged: (v) => AlarmStore.instance.setEnabled(a.id, v),
                            ),
                            IconButton(
                              tooltip: '삭제',
                              onPressed: () => AlarmStore.instance.remove(a.id),
                              icon: const Icon(Icons.delete_outline_rounded),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _openAndroidHelp(BuildContext context) async {
    final cs = Theme.of(context).colorScheme;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: cs.surface,
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Android 알람 강제 울림 도움',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              const Text('정확 알람/배터리 최적화/방해금지 접근이 꺼져 있으면 알람이 약해질 수 있어요.'),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => AndroidAlarmPlatform.instance.openExactAlarmSettings(),
                icon: const Icon(Icons.alarm_on_rounded),
                label: const Text('정확한 알람 허용(설정 열기)'),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => AndroidAlarmPlatform.instance.openIgnoreBatteryOptimizations(),
                icon: const Icon(Icons.battery_saver_rounded),
                label: const Text('배터리 최적화 예외(설정 열기)'),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => AndroidAlarmPlatform.instance.openDndAccessSettings(),
                icon: const Icon(Icons.do_not_disturb_on_rounded),
                label: const Text('방해금지 접근(설정 열기)'),
              ),
            ],
          ),
        );
      },
    );
  }
}


import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:jws_alarm/src/services/alarm_notifications.dart';
import 'package:jws_alarm/src/services/android_alarm_platform.dart';
import 'package:jws_alarm/src/services/digital_ink_platform.dart';
import 'package:jws_alarm/src/services/digital_ink_prefetcher.dart';
import 'package:jws_alarm/src/state/setup_store.dart';
import 'package:jws_alarm/src/ui/widgets/nav_safe_scaffold.dart';

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  bool _busy = false;
  bool _inkBusy = false;
  bool _inkKoReady = false;
  bool _inkEnReady = false;
  String? _inkStatus;
  bool _inkAutoTriggered = false;
  int? _inkProgress; // 0~100 (추정치)

  @override
  void initState() {
    super.initState();
    // ignore: discarded_futures
    _refreshInkStatus();
    // 설치 직후 초기 설정 화면에서 필기 모델을 자동으로 미리 다운로드
    // (실패해도 앱 사용을 막지 않음)
    // ignore: discarded_futures
    _autoDownloadInkModelsIfNeeded();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return NavSafeScaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: const Text('초기 설정'),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '알람이 “확실하게” 울리려면\n몇 가지 권한/설정이 필요해요.',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    Platform.isAndroid
                        ? '정확 알람, 배터리 최적화 예외, 방해금지 접근 등이 꺼져 있으면 알람이 약해질 수 있습니다.'
                        : 'iOS는 시스템 정책상 무음/방해금지에서 강제 소리 출력이 제한될 수 있습니다.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          _buildActionCard(
            title: '알림 권한',
            subtitle: '알람 알림/전체화면 알림을 위해 필요',
            icon: Icons.notifications_active_rounded,
            onPressed: _busy ? null : _requestNotificationPermission,
          ),
          _buildActionCard(
            title: '카메라 권한',
            subtitle: 'OCR 확인(종이 촬영) 때문에 필요',
            icon: Icons.camera_alt_rounded,
            onPressed: _busy ? null : _requestCameraPermission,
          ),
          if (Platform.isAndroid) ...[
            _buildInkModelCard(),
            _buildActionCard(
              title: '정확한 알람 허용',
              subtitle: '알람이 시간에 정확히 울리게 함',
              icon: Icons.alarm_on_rounded,
              onPressed: _busy ? null : () => AndroidAlarmPlatform.instance.openExactAlarmSettings(),
            ),
            _buildActionCard(
              title: '배터리 최적화 예외',
              subtitle: '백그라운드 제한 완화',
              icon: Icons.battery_saver_rounded,
              onPressed: _busy ? null : () => AndroidAlarmPlatform.instance.openIgnoreBatteryOptimizations(),
            ),
            _buildActionCard(
              title: '방해금지 접근',
              subtitle: 'DND 환경에서 더 안정적으로 울리도록 도움',
              icon: Icons.do_not_disturb_on_rounded,
              onPressed: _busy ? null : () => AndroidAlarmPlatform.instance.openDndAccessSettings(),
            ),
          ],
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: (_busy || _inkBusy) ? null : _finish,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.check_rounded),
            label: const Text('완료'),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    await SetupStore.instance.markCompleted(true);
                    if (!context.mounted) return;
                    context.go('/');
                  },
            child: const Text('나중에 할게요'),
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(subtitle),
          trailing: FilledButton.tonal(
            onPressed: onPressed,
            child: const Text('설정'),
          ),
        ),
      ),
    );
  }

  Widget _buildInkModelCard() {
    final readyText = '한글: ${_inkKoReady ? "완료" : "미설치"} · 영어: ${_inkEnReady ? "완료" : "미설치"}';
    final status = _inkStatus;
    final allReady = _inkKoReady && _inkEnReady;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: ListTile(
          leading: const Icon(Icons.draw_rounded),
          title: const Text('필기 인식 모델(한/영) 다운로드', style: TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('필기(디지털 잉크) 해제를 쓸 때 미리 받아두면 대기가 줄어요. ($readyText)'),
              if (_inkProgress != null) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: (_inkProgress!.clamp(0, 100)) / 100.0,
                    minHeight: 10,
                  ),
                ),
                const SizedBox(height: 6),
                Text('${_inkProgress!.clamp(0, 100)}%', style: const TextStyle(fontWeight: FontWeight.w800)),
              ],
              if (status != null) ...[
                const SizedBox(height: 6),
                Text(status, style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ],
          ),
          trailing: FilledButton.tonal(
            onPressed: (_busy || _inkBusy) ? null : _downloadInkModels,
            child: _inkBusy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(allReady ? '완료' : '다운로드'),
          ),
        ),
      ),
    );
  }

  Future<void> _refreshInkStatus() async {
    if (!Platform.isAndroid) return;
    try {
      final ko = await DigitalInkPlatform.instance.hasModel('ko-KR');
      final en = await DigitalInkPlatform.instance.hasModel('en-US');
      if (!mounted) return;
      setState(() {
        _inkKoReady = ko;
        _inkEnReady = en;
      });
    } catch (_) {
      // ignore
    }
  }

  Future<void> _autoDownloadInkModelsIfNeeded() async {
    if (!Platform.isAndroid) return;
    if (_inkAutoTriggered) return;
    _inkAutoTriggered = true;

    try {
      final ko = await DigitalInkPlatform.instance.hasModel('ko-KR');
      final en = await DigitalInkPlatform.instance.hasModel('en-US');
      if (!mounted) return;
      setState(() {
        _inkKoReady = ko;
        _inkEnReady = en;
      });
      if (ko && en) return;
    } catch (_) {
      // ignore
    }

    // 자동 다운로드 시작
    if (!mounted) return;
    setState(() {
      _inkBusy = true;
      _inkStatus = '필기 모델을 미리 다운로드하는 중… (처음 1회만)';
      _inkProgress = 0;
    });
    try {
      final res = await DigitalInkPrefetcher.instance.prefetchModelsWithEstimatedProgress(
        languageTags: const ['ko-KR', 'en-US'],
        timeoutPerModel: const Duration(minutes: 8),
        onProgress: (p, msg) {
          if (!mounted) return;
          setState(() {
            _inkProgress = p;
            _inkStatus = msg;
          });
        },
      );
      await _refreshInkStatus();
      if (!mounted) return;
      setState(() {
        _inkStatus = res.allOk ? '필기 모델 준비 완료!' : '필기 모델 다운로드 실패(네트워크/Play 서비스 확인 후 재시도)';
      });
    } finally {
      if (mounted) {
        setState(() {
          _inkBusy = false;
          _inkProgress = null;
        });
      }
    }
  }

  Future<void> _downloadInkModels() async {
    setState(() {
      _inkBusy = true;
      _inkStatus = '모델 다운로드 중… (네트워크 필요)';
      _inkProgress = 0;
    });
    try {
      final res = await DigitalInkPrefetcher.instance.prefetchModelsWithEstimatedProgress(
        languageTags: const ['ko-KR', 'en-US'],
        timeoutPerModel: const Duration(minutes: 8),
        onProgress: (p, msg) {
          if (!mounted) return;
          setState(() {
            _inkProgress = p;
            _inkStatus = msg;
          });
        },
      );
      await _refreshInkStatus();
      if (!mounted) return;
      setState(() {
        _inkStatus = res.allOk ? '모델 준비 완료!' : '일부 모델 다운로드 실패(네트워크/Play 서비스 확인 후 재시도)';
      });
    } finally {
      if (mounted) {
        setState(() {
          _inkBusy = false;
          _inkProgress = null;
        });
      }
    }
  }

  Future<void> _requestNotificationPermission() async {
    setState(() => _busy = true);
    try {
      await AlarmNotifications.instance.requestPermissionsIfNeeded();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestCameraPermission() async {
    setState(() => _busy = true);
    try {
      await Permission.camera.request();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish() async {
    setState(() => _busy = true);
    try {
      // 완료를 누르면(설치/초기 설정 흐름) 한 번 더 모델 상태를 갱신하고,
      // 필요하면 미리 다운로드를 시도한다. 실패해도 앱 진입은 허용.
      await _autoDownloadInkModelsIfNeeded();
      await SetupStore.instance.markCompleted(true);
      if (!mounted) return;
      context.go('/');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}


import 'dart:io';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:crypto/crypto.dart';

import 'package:jws_alarm/src/services/alarm_notifications.dart';
import 'package:jws_alarm/src/services/android_alarm_platform.dart';
import 'package:jws_alarm/src/state/alarm_store.dart';
import 'package:jws_alarm/src/state/settings_store.dart';
import 'package:jws_alarm/src/state/setup_store.dart';
import 'package:jws_alarm/src/ui/widgets/nav_safe_scaffold.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return NavSafeScaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(title: const Text('설정')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.flag_rounded),
                  title: const Text('초기 설정 다시 보기', style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: const Text('권한/설정 안내 화면으로 이동'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    await SetupStore.instance.markCompleted(false);
                    if (!context.mounted) return;
                    context.go('/setup');
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.refresh_rounded),
                  title: const Text('알람 다시 등록', style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: const Text('권한 변경 후 알람이 안 울릴 때 사용'),
                  onTap: _busy
                      ? null
                      : () async {
                          final messenger = ScaffoldMessenger.of(context);
                          setState(() => _busy = true);
                          try {
                            await AlarmStore.instance.rescheduleAllEnabled();
                            if (!mounted) return;
                            messenger.showSnackBar(
                              const SnackBar(content: Text('활성화된 알람을 다시 등록했어요.')),
                            );
                          } finally {
                            if (mounted) setState(() => _busy = false);
                          }
                        },
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          AnimatedBuilder(
            animation: SettingsStore.instance,
            builder: (context, _) {
              final forceMax = SettingsStore.instance.previewForceMax;
              final timeout = SettingsStore.instance.previewTimeoutSeconds;
              final lockAlarmVol = SettingsStore.instance.lockAlarmVolumeWhileRinging;
              return Card(
                child: Column(
                  children: [
                    SwitchListTile.adaptive(
                      secondary: const Icon(Icons.volume_up_rounded),
                      title: const Text('미리듣기 볼륨 강제 최대', style: TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text(Platform.isAndroid ? '미리듣기 중 알람 볼륨을 최대로 올립니다.' : 'iOS는 시스템 볼륨 강제가 제한됩니다.'),
                      value: forceMax,
                      onChanged: (v) => SettingsStore.instance.setPreviewForceMax(v),
                    ),
                    const Divider(height: 1),
                    if (Platform.isAndroid) ...[
                      SwitchListTile.adaptive(
                        secondary: const Icon(Icons.lock_rounded),
                        title: const Text('알람 중 볼륨 조절 차단(강제 최대)', style: TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: const Text('알람이 울리는 동안 볼륨을 내려도 다시 최대로 복구합니다.'),
                        value: lockAlarmVol,
                        onChanged: (v) => SettingsStore.instance.setLockAlarmVolumeWhileRinging(v),
                      ),
                      const Divider(height: 1),
                    ],
                    ListTile(
                      leading: const Icon(Icons.timer_outlined),
                      title: const Text('미리듣기 자동 정지', style: TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text('$timeout초 후 자동 정지'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _busy
                          ? null
                          : () async {
                              final options = <int>[5, 10, 15, 20, 30, 60];
                              final picked = await showModalBottomSheet<int>(
                                context: context,
                                showDragHandle: true,
                                builder: (ctx) {
                                  return ListView(
                                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                                    children: [
                                      Text('미리듣기 자동 정지', style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                                      const SizedBox(height: 10),
                                      for (final s in options)
                                        ListTile(
                                          title: Text('$s초'),
                                          trailing: s == timeout ? const Icon(Icons.check_rounded) : null,
                                          onTap: () => Navigator.of(ctx).pop(s),
                                        ),
                                    ],
                                  );
                                },
                              );
                              if (picked == null) return;
                              await SettingsStore.instance.setPreviewTimeoutSeconds(picked);
                            },
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          AnimatedBuilder(
            animation: SettingsStore.instance,
            builder: (context, _) {
              final mode = SettingsStore.instance.ocrMatchMode;
              final threshold = SettingsStore.instance.ocrSimilarityThreshold;
              return Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ListTile(
                      leading: Icon(Icons.text_snippet_rounded),
                      title: Text('OCR 일치 기준', style: TextStyle(fontWeight: FontWeight.w900)),
                      subtitle: Text('인식 결과가 이 기준을 통과해야 알람이 꺼집니다.'),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: DropdownMenu<String>(
                        initialSelection: mode,
                        onSelected: (v) => SettingsStore.instance.setOcrMatchMode(v ?? 'fuzzy'),
                        dropdownMenuEntries: const [
                          DropdownMenuEntry(value: 'contains', label: '포함(권장)'),
                          DropdownMenuEntry(value: 'exact', label: '완전일치(가장 엄격)'),
                          DropdownMenuEntry(value: 'fuzzy', label: '유사도(임계값)'),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Text(
                        switch (mode) {
                          'exact' => '공백/특수문자 제거 후 “완전일치”일 때만 통과',
                          'contains' => 'OCR 결과에 문장이 “포함”되면 통과',
                          _ => '유사도 ≥ ${(threshold * 100).round()}% 일 때 통과',
                        },
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (mode == 'fuzzy') ...[
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                        child: Text(
                          '유사도 임계값: ${(threshold * 100).round()}%',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: Slider(
                          value: threshold,
                          min: 0.60,
                          max: 0.98,
                          divisions: 19,
                          label: '${(threshold * 100).round()}%',
                          onChanged: (v) => SettingsStore.instance.setOcrSimilarityThreshold(v),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          AnimatedBuilder(
            animation: SettingsStore.instance,
            builder: (context, _) {
              final enabled = SettingsStore.instance.emergencyPinEnabled;
              return Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.lock_rounded),
                      title: const Text('긴급 해제(PIN)', style: TextStyle(fontWeight: FontWeight.w900)),
                      subtitle: Text(enabled ? '설정됨(알람 화면에서 PIN 입력으로만 해제 가능)' : '미설정'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(enabled ? Icons.edit_rounded : Icons.add_rounded),
                      title: Text(enabled ? 'PIN 변경' : 'PIN 설정', style: const TextStyle(fontWeight: FontWeight.w800)),
                      onTap: _busy ? null : _setOrChangePin,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.delete_outline_rounded),
                      title: const Text('PIN 삭제', style: TextStyle(fontWeight: FontWeight.w800)),
                      enabled: enabled && !_busy,
                      onTap: (!enabled || _busy) ? null : _clearPin,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.notifications_active_rounded),
                  title: const Text('알림 권한 요청', style: TextStyle(fontWeight: FontWeight.w800)),
                  onTap: _busy ? null : () => AlarmNotifications.instance.requestPermissionsIfNeeded(),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.camera_alt_rounded),
                  title: const Text('카메라 권한 요청', style: TextStyle(fontWeight: FontWeight.w800)),
                  onTap: _busy ? null : () => Permission.camera.request(),
                ),
              ],
            ),
          ),
          if (Platform.isAndroid) ...[
            const SizedBox(height: 10),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.alarm_on_rounded),
                    title: const Text('정확한 알람 설정 열기', style: TextStyle(fontWeight: FontWeight.w800)),
                    onTap: _busy ? null : () => AndroidAlarmPlatform.instance.openExactAlarmSettings(),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.battery_saver_rounded),
                    title: const Text('배터리 최적화 예외 설정 열기', style: TextStyle(fontWeight: FontWeight.w800)),
                    onTap: _busy ? null : () => AndroidAlarmPlatform.instance.openIgnoreBatteryOptimizations(),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.do_not_disturb_on_rounded),
                    title: const Text('방해금지 접근 설정 열기', style: TextStyle(fontWeight: FontWeight.w800)),
                    onTap: _busy ? null : () => AndroidAlarmPlatform.instance.openDndAccessSettings(),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.article_outlined),
                  title: const Text('오픈소스 라이선스', style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: const Text('앱에서 사용한 오픈소스 고지'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    showLicensePage(
                      context: context,
                      applicationName: '글쓰기알람',
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('데이터 처리 안내', style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: const Text('카메라/OCR/필기 모델 다운로드 안내'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _showDataProcessingNotice,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showDataProcessingNotice() async {
    final cs = Theme.of(context).colorScheme;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: cs.surface,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '데이터 처리 안내',
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 10),
              Text(
                '- **카메라(OCR)**: 촬영한 이미지는 기기에서 문자 인식에 사용됩니다.\n'
                '- **필기 인식(ML Kit Digital Ink)**: 필기 인식을 위해 기기에 모델이 다운로드/저장될 수 있습니다.\n'
                '- **서버 전송**: 앱 코드 상 인식 처리를 위해 별도의 서버로 이미지/필기 데이터를 업로드하지 않습니다.\n'
                '- **주의**: OS/라이브러리 동작(예: 파일 캐시 저장, Google Play 서비스 구성)에 따라 기기 내 저장/네트워크 사용이 발생할 수 있습니다.',
                style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('확인'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _setOrChangePin() async {
    final first = await _askPin(title: '새 PIN 설정', hint: '숫자 4~8자리');
    if (first == null) return;
    if (!_isValidPin(first)) {
      _toast('PIN은 숫자 4~8자리만 가능합니다.');
      return;
    }
    final second = await _askPin(title: 'PIN 확인', hint: '한 번 더 입력');
    if (second == null) return;
    if (first != second) {
      _toast('PIN이 일치하지 않습니다.');
      return;
    }
    final salt = _makeSalt();
    final hash = sha256.convert(utf8.encode('$salt|$first')).toString();
    await SettingsStore.instance.setEmergencyPin(salt: salt, hash: hash);
    _toast('PIN을 설정했습니다.');
  }

  Future<void> _clearPin() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('PIN 삭제'),
          content: const Text('긴급 해제 PIN을 삭제할까요?'),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('취소')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('삭제')),
          ],
        );
      },
    );
    if (ok != true) return;
    await SettingsStore.instance.clearEmergencyPin();
    _toast('PIN을 삭제했습니다.');
  }

  Future<String?> _askPin({required String title, required String hint}) async {
    final controller = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            obscureText: true,
            decoration: InputDecoration(hintText: hint),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(null), child: const Text('취소')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(controller.text.trim()), child: const Text('확인')),
          ],
        );
      },
    );
    controller.dispose();
    if (res == null || res.isEmpty) return null;
    return res;
  }

  bool _isValidPin(String pin) {
    if (pin.length < 4 || pin.length > 8) return false;
    return RegExp(r'^\d+$').hasMatch(pin);
  }

  String _makeSalt() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256), growable: false);
    return base64UrlEncode(bytes);
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}


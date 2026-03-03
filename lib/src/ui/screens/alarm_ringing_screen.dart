import 'dart:io';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:crypto/crypto.dart';

import 'package:jws_alarm/src/services/android_alarm_platform.dart';
import 'package:jws_alarm/src/models/alarm.dart';
import 'package:jws_alarm/src/services/alarm_scheduler.dart';
import 'package:jws_alarm/src/services/ringing_state.dart';
import 'package:jws_alarm/src/state/alarm_store.dart';
import 'package:jws_alarm/src/state/settings_store.dart';
import 'package:jws_alarm/src/state/route_intents.dart';
import 'package:jws_alarm/src/ui/screens/handwriting_landscape_screen.dart';
import 'package:jws_alarm/src/ui/widgets/nav_safe_scaffold.dart';
import 'package:jws_alarm/src/ui/widgets/touch_shield_layer.dart';
import 'package:jws_alarm/src/utils/text_match.dart';

class AlarmRingingScreen extends StatefulWidget {
  const AlarmRingingScreen({
    super.key,
    required this.alarmId,
    this.phraseOverride,
    this.compactUi = false,
    this.autoStartCamera = false,
  });

  final String? alarmId;
  final String? phraseOverride;
  final bool compactUi;
  final bool autoStartCamera;

  @override
  State<AlarmRingingScreen> createState() => _AlarmRingingScreenState();
}

class _AlarmRingingScreenState extends State<AlarmRingingScreen> {
  final _picker = ImagePicker();
  final _recognizer = TextRecognizer(script: TextRecognitionScript.korean);
  final _iosPlayer = AudioPlayer();

  bool _busy = false;
  bool _unlockBusy = false;
  String? _lastOcr;
  String? _lastInk;
  String? _status;
  bool _testWaitForTapToExit = false;
  bool _iosPlaying = false;
  bool _autoStarted = false;
  bool _autoRetryEnabled = false;
  bool _immersiveApplied = false;
  bool _ocrOk = false;
  bool _inkOk = false;
  bool _pinOk = false;

  ({bool allowOcr, bool allowInk, bool allowPin, bool allowImmediate, bool requireAll}) _policy(AlarmIntensity intensity) {
    return switch (intensity) {
      AlarmIntensity.basic => (allowOcr: true, allowInk: true, allowPin: true, allowImmediate: true, requireAll: false),
      AlarmIntensity.high => (allowOcr: true, allowInk: false, allowPin: false, allowImmediate: false, requireAll: true),
      AlarmIntensity.medium => (allowOcr: true, allowInk: true, allowPin: false, allowImmediate: false, requireAll: true),
      AlarmIntensity.low => (allowOcr: true, allowInk: true, allowPin: true, allowImmediate: false, requireAll: true),
      AlarmIntensity.immediate => (allowOcr: false, allowInk: false, allowPin: false, allowImmediate: true, requireAll: false),
      AlarmIntensity.lowHigh => (allowOcr: true, allowInk: false, allowPin: false, allowImmediate: false, requireAll: false),
      AlarmIntensity.lowMedium => (allowOcr: true, allowInk: true, allowPin: false, allowImmediate: false, requireAll: false),
      AlarmIntensity.lowLow => (allowOcr: true, allowInk: true, allowPin: true, allowImmediate: false, requireAll: false),
    };
  }

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    RouteIntents.instance.clearRingRequest();
    if (widget.alarmId != null) {
      RingingState.instance.setCurrent(widget.alarmId);
    }
    _iosPlayer.playingStream.listen((p) {
      if (!mounted) return;
      setState(() => _iosPlaying = p);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _maybeStartIosCustomSound();
      await _applyImmersiveIfNeeded();
      await _maybeAutoStartOcrFlow();
    });
  }

  @override
  void dispose() {
    _restoreImmersiveIfNeeded();
    _iosPlayer.dispose();
    WakelockPlus.disable();
    _recognizer.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final alarmId = widget.alarmId;
    final alarm = alarmId == null ? null : AlarmStore.instance.byId(alarmId);
    final phrase = (widget.phraseOverride ?? alarm?.phrase ?? '').trim();
    final intensity = alarm?.intensity ?? AlarmIntensity.high;
    final isIosCustom = Platform.isIOS && alarm?.soundType == AlarmSoundType.iosPickedAudio;
    final isTestMode = alarm == null;
    final compact = widget.compactUi && !isTestMode;
    final p = isTestMode ? (allowOcr: true, allowInk: true, allowPin: true, allowImmediate: false, requireAll: false) : _policy(intensity);
    final requiredCount = isTestMode
        ? 1
        : p.requireAll
            ? (p.allowOcr ? 1 : 0) + (p.allowInk ? 1 : 0) + (p.allowPin ? 1 : 0)
            : 1;
    final doneCount = isTestMode
        ? (_lastOcr == null ? 0 : 1)
        : p.requireAll
            ? (p.allowOcr && _ocrOk ? 1 : 0) + (p.allowInk && _inkOk ? 1 : 0) + (p.allowPin && _pinOk ? 1 : 0)
            : 0;

    return PopScope(
      canPop: isTestMode,
      child: NavSafeScaffold(
        backgroundColor: cs.surface,
        appBar: compact
            ? null
            : AppBar(
                automaticallyImplyLeading: isTestMode,
                title: Text(isTestMode ? 'OCR 테스트' : '알람 울림'),
                actions: [
                  if (isTestMode)
                    IconButton(
                      tooltip: '닫기',
                      onPressed: () => context.pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                ],
              ),
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                cs.errorContainer.withValues(alpha: 0.35),
                cs.primaryContainer.withValues(alpha: 0.25),
                cs.surface,
              ],
            ),
          ),
          child: Stack(
            children: [
              compact
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                        Text(
                          phrase.isEmpty ? '(등록된 문장이 없습니다)' : phrase,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.displaySmall?.copyWith(
                                fontWeight: FontWeight.w900,
                                height: 1.12,
                              ),
                        ),
                        const SizedBox(height: 18),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: _status != null
                              ? Text(
                                  _status!,
                                  key: const ValueKey('status'),
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w900,
                                      ),
                                )
                              : _busy
                                  ? Column(
                                      key: const ValueKey('busy'),
                                      children: [
                                        const SizedBox(
                                          width: 28,
                                          height: 28,
                                          child: CircularProgressIndicator(strokeWidth: 3),
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          'OCR 중…',
                                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                                fontWeight: FontWeight.w900,
                                              ),
                                        ),
                                      ],
                                    )
                                  : Text(
                                      isTestMode
                                          ? '사진을 찍으면 OCR로 문장을 확인합니다.'
                                          : p.requireAll
                                              ? '진행: $doneCount / $requiredCount'
                                              : (!p.allowOcr && !p.allowInk && !p.allowPin && p.allowImmediate)
                                                  ? '바로 해제 버튼으로 해제하세요.'
                                                  : '원하는 방식으로 해제하세요.',
                                      key: const ValueKey('idle'),
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                            color: cs.onSurfaceVariant,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                        ),
                        if (_lastOcr != null || _lastInk != null) ...[
                          const SizedBox(height: 12),
                          if (_lastOcr != null)
                            Text(
                              '인식문자 : ${_lastOcr!}',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          if (_lastInk != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              '인식문자 : ${_lastInk!}',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ],
                        ],
                        const SizedBox(height: 18),
                        if (isTestMode || p.allowOcr)
                          FilledButton.tonalIcon(
                            onPressed: (_busy || _unlockBusy || (!isTestMode && p.requireAll && _ocrOk))
                                ? null
                                : () => _takeAndVerify(phrase, autoRetry: true, preDelayMs: 0),
                            icon: const Icon(Icons.camera_alt_rounded),
                            label: Text((!isTestMode && p.requireAll && _ocrOk) ? 'OCR 완료' : '사진 찍기(OCR)'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(58),
                              textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
                            ),
                          ),
                        if (p.allowInk) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: (_busy || _unlockBusy || (p.requireAll && _inkOk))
                                ? null
                                : () => _openHandwritingSheet(phrase, intensity: intensity),
                            icon: const Icon(Icons.draw_rounded),
                            label: Text(p.requireAll && _inkOk ? '필기 완료' : '직접 쓰기(필기)'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(54),
                              textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                            ),
                          ),
                        ],
                        if (p.allowPin) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: (_busy || _unlockBusy || (p.requireAll && _pinOk)) ? null : _pinStep,
                            icon: const Icon(Icons.lock_rounded),
                            label: Text(p.requireAll && _pinOk ? 'PIN 완료' : 'PIN 입력'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(54),
                              textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                            ),
                          ),
                        ],
                        if (!isTestMode && p.allowImmediate) ...[
                          const SizedBox(height: 10),
                          FilledButton(
                            onPressed: (_busy || _unlockBusy) ? null : _immediateUnlock,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(56),
                              backgroundColor: cs.error,
                              foregroundColor: cs.onError,
                              textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
                            ),
                            child: const Text('바로 해제'),
                          ),
                        ],
                          ],
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (isIosCustom) ...[
                              Row(
                                children: [
                                  Icon(
                                    _iosPlaying ? Icons.graphic_eq_rounded : Icons.music_note_rounded,
                                    color: cs.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _iosPlaying ? '커스텀 소리 재생 중' : '커스텀 소리 준비됨',
                                      style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                            ],
                            Text(
                              '종이에 아래 문장을 그대로 적고, 사진을 찍어주세요.',
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: cs.surface.withValues(alpha: 0.70),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.55)),
                              ),
                              child: Text(
                                phrase.isEmpty ? '(설정된 문장이 없습니다. 뒤로 돌아가 문장을 설정하세요.)' : phrase,
                                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                      fontWeight: FontWeight.w900,
                                      height: 1.25,
                                    ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            if (isTestMode || p.allowOcr)
                              FilledButton.icon(
                                onPressed: (_busy || _unlockBusy || (!isTestMode && p.requireAll && _ocrOk))
                                    ? null
                                    : () => _takeAndVerify(phrase, autoRetry: false),
                                icon: _busy
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.camera_alt_rounded),
                                label: Text(
                                  (!isTestMode && p.requireAll && _ocrOk) ? 'OCR 완료' : (_busy ? 'OCR 확인 중...' : '사진 찍고 확인(OCR)'),
                                ),
                              ),
                            if (p.allowInk) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: (_busy || _unlockBusy || (p.requireAll && _inkOk))
                                    ? null
                                    : () => _openHandwritingSheet(phrase, intensity: intensity),
                                icon: const Icon(Icons.draw_rounded),
                                label: Text(p.requireAll && _inkOk ? '필기 완료' : '직접 쓰기(필기)로 확인'),
                              ),
                            ],
                            if (p.allowPin) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: (_busy || _unlockBusy || (p.requireAll && _pinOk)) ? null : _pinStep,
                                icon: const Icon(Icons.lock_rounded),
                                label: Text(p.requireAll && _pinOk ? 'PIN 완료' : (_unlockBusy ? '확인 중...' : 'PIN 입력')),
                              ),
                            ],
                            if (!isTestMode && p.allowImmediate) ...[
                              const SizedBox(height: 10),
                              FilledButton(
                                onPressed: (_busy || _unlockBusy) ? null : _immediateUnlock,
                                style: FilledButton.styleFrom(
                                  backgroundColor: cs.error,
                                  foregroundColor: cs.onError,
                                  textStyle: const TextStyle(fontWeight: FontWeight.w900),
                                ),
                                child: const Text('바로 해제'),
                              ),
                            ],
                            if (kDebugMode && !isTestMode) ...[
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: _busy ? null : _stopAlarm,
                                icon: const Icon(Icons.stop_circle_outlined),
                                label: const Text('알람 정지(디버그)'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (_status != null) ...[
                      const SizedBox(height: 10),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            _status!,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                    if (_lastOcr != null) ...[
                      const SizedBox(height: 10),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'OCR 결과',
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 8),
                              SelectableText('인식문자 : ${_lastOcr!}'),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (_lastInk != null) ...[
                      const SizedBox(height: 10),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '필기 인식 결과',
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 8),
                              SelectableText('인식문자 : ${_lastInk!}'),
                            ],
                          ),
                        ),
                      ),
                    ],
                      ],
                    ),
              // 투명 오버레이(터치 잠금/네비 영역 차단)
              if (widget.alarmId != null)
                const TouchShieldLayer(
                  initialLockAll: false,
                  initialShieldNavArea: true,
                ),
              // OCR 테스트: 결과 표시 후 "대기" -> 터치하면 이전 화면으로
              if (isTestMode && _testWaitForTapToExit)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      setState(() => _testWaitForTapToExit = false);
                      if (!context.mounted) return;
                      context.pop();
                    },
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: cs.surface.withValues(alpha: 0.82),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.55)),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Text(
                              '화면을 터치하면 이전 화면으로 돌아갑니다.',
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w900),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _defaultInkLanguageTagForPhrase(String phrase) {
    final s = phrase.trim();
    if (s.isEmpty) return 'en-US';
    // 한글 음절/자모가 포함되면 한국어 모델 우선
    final hasHangul = RegExp(r'[가-힣\u1100-\u11FF\u3130-\u318F\uA960-\uA97F\uD7B0-\uD7FF]').hasMatch(s);
    return hasHangul ? 'ko-KR' : 'en-US';
  }

  Future<void> _openHandwritingSheet(String phrase, {required AlarmIntensity intensity}) async {
    final rootCtx = context;
    if (!Platform.isAndroid) {
      setState(() => _status = '필기 인식은 현재 Android에서만 지원합니다.');
      return;
    }
    if (phrase.trim().isEmpty) {
      setState(() => _status = '문장이 비어 있어요. 알람 설정에서 문장을 입력해 주세요.');
      return;
    }

    final initialTag = _defaultInkLanguageTagForPhrase(phrase);
    final recognized = await Navigator.of(rootCtx).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => HandwritingLandscapeScreen(
          phrase: phrase,
          initialLanguageTag: initialTag,
        ),
      ),
    );

    if (recognized == null || recognized.trim().isEmpty) return;
    setState(() => _lastInk = recognized.trim());
    final p = _policy(intensity);
    if (!p.requireAll) {
      setState(() => _status = '필기 완료! 알람을 끕니다.');
      await _finishUnlockNow();
      return;
    }

    _inkOk = true;
    if (!mounted) return;
    await _maybeFinishUnlock(intensity: intensity);
  }

  Future<void> _takeAndVerify(
    String phrase, {
    required bool autoRetry,
    int preDelayMs = 0,
  }) async {
    if (phrase.trim().isEmpty) {
      setState(() => _status = '문장이 비어 있어요. 알람 설정에서 문장을 입력해 주세요.');
      return;
    }
    if (_busy) return;

    setState(() {
      _busy = true;
      _status = null;
      _testWaitForTapToExit = false;
    });

    try {
      // 카메라 진입 직전에 네비게이션바를 최대한 숨김(완전 차단은 OS 정책상 불가).
      await _applyImmersiveIfNeeded();

      if (preDelayMs > 0) {
        setState(() => _status = '잠시 후 카메라가 열립니다…');
        await Future<void>.delayed(Duration(milliseconds: preDelayMs));
        if (!mounted) return;
      }

      final cam = await Permission.camera.request();
      if (!cam.isGranted) {
        setState(() => _status = '카메라 권한이 필요합니다.');
        return;
      }

      final picked = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
        preferredCameraDevice: CameraDevice.rear,
      );
      if (picked == null) {
        setState(() => _status = '촬영이 취소되었습니다. 다시 시도해 주세요.');
        return;
      }

      // 카메라 앱에서 돌아오면 다시 몰입모드 적용.
      await _applyImmersiveIfNeeded();

      final input = InputImage.fromFilePath(picked.path);
      final recognized = await _recognizer.processImage(input);
      final text = recognized.text.trim();
      setState(() => _lastOcr = text);

      final mode = SettingsStore.instance.ocrMatchMode;
      final threshold = SettingsStore.instance.ocrSimilarityThreshold;
      final ok = switch (mode) {
        'exact' => isExactMatch(phrase, text),
        'contains' => isContainsMatch(phrase, text),
        _ => similarityScore(phrase, text) >= threshold,
      };

      if (ok) {
        final isTestMode = widget.alarmId == null;
        if (isTestMode) {
          setState(() => _status = '일치 확인! 테스트 성공');
          await _stopAlarm();
          if (!mounted) return;
          setState(() => _testWaitForTapToExit = true);
          return;
        }

        final alarmId = widget.alarmId;
        final alarm = alarmId == null ? null : AlarmStore.instance.byId(alarmId);
        final intensity = alarm?.intensity ?? AlarmIntensity.high;
        final p = _policy(intensity);
        if (!p.requireAll) {
          setState(() => _status = 'OCR 완료! 알람을 끕니다.');
          await _finishUnlockNow();
          return;
        }

        _ocrOk = true;
        if (!mounted) return;
        await _maybeFinishUnlock(intensity: intensity);
      } else {
        setState(() => _status = '문장이 일치하지 않습니다. 다시 사진을 찍어주세요.');
        if (autoRetry && _autoRetryEnabled && mounted) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          if (!mounted) return;
          await _takeAndVerify(phrase, autoRetry: true);
        }
      }
    } catch (e) {
      setState(() => _status = 'OCR 처리 중 오류: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stopAlarm() async {
    if (Platform.isAndroid) {
      await AndroidAlarmPlatform.instance.stopCurrent();
    }
    if (Platform.isIOS) {
      await _iosPlayer.stop();
    }
    await RingingState.instance.setCurrent(null);
    // 라우터 리다이렉트 해제(특히 카메라 복귀 시 RingingGuard가 set한 경우)
    RouteIntents.instance.clearRingRequest();
  }

  Future<void> _pinStep() async {
    if (!SettingsStore.instance.emergencyPinEnabled) {
      setState(() => _status = 'PIN이 설정되어 있지 않습니다. 설정에서 PIN을 먼저 등록하세요.');
      return;
    }

    final pin = await _askForPin();
    if (pin == null) return;

    setState(() => _unlockBusy = true);
    try {
      final ok = _verifyPin(pin);
      if (!ok) {
        setState(() => _status = 'PIN이 틀렸습니다.');
        return;
      }
      final alarmId = widget.alarmId;
      final alarm = alarmId == null ? null : AlarmStore.instance.byId(alarmId);
      final intensity = alarm?.intensity ?? AlarmIntensity.high;
      final p = _policy(intensity);
      if (!p.requireAll) {
        setState(() => _status = 'PIN 확인! 알람을 끕니다.');
        await _finishUnlockNow();
        return;
      }

      _pinOk = true;
      if (!mounted) return;
      await _maybeFinishUnlock(intensity: intensity);
    } finally {
      if (mounted) setState(() => _unlockBusy = false);
    }
  }

  Future<void> _immediateUnlock() async {
    setState(() => _status = '바로 해제! 알람을 끕니다.');
    await _finishUnlockNow();
  }

  Future<void> _finishUnlockNow() async {
    await _stopAlarm();

    final alarmId = widget.alarmId;
    if (alarmId != null) {
      final alarm = AlarmStore.instance.byId(alarmId);
      if (alarm != null && alarm.enabled) {
        await AlarmScheduler.instance.schedule(alarm);
      }
    }

    if (!mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    RouteIntents.instance.clearRingRequest();
    context.go('/');
  }

  bool _verifyPin(String pin) {
    final salt = SettingsStore.instance.emergencyPinSalt;
    final hash = SettingsStore.instance.emergencyPinHash;
    if (salt == null || hash == null) return false;
    final bytes = utf8.encode('$salt|$pin');
    final digest = sha256.convert(bytes).toString();
    return digest == hash;
  }

  Future<String?> _askForPin() async {
    final controller = TextEditingController();
    final cs = Theme.of(context).colorScheme;
    final res = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('긴급 해제 PIN'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            obscureText: true,
            decoration: const InputDecoration(hintText: 'PIN 입력(숫자)'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: Text('취소', style: TextStyle(color: cs.onSurfaceVariant)),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
              child: const Text('확인'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (res == null || res.isEmpty) return null;
    return res;
  }

  Future<void> _maybeFinishUnlock({required AlarmIntensity intensity}) async {
    final p = _policy(intensity);
    final ok = (!p.allowOcr || _ocrOk) && (!p.allowInk || _inkOk) && (!p.allowPin || _pinOk);
    if (!ok) {
      final done =
          (p.allowOcr && _ocrOk ? 1 : 0) + (p.allowInk && _inkOk ? 1 : 0) + (p.allowPin && _pinOk ? 1 : 0);
      final total = (p.allowOcr ? 1 : 0) + (p.allowInk ? 1 : 0) + (p.allowPin ? 1 : 0);
      setState(() => _status = '진행: $done / $total');
      return;
    }

    setState(() => _status = '해제 성공! 알람을 끕니다.');
    await _finishUnlockNow();
  }

  Future<void> _maybeStartIosCustomSound() async {
    if (!mounted) return;
    if (!Platform.isIOS) return;
    final alarmId = widget.alarmId;
    if (alarmId == null) return;
    final alarm = AlarmStore.instance.byId(alarmId);
    if (alarm == null) return;
    if (alarm.soundType != AlarmSoundType.iosPickedAudio) return;
    final path = alarm.soundUri;
    if (path == null || path.isEmpty) return;
    try {
      await _iosPlayer.setFilePath(path);
      await _iosPlayer.setLoopMode(LoopMode.one);
      await _iosPlayer.play();
    } catch (_) {
      // iOS에서 파일이 사라졌거나 포맷이 맞지 않으면 조용히 실패
    }
  }

  Future<void> _maybeAutoStartOcrFlow() async {
    if (!mounted) return;
    // 실제 알람 화면에서만 자동으로 카메라를 띄움(테스트는 수동 버튼 유지).
    if (widget.alarmId == null) return;
    // iOS는 사용자 제스처 없이 카메라를 자동 실행하는 것이 제한될 수 있어 Android만 자동 실행.
    if (!Platform.isAndroid) return;
    // 잠금 해제 후 복귀 시에는 "버튼 화면"만 띄우기 위해 기본은 자동 촬영 OFF.
    if (!widget.autoStartCamera) return;
    if (_autoStarted) return;

    final alarmId = widget.alarmId!;
    final alarm = AlarmStore.instance.byId(alarmId);
    final phrase = (widget.phraseOverride ?? alarm?.phrase ?? '').trim();
    if (phrase.isEmpty) return;

    _autoStarted = true;
    _autoRetryEnabled = true;
    // 사진찍기 진입 전 1초 대기
    await _takeAndVerify(phrase, autoRetry: true, preDelayMs: 1000);
  }

  Future<void> _applyImmersiveIfNeeded() async {
    if (!mounted) return;
    // 실제 알람 울림 화면(테스트 모드 제외)에서만 네비게이션바를 숨김.
    if (widget.alarmId == null) return;
    if (_immersiveApplied) return;
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      _immersiveApplied = true;
    } catch (_) {
      // 플랫폼이 지원하지 않으면 무시
    }
  }

  void _restoreImmersiveIfNeeded() {
    if (!_immersiveApplied) return;
    _immersiveApplied = false;
    try {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (_) {
      // ignore
    }
  }
}


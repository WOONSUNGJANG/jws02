import 'dart:io';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import 'package:jws_alarm/src/models/alarm.dart';
import 'package:jws_alarm/src/services/audio_preview.dart';
import 'package:jws_alarm/src/services/android_alarm_platform.dart';
import 'package:jws_alarm/src/services/unlock_phrase_bank.dart';
import 'package:jws_alarm/src/state/alarm_store.dart';
import 'package:jws_alarm/src/state/settings_store.dart';
import 'package:jws_alarm/src/ui/widgets/nav_safe_scaffold.dart';

class AlarmEditScreen extends StatefulWidget {
  const AlarmEditScreen({super.key, this.alarmId});

  final String? alarmId;

  @override
  State<AlarmEditScreen> createState() => _AlarmEditScreenState();
}

class _AlarmEditScreenState extends State<AlarmEditScreen> {
  late TimeOfDay _time;
  late TextEditingController _phrase;
  AlarmSoundType _soundType = AlarmSoundType.alarm;
  String? _soundUri;
  bool _enabled = true;
  bool _previewing = false;
  Timer? _previewTimer;
  bool _loadingUnlockWord = false;
  AlarmIntensity _intensity = AlarmIntensity.lowLow;

  @override
  void initState() {
    super.initState();
    final existing = widget.alarmId == null ? null : AlarmStore.instance.byId(widget.alarmId!);
    _time = existing?.timeOfDay ?? TimeOfDay.now();
    _phrase = TextEditingController(text: existing?.phrase ?? '');
    // 새 알람 기본값: 쉬움
    _intensity = existing?.intensity ?? AlarmIntensity.lowLow;
    // 과거 값 호환
    if (_intensity == AlarmIntensity.basic) _intensity = AlarmIntensity.lowLow;
    _soundType = existing?.soundType ?? AlarmSoundType.alarm;
    _soundUri = existing?.soundUri;
    _enabled = existing?.enabled ?? true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 알람 수정 화면에 들어와도 항상 새 랜덤 문장으로 갱신
      _ensureRandomUnlockWord(force: true);
    });
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    AudioPreview.instance.stop();
    _phrase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isEdit = widget.alarmId != null;
    return NavSafeScaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: Text(isEdit ? '알람 수정' : '알람 추가'),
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
                  Text('시간', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _pickTime,
                          icon: const Icon(Icons.access_time_rounded),
                          label: Text('${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('사용', style: Theme.of(context).textTheme.labelMedium),
                          Switch.adaptive(
                            value: _enabled,
                            onChanged: (v) => setState(() => _enabled = v),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('알람 강도', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text(AlarmIntensity.low.label),
                        selected: _intensity == AlarmIntensity.low,
                        onSelected: (v) {
                          if (!v) return;
                          setState(() => _intensity = AlarmIntensity.low);
                        },
                      ),
                      ChoiceChip(
                        label: Text(AlarmIntensity.medium.label),
                        selected: _intensity == AlarmIntensity.medium,
                        onSelected: (v) {
                          if (!v) return;
                          setState(() => _intensity = AlarmIntensity.medium);
                        },
                      ),
                      ChoiceChip(
                        label: Text(AlarmIntensity.high.label),
                        selected: _intensity == AlarmIntensity.high,
                        onSelected: (v) {
                          if (!v) return;
                          setState(() => _intensity = AlarmIntensity.high);
                        },
                      ),
                      ChoiceChip(
                        label: Text(AlarmIntensity.lowLow.label),
                        selected: _intensity == AlarmIntensity.lowLow,
                        onSelected: (v) {
                          if (!v) return;
                          setState(() => _intensity = AlarmIntensity.lowLow);
                        },
                      ),
                      ChoiceChip(
                        label: Text(AlarmIntensity.immediate.label),
                        selected: _intensity == AlarmIntensity.immediate,
                        onSelected: (v) {
                          if (!v) return;
                          setState(() => _intensity = AlarmIntensity.immediate);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Card(
                    color: cs.surface.withValues(alpha: 0.82),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.55)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            switch (_intensity) {
                              AlarmIntensity.low => '최고어려움: 사진 OCR + 직접쓰기(필기) + PIN까지 모두 통과해야 해제',
                              AlarmIntensity.medium => '어려움: 사진 OCR + 직접쓰기(필기) 모두 통과해야 해제',
                              AlarmIntensity.high => '보통: 사진 OCR만 통과하면 해제',
                              AlarmIntensity.lowLow => '쉬움: (OCR/필기/PIN 중) 그중 1개만 성공하면 해제',
                              AlarmIntensity.immediate => '바로해제: 버튼 한 번으로 즉시 해제',
                              // 과거 호환용(선택지에서 숨김)
                              AlarmIntensity.lowHigh => '쉬움: (OCR/필기/PIN 중) 그중 1개만 성공하면 해제',
                              AlarmIntensity.lowMedium => '쉬움: (OCR/필기/PIN 중) 그중 1개만 성공하면 해제',
                              AlarmIntensity.basic => '보통: 사진 OCR만 통과하면 해제',
                            },
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ),
                    ),
                  ),
                  // 설명 문구 제거
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('소리', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  AnimatedBuilder(
                    animation: SettingsStore.instance,
                    builder: (context, _) {
                      final forceMax = SettingsStore.instance.previewForceMax;
                      final timeout = SettingsStore.instance.previewTimeoutSeconds;
                      final smallText = Theme.of(context).textTheme.bodySmall;
                      const vd = VisualDensity(horizontal: -2, vertical: -2);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: DropdownMenu<AlarmSoundType>(
                                  initialSelection: _soundType,
                                  onSelected: (v) async {
                                    if (v == null) return;
                                    await _stopPreviewIfNeeded();
                                    setState(() {
                                      _soundType = v;
                                      if (_soundType != AlarmSoundType.androidPickedRingtone &&
                                          _soundType != AlarmSoundType.androidPickedAudio &&
                                          _soundType != AlarmSoundType.iosPickedAudio) {
                                        _soundUri = null;
                                      }
                                    });
                                  },
                                  dropdownMenuEntries: _soundEntries(),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                tooltip: _previewing ? '정지' : '미리듣기',
                                onPressed: _canPreview() ? () => _togglePreview(forceMax: forceMax, timeoutSec: timeout) : null,
                                icon: Icon(_previewing ? Icons.stop_rounded : Icons.play_arrow_rounded),
                                visualDensity: vd,
                                constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                                padding: EdgeInsets.zero,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                ChoiceChip(
                                  label: Text('일반', style: smallText),
                                  selected: !forceMax,
                                  onSelected: (v) => SettingsStore.instance.setPreviewForceMax(!v),
                                  visualDensity: vd,
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                const SizedBox(width: 8),
                                ChoiceChip(
                                  label: Text('강제 최대', style: smallText),
                                  selected: forceMax,
                                  onSelected: (v) => SettingsStore.instance.setPreviewForceMax(v),
                                  visualDensity: vd,
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                const SizedBox(width: 8),
                                InputChip(
                                  label: Text('자동 정지: ${timeout}s', style: smallText),
                                  onPressed: () => _pickTimeout(context, timeout),
                                  visualDensity: vd,
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            Platform.isAndroid
                                ? '“강제 최대”는 미리듣기 중 알람 볼륨을 최대로 올립니다.'
                                : 'iOS는 시스템 볼륨을 강제할 수 없어 “강제 최대”가 제한될 수 있습니다.',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      );
                    },
                  ),
                  if (_needsPickUi()) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _soundUri == null ? '선택된 소리 없음' : '선택됨: ${_shortUri(_soundUri!)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.tonal(
                          onPressed: () async {
                            final uri = await _pickSoundUri();
                            if (!mounted) return;
                            if (uri == null || uri.isEmpty) return;
                            setState(() => _soundUri = uri);
                          },
                          child: const Text('선택'),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: '해제',
                          onPressed: () => setState(() => _soundUri = null),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check_rounded),
            label: const Text('저장'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _loadingUnlockWord
                ? null
                : () async {
                    // OCR 테스트는 "테스트용 문장"을 매번 랜덤으로 새로 선택한다.
                    await _ensureRandomUnlockWord(force: true);
                    if (!context.mounted) return;
                    final phrase = _phrase.text.trim();
                    final qp = phrase.isEmpty ? '' : '?phrase=${Uri.encodeComponent(phrase)}';
                    context.push('/ring$qp');
                  },
            icon: const Icon(Icons.camera_alt_rounded),
            label: const Text('OCR 테스트(사진 찍고 비교)'),
          ),
          if (isEdit) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                await AlarmStore.instance.remove(widget.alarmId!);
                if (context.mounted) context.pop();
              },
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('삭제'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked == null) return;
    setState(() => _time = picked);
  }

  Future<void> _save() async {
    final needsUri =
        (Platform.isAndroid &&
            (_soundType == AlarmSoundType.androidPickedRingtone || _soundType == AlarmSoundType.androidPickedAudio)) ||
        (Platform.isIOS && _soundType == AlarmSoundType.iosPickedAudio);
    final uri = needsUri ? _soundUri : null;
    await AlarmStore.instance.upsert(
      id: widget.alarmId,
      hour: _time.hour,
      minute: _time.minute,
      phrase: _phrase.text.trim(),
      intensity: _intensity,
      soundType: _soundType,
      soundUri: uri,
      enabled: _enabled,
    );
    if (mounted) context.pop();
  }

  Future<void> _ensureRandomUnlockWord({required bool force}) async {
    if (_loadingUnlockWord) return;
    setState(() => _loadingUnlockWord = true);
    try {
      await UnlockPhraseBank.instance.ensureLoaded();
      if (!mounted) return;

      final current = _phrase.text.trim();
      if (!force && current.isNotEmpty) {
        // 이미 문장이 설정되어 있으면 그대로 유지
        return;
      }

      final picked = UnlockPhraseBank.instance.pickRandom();
      _phrase.text = picked.word;
    } catch (_) {
      // 로드 실패 시 기존 입력값(있다면) 유지
    } finally {
      if (mounted) setState(() => _loadingUnlockWord = false);
    }
  }

  List<DropdownMenuEntry<AlarmSoundType>> _soundEntries() {
    final entries = <DropdownMenuEntry<AlarmSoundType>>[
      const DropdownMenuEntry(value: AlarmSoundType.alarm, label: '기본 알람음(권장)'),
      const DropdownMenuEntry(value: AlarmSoundType.ringtone, label: '기본 벨소리'),
      const DropdownMenuEntry(value: AlarmSoundType.notification, label: '기본 알림음'),
    ];
    if (Platform.isAndroid) {
      entries.addAll(const [
        DropdownMenuEntry(value: AlarmSoundType.androidPickedRingtone, label: '벨소리에서 선택(Android)'),
        DropdownMenuEntry(value: AlarmSoundType.androidPickedAudio, label: '내 파일(mp3) 선택(Android)'),
      ]);
    }
    if (Platform.isIOS) {
      entries.add(const DropdownMenuEntry(value: AlarmSoundType.iosPickedAudio, label: '내 파일(mp3) 선택(iOS)'));
    }
    return entries;
  }

  bool _needsPickUi() {
    if (Platform.isAndroid) {
      return _soundType == AlarmSoundType.androidPickedRingtone || _soundType == AlarmSoundType.androidPickedAudio;
    }
    if (Platform.isIOS) {
      return _soundType == AlarmSoundType.iosPickedAudio;
    }
    return false;
  }

  bool _canPreview() {
    if (_soundType == AlarmSoundType.androidPickedRingtone ||
        _soundType == AlarmSoundType.androidPickedAudio ||
        _soundType == AlarmSoundType.iosPickedAudio) {
      return _soundUri != null && _soundUri!.isNotEmpty;
    }
    return Platform.isAndroid || Platform.isIOS;
  }

  Future<String?> _pickSoundUri() async {
    if (Platform.isAndroid) {
      return _soundType == AlarmSoundType.androidPickedRingtone
          ? AndroidAlarmPlatform.instance.pickRingtoneUri()
          : AndroidAlarmPlatform.instance.pickAudioFileUri();
    }
    if (Platform.isIOS) {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.audio,
        allowMultiple: false,
        withData: false,
      );
      final path = picked?.files.single.path;
      if (path == null) return null;

      final dir = await getApplicationDocumentsDirectory();
      final src = File(path);
      final safeName = (picked!.files.single.name).replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final dst = File('${dir.path}/alarm_audio_$safeName');
      if (await dst.exists()) {
        return dst.path;
      }
      await src.copy(dst.path);
      return dst.path;
    }
    return null;
  }

  Future<void> _togglePreview({required bool forceMax, required int timeoutSec}) async {
    if (_previewing) {
      await _stopPreviewIfNeeded();
      return;
    }
    setState(() => _previewing = true);
    try {
      _previewTimer?.cancel();
      _previewTimer = Timer(Duration(seconds: timeoutSec), () async {
        await _stopPreviewIfNeeded();
      });
      await AudioPreview.instance.play(soundType: _soundType, soundUri: _soundUri, forceMaxVolume: forceMax);
    } catch (_) {
      await AudioPreview.instance.stop();
      if (mounted) setState(() => _previewing = false);
    }
  }

  Future<void> _stopPreviewIfNeeded() async {
    if (!_previewing) return;
    _previewTimer?.cancel();
    _previewTimer = null;
    await AudioPreview.instance.stop();
    if (mounted) setState(() => _previewing = false);
  }

  Future<void> _pickTimeout(BuildContext context, int current) async {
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
                trailing: s == current ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.of(ctx).pop(s),
              ),
          ],
        );
      },
    );
    if (picked == null) return;
    await SettingsStore.instance.setPreviewTimeoutSeconds(picked);
  }

  String _shortUri(String uri) {
    final i = uri.lastIndexOf('/');
    if (i <= 0 || i == uri.length - 1) return uri;
    return uri.substring(i + 1);
  }
}

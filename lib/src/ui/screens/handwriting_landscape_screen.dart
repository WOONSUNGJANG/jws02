import 'dart:io';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:jws_alarm/src/services/digital_ink_platform.dart';
import 'package:jws_alarm/src/ui/widgets/digital_ink_pad.dart';
import 'package:jws_alarm/src/ui/widgets/touch_shield_layer.dart';
import 'package:jws_alarm/src/state/settings_store.dart';
import 'package:jws_alarm/src/utils/text_match.dart';

class HandwritingLandscapeScreen extends StatefulWidget {
  const HandwritingLandscapeScreen({
    super.key,
    required this.phrase,
    required this.initialLanguageTag,
  });

  final String phrase;
  final String initialLanguageTag; // 'ko-KR' | 'en-US'

  @override
  State<HandwritingLandscapeScreen> createState() => _HandwritingLandscapeScreenState();
}

class _HandwritingLandscapeScreenState extends State<HandwritingLandscapeScreen> {
  final _padController = DigitalInkPadController();

  List<List<DigitalInkPoint>> _strokes = <List<DigitalInkPoint>>[];
  String _langTag = 'en-US';

  bool _modelBusy = false;
  int? _modelProgress; // 0~100 (추정치)
  bool _recognizeBusy = false;
  String? _status;
  String? _recognized;

  @override
  void initState() {
    super.initState();
    _langTag = widget.initialLanguageTag;
    // 가로모드 + 시스템 UI 최소화로 필기 공간 최대 확보
    // ignore: discarded_futures
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    // ignore: discarded_futures
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    // ignore: discarded_futures
    _ensureModel();
  }

  @override
  void dispose() {
    // 화면을 닫으면 앱 기본(세로)으로 복구
    // ignore: discarded_futures
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    // ignore: discarded_futures
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _ensureModel() async {
    if (!Platform.isAndroid) return;
    if (_modelBusy) return;
    setState(() {
      _modelBusy = true;
      _modelProgress = 0;
      _status = '필기 모델 준비 중…';
    });
    var progress = 0;
    Timer? ticker;
    try {
      final has = await DigitalInkPlatform.instance.hasModel(_langTag);
      if (!has) {
        // ML Kit 원격 모델 다운로드는 실제 진행률을 제공하지 않아,
        // UI에서는 추정치(0→95%)로 표시 후 완료 시 100%로 확정한다.
        ticker = Timer.periodic(const Duration(milliseconds: 220), (_) {
          if (!mounted) return;
          if (progress >= 95) return;
          progress += 1;
          setState(() => _modelProgress = progress);
        });
        await DigitalInkPlatform.instance.downloadModel(_langTag);
      }
      if (!mounted) return;
      setState(() {
        _modelProgress = 100;
        _status = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = '모델 준비 실패: $e');
    } finally {
      ticker?.cancel();
      if (mounted) setState(() => _modelBusy = false);
    }
  }

  Future<void> _recognizeAndVerify() async {
    if (!Platform.isAndroid) {
      setState(() => _status = '필기 인식은 Android에서만 지원합니다.');
      return;
    }
    if (_recognizeBusy || _modelBusy) return;
    if (_strokes.isEmpty) {
      setState(() => _status = '먼저 글자를 써주세요.');
      return;
    }
    setState(() {
      _recognizeBusy = true;
      _status = '인식 중…';
    });
    try {
      await _ensureModel();
      final res = await DigitalInkPlatform.instance.recognize(languageTag: _langTag, strokes: _strokes);
      final candidates = <String>{
        res.text.trim(),
        ...res.candidates.map((e) => e.trim()),
      }.where((s) => s.isNotEmpty).toList(growable: false);

      final text = candidates.isEmpty ? '' : candidates.first;
      if (!mounted) return;
      setState(() {
        _recognized = text.isEmpty ? null : text;
        _status = text.isEmpty ? '인식 결과가 없어요. 다시 써주세요.' : null;
      });

      if (text.isEmpty) return;

      final phrase = widget.phrase.trim();
      final mode = SettingsStore.instance.ocrMatchMode;
      final threshold = SettingsStore.instance.ocrSimilarityThreshold;
      String? picked;
      var bestScore = -1.0;
      for (final c in candidates) {
        final ok = switch (mode) {
          'exact' => isExactMatch(phrase, c),
          'contains' => isContainsMatch(phrase, c),
          _ => similarityScore(phrase, c) >= threshold,
        };
        if (ok) {
          picked = c;
          break;
        }
        // fuzzy일 때만 "가장 가까운 후보"를 기록
        if (mode != 'exact' && mode != 'contains') {
          final s = similarityScore(phrase, c);
          if (s > bestScore) {
            bestScore = s;
            picked = c;
          }
        }
      }

      final finalOk = switch (mode) {
        'exact' => picked != null && isExactMatch(phrase, picked),
        'contains' => picked != null && isContainsMatch(phrase, picked),
        _ => picked != null && similarityScore(phrase, picked) >= threshold,
      };

      if (!finalOk) {
        if (!mounted) return;
        setState(() {
          _recognized = picked;
          _status = '문장이 일치하지 않습니다. 다시 써주세요.';
        });
        return;
      }

      if (!mounted) return;
      // 일치한(또는 가장 잘 맞는) 후보를 반환
      Navigator.of(context).pop(picked);
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = '인식 오류: $e');
    } finally {
      if (mounted) setState(() => _recognizeBusy = false);
    }
  }

  void _clear() {
    _padController.clear();
    setState(() {
      _strokes = <List<DigitalInkPoint>>[];
      _recognized = null;
      _status = null;
    });
  }

  Future<void> _setLanguage(String tag) async {
    if (_langTag == tag) return;
    setState(() {
      _langTag = tag;
      _recognized = null;
      _status = '언어 변경…';
    });
    await _ensureModel();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final phrase = widget.phrase.trim();

    return Scaffold(
      backgroundColor: cs.surface,
      body: Stack(
        children: [
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              // 좌측: 문장/상태/버튼
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '직접 쓰기(가로모드)',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                          ),
                        ),
                        IconButton(
                          tooltip: '닫기',
                          onPressed: () => Navigator.of(context).pop(null),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.55)),
                      ),
                      child: Text(
                        phrase,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900, height: 1.2),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('한국어'),
                          selected: _langTag == 'ko-KR',
                          onSelected: (_modelBusy || _recognizeBusy) ? null : (v) => v ? _setLanguage('ko-KR') : null,
                        ),
                        ChoiceChip(
                          label: const Text('영어'),
                          selected: _langTag == 'en-US',
                          onSelected: (_modelBusy || _recognizeBusy) ? null : (v) => v ? _setLanguage('en-US') : null,
                        ),
                        if (_modelBusy && _modelProgress != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 120,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: (_modelProgress!.clamp(0, 100)) / 100.0,
                                    minHeight: 10,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text('${_modelProgress!.clamp(0, 100)}%'),
                            ],
                          )
                        else if (_modelBusy)
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                              SizedBox(width: 8),
                              Text('모델 준비 중…'),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_status != null) ...[
                      Text(_status!, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                    ],
                    if (_recognized != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.55)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '인식 결과',
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 6),
                            SelectableText('인식문자 : ${_recognized!}'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: (_modelBusy || _recognizeBusy) ? null : _clear,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('지우기'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: (_modelBusy || _recognizeBusy) ? null : _recognizeAndVerify,
                            icon: _recognizeBusy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.check_rounded),
                            label: Text(_recognizeBusy ? '인식 중…' : '인식/확인'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // 우측: 최대한 넓은 필기 패드
              Expanded(
                // 기존(2:3) 대비 필기 영역을 약 30% 확대(2:7)
                flex: 7,
                child: DigitalInkPad(
                  controller: _padController,
                  onChanged: (s) => _strokes = s,
                  strokeWidth: 6,
                  backgroundColor: cs.surface,
                ),
              ),
                ],
              ),
            ),
          ),
          const TouchShieldLayer(
            initialLockAll: false,
            initialShieldNavArea: true,
            showControls: false,
          ),
        ],
      ),
    );
  }
}


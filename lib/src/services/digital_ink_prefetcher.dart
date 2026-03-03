import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:jws_alarm/src/services/digital_ink_platform.dart';

class DigitalInkPrefetcher {
  DigitalInkPrefetcher._();
  static final DigitalInkPrefetcher instance = DigitalInkPrefetcher._();

  /// Android에서만 의미가 있습니다(모델 다운로드/캐시).
  /// - [languageTags] 예: ['ko-KR', 'en-US']
  Future<DigitalInkPrefetchResult> prefetchModels({
    required List<String> languageTags,
    Duration timeoutPerModel = const Duration(minutes: 5),
  }) async {
    final results = <String, DigitalInkModelPrefetchState>{};

    for (final tag in languageTags) {
      try {
        final already = await DigitalInkPlatform.instance.hasModel(tag).timeout(const Duration(seconds: 10));
        if (already) {
          results[tag] = DigitalInkModelPrefetchState.alreadyDownloaded;
          continue;
        }

        await DigitalInkPlatform.instance.downloadModel(tag).timeout(timeoutPerModel);
        final ok = await DigitalInkPlatform.instance.hasModel(tag).timeout(const Duration(seconds: 10));
        results[tag] = ok ? DigitalInkModelPrefetchState.downloaded : DigitalInkModelPrefetchState.failed;
      } catch (_) {
        results[tag] = DigitalInkModelPrefetchState.failed;
      }
    }

    return DigitalInkPrefetchResult(results: Map<String, DigitalInkModelPrefetchState>.unmodifiable(results));
  }

  /// 진행률(0~100)을 UI에 표시하기 위한 "추정" 프리패치.
  /// ML Kit 원격 모델 다운로드는 실제 퍼센트 콜백을 제공하지 않아,
  /// 0→(각 모델 구간의 95%)까지는 시간 기반으로 올리고 완료 시 구간 끝 퍼센트로 확정한다.
  Future<DigitalInkPrefetchResult> prefetchModelsWithEstimatedProgress({
    required List<String> languageTags,
    required void Function(int percent, String message) onProgress,
    Duration timeoutPerModel = const Duration(minutes: 5),
  }) async {
    final tags = languageTags.where((e) => e.trim().isNotEmpty).toList(growable: false);
    if (tags.isEmpty) {
      onProgress(0, '다운로드할 모델이 없습니다.');
      return const DigitalInkPrefetchResult(results: {});
    }

    final results = <String, DigitalInkModelPrefetchState>{};
    final total = tags.length;

    for (var i = 0; i < tags.length; i++) {
      final tag = tags[i];
      final base = ((i * 100) / total).floor();
      final end = (((i + 1) * 100) / total).floor();
      final target = math.max(base, end - 5); // 끝 5%는 완료 시 확정

      onProgress(base, '$tag 모델 확인 중…');

      Timer? ticker;
      var current = base;
      void startTicker(String msg) {
        ticker?.cancel();
        ticker = Timer.periodic(const Duration(milliseconds: 220), (_) {
          if (current >= target) return;
          current += 1;
          onProgress(current, msg);
        });
      }

      try {
        final already = await DigitalInkPlatform.instance.hasModel(tag).timeout(const Duration(seconds: 10));
        if (already) {
          results[tag] = DigitalInkModelPrefetchState.alreadyDownloaded;
          onProgress(end, '$tag 모델: 이미 설치됨');
          continue;
        }

        startTicker('$tag 모델 다운로드 중… (진행률은 추정치)');
        await DigitalInkPlatform.instance.downloadModel(tag).timeout(timeoutPerModel);
        final ok = await DigitalInkPlatform.instance.hasModel(tag).timeout(const Duration(seconds: 10));
        results[tag] = ok ? DigitalInkModelPrefetchState.downloaded : DigitalInkModelPrefetchState.failed;
        onProgress(end, ok ? '$tag 모델 다운로드 완료' : '$tag 모델 다운로드 실패');
      } catch (_) {
        results[tag] = DigitalInkModelPrefetchState.failed;
        onProgress(end, '$tag 모델 다운로드 실패');
      } finally {
        ticker?.cancel();
      }
    }

    onProgress(100, '필기 모델 준비 완료');
    return DigitalInkPrefetchResult(results: Map<String, DigitalInkModelPrefetchState>.unmodifiable(results));
  }

  /// 앱 시작 시 “조용히” 사전 다운로드를 시도합니다.
  /// 실패해도 앱 동작을 막지 않습니다.
  Future<void> prefetchInBackground() async {
    // Web/데스크톱에서는 의미 없거나 지원이 제한될 수 있어 Android만 시도
    if (kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android) return;

    try {
      await prefetchModels(
        languageTags: const ['ko-KR', 'en-US'],
        timeoutPerModel: const Duration(minutes: 5),
      );
    } catch (_) {
      // ignore
    }
  }
}

enum DigitalInkModelPrefetchState {
  alreadyDownloaded,
  downloaded,
  failed,
}

class DigitalInkPrefetchResult {
  const DigitalInkPrefetchResult({required this.results});

  final Map<String, DigitalInkModelPrefetchState> results;

  bool get allOk => results.isNotEmpty && results.values.every((v) => v != DigitalInkModelPrefetchState.failed);
}


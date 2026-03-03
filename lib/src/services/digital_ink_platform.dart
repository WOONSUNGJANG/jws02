import 'package:flutter/services.dart';

class DigitalInkPlatform {
  DigitalInkPlatform._();
  static final DigitalInkPlatform instance = DigitalInkPlatform._();

  static const MethodChannel _ch = MethodChannel('jws_alarm/ink');

  Future<bool> hasModel(String languageTag) async {
    final ok = await _ch.invokeMethod<bool>('hasModel', {'languageTag': languageTag});
    return ok ?? false;
  }

  Future<void> downloadModel(String languageTag) async {
    await _ch.invokeMethod<bool>('downloadModel', {'languageTag': languageTag});
  }

  Future<void> deleteModel(String languageTag) async {
    await _ch.invokeMethod<bool>('deleteModel', {'languageTag': languageTag});
  }

  Future<DigitalInkRecognitionResult> recognize({
    required String languageTag,
    required List<List<DigitalInkPoint>> strokes,
  }) async {
    final payload = <String, Object?>{
      'languageTag': languageTag,
      'strokes': [
        for (final s in strokes)
          [
            for (final p in s) {'x': p.x, 'y': p.y, 't': p.t},
          ],
      ],
    };

    final res = await _ch.invokeMethod<Map<Object?, Object?>>('recognize', payload);
    final map = (res ?? const <Object?, Object?>{}).cast<Object?, Object?>();
    final text = (map['text'] as String?) ?? '';
    final candidatesAny = map['candidates'];
    final candidates = (candidatesAny is List)
        ? candidatesAny.map((e) => e?.toString() ?? '').where((s) => s.isNotEmpty).toList(growable: false)
        : const <String>[];
    return DigitalInkRecognitionResult(text: text, candidates: candidates);
  }
}

class DigitalInkPoint {
  const DigitalInkPoint({
    required this.x,
    required this.y,
    required this.t,
  });

  final double x;
  final double y;
  final int t;
}

class DigitalInkRecognitionResult {
  const DigitalInkRecognitionResult({
    required this.text,
    required this.candidates,
  });

  final String text;
  final List<String> candidates;
}


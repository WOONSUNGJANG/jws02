import 'dart:convert';

import 'package:flutter/material.dart';

enum AlarmSoundType { alarm, ringtone, notification, androidPickedRingtone, androidPickedAudio, iosPickedAudio }

enum AlarmIntensity {
  basic,
  high,
  medium,
  low,
  immediate,
  lowHigh,
  lowMedium,
  lowLow;

  String get label => switch (this) {
        AlarmIntensity.basic => '기본',
        AlarmIntensity.low => '최고어려움',
        AlarmIntensity.medium => '어려움',
        AlarmIntensity.high => '보통',
        AlarmIntensity.lowLow => '쉬움',
        AlarmIntensity.immediate => '바로해제',
        // 과거 호환용(선택지에서 숨김): 저장된 값이 있으면 쉬움으로 변환됨
        AlarmIntensity.lowHigh => '쉬움',
        AlarmIntensity.lowMedium => '쉬움',
      };
}

class Alarm {
  Alarm({
    required this.id,
    required this.hour,
    required this.minute,
    required this.phrase,
    required this.intensity,
    required this.soundType,
    required this.soundUri,
    required this.enabled,
  });

  final String id;
  final int hour;
  final int minute;
  final String phrase;
  final AlarmIntensity intensity;
  final AlarmSoundType soundType;
  /// Android에서 선택된 벨소리/오디오 파일(Content URI)을 저장.
  /// `soundType`이 `androidPickedRingtone` 또는 `androidPickedAudio`일 때 사용.
  final String? soundUri;
  final bool enabled;

  TimeOfDay get timeOfDay => TimeOfDay(hour: hour, minute: minute);

  Alarm copyWith({
    int? hour,
    int? minute,
    String? phrase,
    AlarmIntensity? intensity,
    AlarmSoundType? soundType,
    String? soundUri,
    bool? enabled,
  }) {
    return Alarm(
      id: id,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      phrase: phrase ?? this.phrase,
      intensity: intensity ?? this.intensity,
      soundType: soundType ?? this.soundType,
      soundUri: soundUri ?? this.soundUri,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'hour': hour,
        'minute': minute,
        'phrase': phrase,
        'intensity': intensity.name,
        'soundType': soundType.name,
        'soundUri': soundUri,
        'enabled': enabled,
      };

  static Alarm fromJson(Map<String, Object?> json) {
    final st = (json['soundType'] as String?) ?? AlarmSoundType.alarm.name;
    final intensityName = (json['intensity'] as String?) ?? AlarmIntensity.high.name;
    return Alarm(
      id: json['id'] as String,
      hour: (json['hour'] as num).toInt(),
      minute: (json['minute'] as num).toInt(),
      phrase: (json['phrase'] as String?) ?? '',
      // 과거 4/5단계(하상/하중)는 제거되어 "쉬움"으로 안전 변환
      intensity: switch (intensityName) {
        'lowHigh' || 'lowMedium' => AlarmIntensity.lowLow,
        // 과거 "기본"은 삭제되어 "보통"으로 안전 변환
        'basic' => AlarmIntensity.high,
        _ => AlarmIntensity.values.firstWhere(
            (e) => e.name == intensityName,
            orElse: () => AlarmIntensity.high,
          ),
      },
      soundType: AlarmSoundType.values.firstWhere(
        (e) => e.name == st,
        orElse: () => AlarmSoundType.alarm,
      ),
      soundUri: json['soundUri'] as String?,
      enabled: (json['enabled'] as bool?) ?? true,
    );
  }

  static String encodeList(List<Alarm> alarms) =>
      jsonEncode(alarms.map((a) => a.toJson()).toList(growable: false));

  static List<Alarm> decodeList(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return <Alarm>[];
    return decoded
        .whereType<Map>()
        .map((m) => Alarm.fromJson(m.cast<String, Object?>()))
        .toList(growable: false);
  }
}


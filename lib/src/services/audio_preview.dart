import 'dart:io';

import 'package:just_audio/just_audio.dart';

import 'package:jws_alarm/src/models/alarm.dart';
import 'package:jws_alarm/src/services/android_alarm_platform.dart';

class AudioPreview {
  AudioPreview._();
  static final AudioPreview instance = AudioPreview._();

  final AudioPlayer _iosPlayer = AudioPlayer();

  Future<void> play({
    required AlarmSoundType soundType,
    required String? soundUri,
    required bool forceMaxVolume,
  }) async {
    if (Platform.isAndroid) {
      await AndroidAlarmPlatform.instance.playPreview(
        soundType: soundType,
        soundUri: soundUri,
        forceMaxVolume: forceMaxVolume,
      );
      return;
    }
    if (Platform.isIOS) {
      if (soundType != AlarmSoundType.iosPickedAudio) return;
      if (soundUri == null || soundUri.isEmpty) return;
      await _iosPlayer.setFilePath(soundUri);
      await _iosPlayer.setLoopMode(LoopMode.one);
      await _iosPlayer.play();
    }
  }

  Future<void> stop() async {
    if (Platform.isAndroid) {
      await AndroidAlarmPlatform.instance.stopPreview();
      return;
    }
    if (Platform.isIOS) {
      await _iosPlayer.stop();
    }
  }

  Future<void> dispose() async {
    await _iosPlayer.dispose();
  }
}


import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsStore extends ChangeNotifier {
  SettingsStore._();
  static final SettingsStore instance = SettingsStore._();

  static const _kPreviewForceMax = 'preview_force_max_v1';
  static const _kPreviewTimeoutSec = 'preview_timeout_sec_v1';
  static const _kOcrMatchMode = 'ocr_match_mode_v1';
  static const _kOcrThreshold = 'ocr_similarity_threshold_v1';
  static const _kEmergencyPinSalt = 'emergency_pin_salt_v1';
  static const _kEmergencyPinHash = 'emergency_pin_hash_v1';
  static const _kLockAlarmVolume = 'lock_alarm_volume_v1';

  SharedPreferences? _prefs;

  bool _previewForceMax = true;
  int _previewTimeoutSeconds = 10;

  String _ocrMatchMode = 'fuzzy'; // exact | contains | fuzzy
  double _ocrSimilarityThreshold = 0.82;

  String? _emergencyPinSalt;
  String? _emergencyPinHash;
  bool _lockAlarmVolumeWhileRinging = true;

  bool get previewForceMax => _previewForceMax;
  int get previewTimeoutSeconds => _previewTimeoutSeconds;

  String get ocrMatchMode => _ocrMatchMode;
  double get ocrSimilarityThreshold => _ocrSimilarityThreshold;

  bool get emergencyPinEnabled => (_emergencyPinSalt?.isNotEmpty ?? false) && (_emergencyPinHash?.isNotEmpty ?? false);
  bool get lockAlarmVolumeWhileRinging => _lockAlarmVolumeWhileRinging;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _previewForceMax = _prefs?.getBool(_kPreviewForceMax) ?? true;
    _previewTimeoutSeconds = _prefs?.getInt(_kPreviewTimeoutSec) ?? 10;
    if (_previewTimeoutSeconds < 3) _previewTimeoutSeconds = 3;
    if (_previewTimeoutSeconds > 60) _previewTimeoutSeconds = 60;

    _ocrMatchMode = _prefs?.getString(_kOcrMatchMode) ?? 'fuzzy';
    if (!{'exact', 'contains', 'fuzzy'}.contains(_ocrMatchMode)) _ocrMatchMode = 'fuzzy';

    _ocrSimilarityThreshold = _prefs?.getDouble(_kOcrThreshold) ?? 0.82;
    if (_ocrSimilarityThreshold < 0.60) _ocrSimilarityThreshold = 0.60;
    if (_ocrSimilarityThreshold > 0.98) _ocrSimilarityThreshold = 0.98;

    _emergencyPinSalt = _prefs?.getString(_kEmergencyPinSalt);
    _emergencyPinHash = _prefs?.getString(_kEmergencyPinHash);
    _lockAlarmVolumeWhileRinging = _prefs?.getBool(_kLockAlarmVolume) ?? true;
    notifyListeners();
  }

  Future<void> setPreviewForceMax(bool v) async {
    _previewForceMax = v;
    notifyListeners();
    await _prefs?.setBool(_kPreviewForceMax, v);
  }

  Future<void> setPreviewTimeoutSeconds(int sec) async {
    var v = sec;
    if (v < 3) v = 3;
    if (v > 60) v = 60;
    _previewTimeoutSeconds = v;
    notifyListeners();
    await _prefs?.setInt(_kPreviewTimeoutSec, v);
  }

  Future<void> setOcrMatchMode(String mode) async {
    final v = {'exact', 'contains', 'fuzzy'}.contains(mode) ? mode : 'fuzzy';
    _ocrMatchMode = v;
    notifyListeners();
    await _prefs?.setString(_kOcrMatchMode, v);
  }

  Future<void> setOcrSimilarityThreshold(double t) async {
    var v = t;
    if (v < 0.60) v = 0.60;
    if (v > 0.98) v = 0.98;
    _ocrSimilarityThreshold = v;
    notifyListeners();
    await _prefs?.setDouble(_kOcrThreshold, v);
  }

  Future<void> setEmergencyPin({
    required String salt,
    required String hash,
  }) async {
    _emergencyPinSalt = salt;
    _emergencyPinHash = hash;
    notifyListeners();
    await _prefs?.setString(_kEmergencyPinSalt, salt);
    await _prefs?.setString(_kEmergencyPinHash, hash);
  }

  Future<void> clearEmergencyPin() async {
    _emergencyPinSalt = null;
    _emergencyPinHash = null;
    notifyListeners();
    await _prefs?.remove(_kEmergencyPinSalt);
    await _prefs?.remove(_kEmergencyPinHash);
  }

  String? get emergencyPinSalt => _emergencyPinSalt;
  String? get emergencyPinHash => _emergencyPinHash;

  Future<void> setLockAlarmVolumeWhileRinging(bool v) async {
    _lockAlarmVolumeWhileRinging = v;
    notifyListeners();
    await _prefs?.setBool(_kLockAlarmVolume, v);
  }
}


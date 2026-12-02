import 'package:shared_preferences/shared_preferences.dart';

/// App ki local settings ko shared_preferences par save karne wala store.
///
/// Yeh store PIN, auto-lock samay, shake threshold aur alag-alag toggles ko
/// ek hi jagah rakhta hai, taaki baaki screens bina dikkat unhe padh lein.
class PortalPrefs {
  PortalPrefs(this._prefs);

  final SharedPreferences _prefs;

  // --- Keys ---
  static const String _kAccessPin = 'portal_access_pin';
  static const String _kAutoLockSeconds = 'portal_auto_lock_seconds';
  static const String _kShakeThreshold = 'portal_shake_threshold';
  static const String _kDotOpacity = 'portal_dot_opacity';
  static const String _kDotTopOffset = 'portal_dot_top_offset';
  static const String _kFlipLockEnabled = 'portal_flip_lock_enabled';
  static const String _kVolumeDoubleEnabled = 'portal_volume_double_enabled';
  static const String _kTwoFingerEnabled = 'portal_two_finger_enabled';
  static const String _kThreeFingerEnabled = 'portal_three_finger_enabled';
  static const String _kFocusLossEnabled = 'portal_focus_loss_enabled';
  static const String _kBackButtonLockEnabled = 'portal_back_lock_enabled';
  static const String _kClearCacheOnSwitch = 'portal_clear_cache_on_switch';

  // --- Defaults & ranges ---
  static const String defaultAccessPin = '71117';
  static const int defaultAutoLockSeconds = 60;
  static const int minAutoLockSeconds = 15;
  static const int maxAutoLockSeconds = 600;

  static const double defaultShakeThreshold = 6.0;
  static const double minShakeThreshold = 2.5;
  static const double maxShakeThreshold = 20.0;

  static const double defaultDotOpacity = 0.7;
  static const double minDotOpacity = 0.2;
  static const double maxDotOpacity = 1.0;

  static const double defaultDotTopOffset = 64.0;
  static const double minDotTopOffset = 0.0;
  static const double maxDotTopOffset = 160.0;

  // ---------------------------------------------------------------------------
  // PIN
  // ---------------------------------------------------------------------------

  /// App kholne ka PIN. Default '71117'.
  String get accessPin => _prefs.getString(_kAccessPin) ?? defaultAccessPin;

  Future<void> setAccessPin(String value) async {
    final String pin = value.trim();
    await _prefs.setString(_kAccessPin, pin.isEmpty ? defaultAccessPin : pin);
  }

  // ---------------------------------------------------------------------------
  // Auto lock
  // ---------------------------------------------------------------------------

  /// Kitne second baad apne aap lock ho (15..600).
  int get autoLockSeconds {
    final int raw = _prefs.getInt(_kAutoLockSeconds) ?? defaultAutoLockSeconds;
    return raw.clamp(minAutoLockSeconds, maxAutoLockSeconds).toInt();
  }

  Future<void> setAutoLockSeconds(int value) async {
    final int clamped = value.clamp(minAutoLockSeconds, maxAutoLockSeconds).toInt();
    await _prefs.setInt(_kAutoLockSeconds, clamped);
  }

  // ---------------------------------------------------------------------------
  // Shake threshold
  // ---------------------------------------------------------------------------

  /// Halke jhatke ka threshold (2.5..20.0).
  double get shakeThreshold {
    final double raw = _prefs.getDouble(_kShakeThreshold) ?? defaultShakeThreshold;
    return raw.clamp(minShakeThreshold, maxShakeThreshold).toDouble();
  }

  Future<void> setShakeThreshold(double value) async {
    final double clamped =
        value.clamp(minShakeThreshold, maxShakeThreshold).toDouble();
    await _prefs.setDouble(_kShakeThreshold, clamped);
  }

  // ---------------------------------------------------------------------------
  // Dot opacity & position
  // ---------------------------------------------------------------------------

  /// Chhote nishaan (dot) ki opacity (0.2..1.0).
  double get dotOpacity {
    final double raw = _prefs.getDouble(_kDotOpacity) ?? defaultDotOpacity;
    return raw.clamp(minDotOpacity, maxDotOpacity).toDouble();
  }

  Future<void> setDotOpacity(double value) async {
    final double clamped = value.clamp(minDotOpacity, maxDotOpacity).toDouble();
    await _prefs.setDouble(_kDotOpacity, clamped);
  }

  /// Chhote nishaan (dot) ka upar se offset (0.0..160.0).
  double get dotTopOffset {
    final double raw = _prefs.getDouble(_kDotTopOffset) ?? defaultDotTopOffset;
    return raw.clamp(minDotTopOffset, maxDotTopOffset).toDouble();
  }

  Future<void> setDotTopOffset(double value) async {
    final double clamped =
        value.clamp(minDotTopOffset, maxDotTopOffset).toDouble();
    await _prefs.setDouble(_kDotTopOffset, clamped);
  }

  // ---------------------------------------------------------------------------
  // Toggles
  // ---------------------------------------------------------------------------

  bool get flipLockEnabled => _prefs.getBool(_kFlipLockEnabled) ?? true;

  Future<void> setFlipLockEnabled(bool value) async {
    await _prefs.setBool(_kFlipLockEnabled, value);
  }

  bool get volumeDoubleEnabled => _prefs.getBool(_kVolumeDoubleEnabled) ?? true;

  Future<void> setVolumeDoubleEnabled(bool value) async {
    await _prefs.setBool(_kVolumeDoubleEnabled, value);
  }

  bool get twoFingerEnabled => _prefs.getBool(_kTwoFingerEnabled) ?? true;

  Future<void> setTwoFingerEnabled(bool value) async {
    await _prefs.setBool(_kTwoFingerEnabled, value);
  }

  bool get threeFingerEnabled => _prefs.getBool(_kThreeFingerEnabled) ?? true;

  Future<void> setThreeFingerEnabled(bool value) async {
    await _prefs.setBool(_kThreeFingerEnabled, value);
  }

  bool get focusLossEnabled => _prefs.getBool(_kFocusLossEnabled) ?? true;

  Future<void> setFocusLossEnabled(bool value) async {
    await _prefs.setBool(_kFocusLossEnabled, value);
  }

  bool get backButtonLockEnabled =>
      _prefs.getBool(_kBackButtonLockEnabled) ?? false;

  Future<void> setBackButtonLockEnabled(bool value) async {
    await _prefs.setBool(_kBackButtonLockEnabled, value);
  }

  bool get clearCacheOnSwitch =>
      _prefs.getBool(_kClearCacheOnSwitch) ?? false;

  Future<void> setClearCacheOnSwitch(bool value) async {
    await _prefs.setBool(_kClearCacheOnSwitch, value);
  }
}

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StorageService {
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();
  static const String _keyParentPinSecure = 'parent_pin_secure';
  static const String _keyParentPinShared = 'parent_pin';
  static const String _keyDailyLimitMinutes = 'daily_limit_minutes';
  static const String _keyAllowedStartHour = 'allowed_start_hour';
  static const String _keyAllowedEndHour = 'allowed_end_hour';
  static const String _keyBedtimeStartHour = 'bedtime_start_hour';
  static const String _keyBedtimeEndHour = 'bedtime_end_hour';
  static const String _keyWarningDelaySecs = 'warning_delay_secs';
  static const String _keyWarningDurationSecs = 'warning_duration_secs';
  static const String _keySoundAlerts = 'sound_alerts_enabled';
  static const String _keyVibrationAlerts = 'vibration_alerts_enabled';
  static const String _keyBlackScreenLockEnabled = 'black_screen_lock_enabled';
  static const String _keyBreakRemindersEnabled = 'break_reminders_enabled';
  static const String _keyMonitoringEnabled = 'monitoring_service_enabled';
  static const String _keyKidsModeActive = 'is_kids_mode_active';

  static Future<bool> isMonitoringEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyMonitoringEnabled) ?? true;
  }

  static Future<void> setMonitoringEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyMonitoringEnabled, enabled);
  }

  static Future<bool> isKidsModeActive() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyKidsModeActive) ?? false;
  }

  static Future<void> setKidsModeActive(bool active) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyKidsModeActive, active);
  }

  // Secure & Shared PIN Management
  static Future<String> getParentPin() async {
    try {
      final pin = await _secureStorage.read(key: _keyParentPinSecure);
      if (pin != null && pin.isNotEmpty) {
        return pin;
      }
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    final sharedPin = prefs.getString(_keyParentPinShared);
    if (sharedPin != null && sharedPin.isNotEmpty) {
      return sharedPin;
    }

    await setParentPin('1234');
    return '1234';
  }

  static Future<void> setParentPin(String newPin) async {
    final cleanPin = newPin.trim();
    try {
      await _secureStorage.write(key: _keyParentPinSecure, value: cleanPin);
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyParentPinShared, cleanPin);
  }

  static Future<bool> verifyPin(String inputPin) async {
    final storedPin = await getParentPin();
    return storedPin == inputPin.trim();
  }

  // Daily Time Limits (Default: 120 minutes / 2 hours)
  static Future<int> getDailyLimitMinutes() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyDailyLimitMinutes) ?? 120;
  }

  static Future<void> setDailyLimitMinutes(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyDailyLimitMinutes, minutes);
  }

  // Allowed Hours Window (Default: 8 AM - 8 PM)
  static Future<int> getAllowedStartHour() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyAllowedStartHour) ?? 8;
  }

  static Future<int> getAllowedEndHour() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyAllowedEndHour) ?? 20;
  }

  static Future<void> setAllowedTimeWindow(int startHour, int endHour) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyAllowedStartHour, startHour);
    await prefs.setInt(_keyAllowedEndHour, endHour);
  }

  // Bedtime Lock Schedule (Default: 9 PM - 7 AM)
  static Future<int> getBedtimeStartHour() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyBedtimeStartHour) ?? 21;
  }

  static Future<int> getBedtimeEndHour() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyBedtimeEndHour) ?? 7;
  }

  static Future<void> setBedtimeSchedule(int startHour, int endHour) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyBedtimeStartHour, startHour);
    await prefs.setInt(_keyBedtimeEndHour, endHour);
  }

  // General Alert & Warning Settings
  static Future<int> getWarningDelay() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyWarningDelaySecs) ?? 3;
  }

  static Future<void> setWarningDelay(int seconds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyWarningDelaySecs, seconds);
  }

  static Future<int> getWarningDuration() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyWarningDurationSecs) ?? 10;
  }

  static Future<void> setWarningDuration(int seconds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyWarningDurationSecs, seconds);
  }

  static Future<bool> getSoundAlertsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keySoundAlerts) ?? true;
  }

  static Future<void> setSoundAlertsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keySoundAlerts, enabled);
  }

  static Future<bool> getVibrationAlertsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyVibrationAlerts) ?? true;
  }

  static Future<void> setVibrationAlertsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyVibrationAlerts, enabled);
  }

  static Future<bool> getBlackScreenLockEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyBlackScreenLockEnabled) ?? true;
  }

  static Future<void> setBlackScreenLockEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBlackScreenLockEnabled, enabled);
  }

  static Future<bool> getBreakRemindersEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyBreakRemindersEnabled) ?? true;
  }

  static Future<void> setBreakRemindersEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBreakRemindersEnabled, enabled);
  }
}

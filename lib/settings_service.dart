import 'storage_service.dart';

class SettingsService {
  static Future<int> getWarningDuration() => StorageService.getWarningDuration();
  static Future<void> setWarningDuration(int seconds) => StorageService.setWarningDuration(seconds);

  static Future<bool> getBlackScreenLockEnabled() => StorageService.getBlackScreenLockEnabled();
  static Future<void> setBlackScreenLockEnabled(bool enabled) => StorageService.setBlackScreenLockEnabled(enabled);

  static Future<bool> getVibrationEnabled() => StorageService.getVibrationAlertsEnabled();
  static Future<void> setVibrationEnabled(bool enabled) => StorageService.setVibrationAlertsEnabled(enabled);

  static Future<bool> getSoundAlertsEnabled() => StorageService.getSoundAlertsEnabled();
  static Future<void> setSoundAlertsEnabled(bool enabled) => StorageService.setSoundAlertsEnabled(enabled);

  static Future<bool> getBreakRemindersEnabled() => StorageService.getBreakRemindersEnabled();
  static Future<void> setBreakRemindersEnabled(bool enabled) => StorageService.setBreakRemindersEnabled(enabled);

  static Future<int> getDailyLimitMinutes() => StorageService.getDailyLimitMinutes();
  static Future<void> setDailyLimitMinutes(int minutes) => StorageService.setDailyLimitMinutes(minutes);

  static Future<int> getAllowedStartHour() => StorageService.getAllowedStartHour();
  static Future<int> getAllowedEndHour() => StorageService.getAllowedEndHour();
  static Future<void> setAllowedTimeWindow(int startHour, int endHour) => StorageService.setAllowedTimeWindow(startHour, endHour);

  static Future<int> getBedtimeStartHour() => StorageService.getBedtimeStartHour();
  static Future<int> getBedtimeEndHour() => StorageService.getBedtimeEndHour();
  static Future<void> setBedtimeSchedule(int startHour, int endHour) => StorageService.setBedtimeSchedule(startHour, endHour);

  static Future<String> getParentPin() => StorageService.getParentPin();
  static Future<void> setParentPin(String pin) => StorageService.setParentPin(pin);

  static Future<bool> isMonitoringEnabled() => StorageService.isMonitoringEnabled();
  static Future<void> setMonitoringEnabled(bool enabled) => StorageService.setMonitoringEnabled(enabled);
}

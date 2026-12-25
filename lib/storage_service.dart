import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StorageService {
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();
  static const String _keyParentPinHashSecure = 'parent_pin_hash_secure';
  static const String _keyParentPinSaltSecure = 'parent_pin_salt_secure';
  static const String _keyParentPinHashSync = 'parent_pin_hash_sync';
  static const String _keyParentPinSaltSync = 'parent_pin_salt_sync';
  static const String _keyLegacyParentPinSecure = 'parent_pin_secure';
  static const String _keyLegacyParentPinShared = 'parent_pin';
  static const String _keyPinConfigured = 'parent_pin_configured';
  static const String _keyPinFailedAttempts = 'pin_failed_attempts';
  static const String _keyPinLockoutUntilMs = 'pin_lockout_until_ms';
  static const int maxPinAttempts = 5;
  static const int pinLockoutCooldownSeconds = 30;

  // Test environment fallback for salted hash only (never plaintext) when platform channel is absent
  static String? _memoryTestHash;
  static String? _memoryTestSalt;

  static const String _keyDailyLimitMinutes = 'daily_limit_minutes';
  static const String _keyChildUsedSecondsPrefix = 'child_used_seconds_';
  static const String _keyChildSessionEndEpochMs = 'child_session_end_epoch_ms';
  static const String _keyAllowedWindowEnabled = 'allowed_window_enabled';
  static const String _keyAllowedStartHour = 'allowed_start_hour';
  static const String _keyAllowedEndHour = 'allowed_end_hour';
  static const String _keyAllowedStartTotalMins = 'allowed_start_total_mins';
  static const String _keyAllowedEndTotalMins = 'allowed_end_total_mins';
  static const String _keyBedtimeEnabled = 'bedtime_enabled';
  static const String _keyBedtimeStartHour = 'bedtime_start_hour';
  static const String _keyBedtimeEndHour = 'bedtime_end_hour';
  static const String _keyBedtimeStartTotalMins = 'bedtime_start_total_mins';
  static const String _keyBedtimeEndTotalMins = 'bedtime_end_total_mins';
  static const String _keyScheduleOverrideUntilMs = 'schedule_override_until_epoch_ms';
  static const String _keyParentAuthenticatedSession = 'parent_authenticated_session';
  static const String _keyWarningDelayMs = 'warning_delay_ms';
  static const String _keyWarningDelaySecs = 'warning_delay_secs';
  static const String _keyWarningDurationSecs = 'warning_duration_secs';
  static const int defaultWarningDelayMs = 2500;
  static const String _keySoundAlerts = 'sound_alerts_enabled';
  static const String _keyVibrationAlerts = 'vibration_alerts_enabled';
  static const String _keyBlackScreenLockEnabled = 'black_screen_lock_enabled';
  static const String _keyBreakRemindersEnabled = 'break_reminders_enabled';
  static const String _keyPostureSensitivity = 'posture_sensitivity';
  static const String _keyThemeMode = 'app_theme_mode';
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

  // Salted SHA-256 Encrypted PIN Storage, Migration & Brute-Force Protection
  static String _generateSalt() {
    final rand = Random.secure();
    final bytes = List<int>.generate(16, (_) => rand.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static String _computeSaltedSha256(String pin, String salt) {
    final inputBytes = utf8.encode('$salt:$pin:PostureShield_v2');
    return _sha256Hex(inputBytes);
  }

  static Future<void> _ensurePinInitializedAndMigrated() async {
    final prefs = await SharedPreferences.getInstance();

    // 1. One-time migration from legacy plaintext SharedPreferences / legacy secure key
    final legacySharedPin = prefs.getString(_keyLegacyParentPinShared);
    String? legacySecurePin;
    try {
      legacySecurePin = await _secureStorage.read(key: _keyLegacyParentPinSecure);
    } catch (_) {}

    final migrationPin = (legacySecurePin != null && legacySecurePin.isNotEmpty)
        ? legacySecurePin
        : ((legacySharedPin != null && legacySharedPin.isNotEmpty) ? legacySharedPin : null);

    if (migrationPin != null) {
      await setParentPin(migrationPin);
      await prefs.remove(_keyLegacyParentPinShared);
      try {
        await _secureStorage.delete(key: _keyLegacyParentPinSecure);
      } catch (_) {}
      return;
    }

    // 2. Check if a hashed PIN already exists
    String? existingHash;
    String? existingSalt;
    try {
      existingHash = await _secureStorage.read(key: _keyParentPinHashSecure);
      existingSalt = await _secureStorage.read(key: _keyParentPinSaltSecure);
    } catch (_) {
      existingHash = _memoryTestHash;
      existingSalt = _memoryTestSalt;
    }

    if (existingHash != null && existingHash.isNotEmpty) {
      if (!(prefs.getBool(_keyPinConfigured) ?? false)) {
        await prefs.setBool(_keyPinConfigured, true);
      }
      // Keep salted SHA-256 hash & salt synced for offline native overlay verification (never plaintext)
      if (existingSalt != null && existingSalt.isNotEmpty) {
        if (prefs.getString(_keyParentPinHashSync) != existingHash ||
            prefs.getString(_keyParentPinSaltSync) != existingSalt) {
          await prefs.setString(_keyParentPinHashSync, existingHash);
          await prefs.setString(_keyParentPinSaltSync, existingSalt);
        }
      }
      return;
    }

    // 3. Only set initial default '1234' once if no PIN was ever configured
    final isConfigured = prefs.getBool(_keyPinConfigured) ?? false;
    if (!isConfigured) {
      await setParentPin('1234');
    }
  }

  static Future<String> getParentPin() async {
    await _ensurePinInitializedAndMigrated();
    try {
      final hash = await _secureStorage.read(key: _keyParentPinHashSecure);
      if (hash != null && hash.isNotEmpty) {
        return hash;
      }
    } catch (_) {
      if (_memoryTestHash != null) return _memoryTestHash!;
    }
    return '';
  }

  static Future<void> setParentPin(String newPin) async {
    final cleanPin = newPin.trim();
    final salt = _generateSalt();
    final hash = _computeSaltedSha256(cleanPin, salt);

    _memoryTestSalt = salt;
    _memoryTestHash = hash;

    try {
      await _secureStorage.write(key: _keyParentPinSaltSecure, value: salt);
      await _secureStorage.write(key: _keyParentPinHashSecure, value: hash);
      await _secureStorage.delete(key: _keyLegacyParentPinSecure);
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyLegacyParentPinShared);
    // Sync salted SHA-256 hash and salt (NEVER plaintext) so native Kotlin overlay can verify PIN offline
    await prefs.setString(_keyParentPinHashSync, hash);
    await prefs.setString(_keyParentPinSaltSync, salt);
    await prefs.setBool(_keyPinConfigured, true);
    await prefs.setInt(_keyPinFailedAttempts, 0);
    await prefs.remove(_keyPinLockoutUntilMs);
  }

  static Future<int> getLockoutRemainingSeconds() async {
    final prefs = await SharedPreferences.getInstance();
    final lockoutUntilMs = prefs.getInt(_keyPinLockoutUntilMs) ?? 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (lockoutUntilMs > nowMs) {
      return ((lockoutUntilMs - nowMs) / 1000).ceil();
    }
    return 0;
  }

  static Future<bool> isPinLockedOut() async {
    return (await getLockoutRemainingSeconds()) > 0;
  }

  static Future<bool> verifyPin(String inputPin) async {
    if (await isPinLockedOut()) {
      return false;
    }

    await _ensurePinInitializedAndMigrated();

    String? storedHash;
    String? storedSalt;
    try {
      storedHash = await _secureStorage.read(key: _keyParentPinHashSecure);
      storedSalt = await _secureStorage.read(key: _keyParentPinSaltSecure);
    } catch (_) {}

    storedHash ??= _memoryTestHash;
    storedSalt ??= _memoryTestSalt;

    if (storedHash == null || storedSalt == null || storedHash.isEmpty || storedSalt.isEmpty) {
      return false;
    }

    final candidateHash = _computeSaltedSha256(inputPin.trim(), storedSalt);
    final prefs = await SharedPreferences.getInstance();

    if (candidateHash == storedHash) {
      await prefs.setInt(_keyPinFailedAttempts, 0);
      await prefs.remove(_keyPinLockoutUntilMs);
      return true;
    } else {
      final attempts = (prefs.getInt(_keyPinFailedAttempts) ?? 0) + 1;
      if (attempts >= maxPinAttempts) {
        final lockoutUntil = DateTime.now()
            .add(const Duration(seconds: pinLockoutCooldownSeconds))
            .millisecondsSinceEpoch;
        await prefs.setInt(_keyPinLockoutUntilMs, lockoutUntil);
        await prefs.setInt(_keyPinFailedAttempts, 0);
      } else {
        await prefs.setInt(_keyPinFailedAttempts, attempts);
      }
      return false;
    }
  }

  // Standard FIPS 180-4 SHA-256 implementation (zero external package dependency)
  static String _sha256Hex(List<int> data) {
    const List<int> k = [
      0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
      0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
      0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
      0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
      0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
      0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
      0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
      0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
    ];
    int h0 = 0x6a09e667, h1 = 0xbb67ae85, h2 = 0x3c6ef372, h3 = 0xa54ff53a;
    int h4 = 0x510e527f, h5 = 0x9b05688c, h6 = 0x1f83d9ab, h7 = 0x5be0cd19;

    final int bitLen = data.length * 8;
    final List<int> padded = List<int>.from(data)..add(0x80);
    while ((padded.length % 64) != 56) {
      padded.add(0);
    }
    final bd = ByteData(8)..setUint64(0, bitLen, Endian.big);
    for (int i = 0; i < 8; i++) {
      padded.add(bd.getUint8(i));
    }

    int rotr(int x, int n) => ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);
    final List<int> w = List<int>.filled(64, 0);

    for (int chunk = 0; chunk < padded.length; chunk += 64) {
      for (int i = 0; i < 16; i++) {
        final int j = chunk + i * 4;
        w[i] = ((padded[j] << 24) | (padded[j + 1] << 16) | (padded[j + 2] << 8) | padded[j + 3]) & 0xffffffff;
      }
      for (int i = 16; i < 64; i++) {
        final int s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ ((w[i - 15] & 0xffffffff) >>> 3);
        final int s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ ((w[i - 2] & 0xffffffff) >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      int a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
      for (int i = 0; i < 64; i++) {
        final int s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final int ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final int temp1 = (h + s1 + ch + k[i] + w[i]) & 0xffffffff;
        final int s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final int maj = (a & b) ^ (a & c) ^ (b & c);
        final int temp2 = (s0 + maj) & 0xffffffff;

        h = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + h) & 0xffffffff;
    }

    return [h0, h1, h2, h3, h4, h5, h6, h7]
        .map((v) => v.toRadixString(16).padLeft(8, '0'))
        .join();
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

  // Allowed Hours Window (Minute-accurate: default 8:00 AM - 8:00 PM)
  static Future<bool> getAllowedWindowEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyAllowedWindowEnabled) ?? false;
  }

  static Future<void> setAllowedWindowEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAllowedWindowEnabled, enabled);
  }

  static Future<int> getAllowedStartTotalMins() async {
    final prefs = await SharedPreferences.getInstance();
    final int? total = prefs.getInt(_keyAllowedStartTotalMins);
    if (total != null && total >= 0 && total < 1440) return total;
    final int legacyHour = (prefs.getInt(_keyAllowedStartHour) ?? 8).clamp(0, 23);
    return legacyHour * 60;
  }

  static Future<int> getAllowedEndTotalMins() async {
    final prefs = await SharedPreferences.getInstance();
    final int? total = prefs.getInt(_keyAllowedEndTotalMins);
    if (total != null && total >= 0 && total < 1440) return total;
    final int legacyHour = (prefs.getInt(_keyAllowedEndHour) ?? 20).clamp(0, 23);
    return legacyHour * 60;
  }

  static Future<void> setAllowedTimeWindowMins(
    int startTotalMins,
    int endTotalMins, {
    bool enabled = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int cleanStart = startTotalMins.clamp(0, 1439);
    final int cleanEnd = endTotalMins.clamp(0, 1439);
    await prefs.setInt(_keyAllowedStartTotalMins, cleanStart);
    await prefs.setInt(_keyAllowedEndTotalMins, cleanEnd);
    await prefs.setInt(_keyAllowedStartHour, cleanStart ~/ 60);
    await prefs.setInt(_keyAllowedEndHour, cleanEnd ~/ 60);
    await prefs.setBool(_keyAllowedWindowEnabled, enabled);
  }

  static Future<int> getAllowedStartHour() async {
    return (await getAllowedStartTotalMins()) ~/ 60;
  }

  static Future<int> getAllowedEndHour() async {
    return (await getAllowedEndTotalMins()) ~/ 60;
  }

  static Future<void> setAllowedTimeWindow(int startHour, int endHour, {bool enabled = true}) async {
    await setAllowedTimeWindowMins(
      startHour.clamp(0, 23) * 60,
      endHour.clamp(0, 23) * 60,
      enabled: enabled,
    );
  }

  // Bedtime Lock Schedule (Minute-accurate: default 9:00 PM - 7:00 AM)
  static Future<bool> getBedtimeEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyBedtimeEnabled) ?? false;
  }

  static Future<void> setBedtimeEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBedtimeEnabled, enabled);
  }

  static Future<int> getBedtimeStartTotalMins() async {
    final prefs = await SharedPreferences.getInstance();
    final int? total = prefs.getInt(_keyBedtimeStartTotalMins);
    if (total != null && total >= 0 && total < 1440) return total;
    final int legacyHour = (prefs.getInt(_keyBedtimeStartHour) ?? 21).clamp(0, 23);
    return legacyHour * 60;
  }

  static Future<int> getBedtimeEndTotalMins() async {
    final prefs = await SharedPreferences.getInstance();
    final int? total = prefs.getInt(_keyBedtimeEndTotalMins);
    if (total != null && total >= 0 && total < 1440) return total;
    final int legacyHour = (prefs.getInt(_keyBedtimeEndHour) ?? 7).clamp(0, 23);
    return legacyHour * 60;
  }

  static Future<void> setBedtimeScheduleMins(
    int startTotalMins,
    int endTotalMins, {
    bool enabled = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int cleanStart = startTotalMins.clamp(0, 1439);
    final int cleanEnd = endTotalMins.clamp(0, 1439);
    await prefs.setInt(_keyBedtimeStartTotalMins, cleanStart);
    await prefs.setInt(_keyBedtimeEndTotalMins, cleanEnd);
    await prefs.setInt(_keyBedtimeStartHour, cleanStart ~/ 60);
    await prefs.setInt(_keyBedtimeEndHour, cleanEnd ~/ 60);
    await prefs.setBool(_keyBedtimeEnabled, enabled);
  }

  static Future<int> getBedtimeStartHour() async {
    return (await getBedtimeStartTotalMins()) ~/ 60;
  }

  static Future<int> getBedtimeEndHour() async {
    return (await getBedtimeEndTotalMins()) ~/ 60;
  }

  static Future<void> setBedtimeSchedule(int startHour, int endHour, {bool enabled = true}) async {
    await setBedtimeScheduleMins(
      startHour.clamp(0, 23) * 60,
      endHour.clamp(0, 23) * 60,
      enabled: enabled,
    );
  }

  // Exact Schedule Evaluation Helpers (Shared Logic with Kotlin ScheduleEvaluator.kt)
  static bool isTimeInRange(int currentTotalMins, int startTotalMins, int endTotalMins) {
    if (startTotalMins == endTotalMins) return false;
    if (startTotalMins < endTotalMins) {
      return currentTotalMins >= startTotalMins && currentTotalMins < endTotalMins;
    } else {
      return currentTotalMins >= startTotalMins || currentTotalMins < endTotalMins;
    }
  }

  static bool isOutsideAllowedWindow(int currentTotalMins, int startTotalMins, int endTotalMins) {
    if (startTotalMins == endTotalMins) return false;
    return !isTimeInRange(currentTotalMins, startTotalMins, endTotalMins);
  }

  static String formatTotalMinutes(int totalMins) {
    final int normalized = ((totalMins % 1440) + 1440) % 1440;
    final int hour24 = normalized ~/ 60;
    final int minute = normalized % 60;
    final String period = hour24 >= 12 ? 'PM' : 'AM';
    final int hour12 = hour24 == 0 ? 12 : (hour24 > 12 ? hour24 - 12 : hour24);
    final String minStr = minute.toString().padLeft(2, '0');
    return '$hour12:$minStr $period';
  }

  static Future<bool> hasActiveScheduleOverride({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final int untilMs = prefs.getInt(_keyScheduleOverrideUntilMs) ?? 0;
    final int nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    return untilMs > nowMs;
  }

  static Future<void> grantScheduleOverride(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    final int untilMs = DateTime.now().add(Duration(minutes: minutes)).millisecondsSinceEpoch;
    await prefs.setInt(_keyScheduleOverrideUntilMs, untilMs);
  }

  static Future<void> setParentAuthenticatedSession(bool active) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyParentAuthenticatedSession, active);
  }

  // Wall-Clock Daily Child Screen-Time & Dedicated Session Countdown Helpers
  static String todayDateKey([DateTime? now]) {
    final DateTime dt = now ?? DateTime.now();
    return dt.toIso8601String().split('T')[0];
  }

  static Future<int> getTodayChildUsedSeconds({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs.getInt('$_keyChildUsedSecondsPrefix${todayDateKey(now)}') ?? 0;
  }

  static Future<void> setTodayChildUsedSeconds(int seconds, {DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      '$_keyChildUsedSecondsPrefix${todayDateKey(now)}',
      seconds < 0 ? 0 : seconds,
    );
  }

  static Future<void> resetTodayChildUsage({DateTime? now}) async {
    await setTodayChildUsedSeconds(0, now: now);
  }

  static Future<int> getChildSessionEndEpochMs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs.getInt(_keyChildSessionEndEpochMs) ?? 0;
  }

  static Future<int> setChildSessionTimerMinutes(int durationMinutes, {DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    if (durationMinutes <= 0) {
      await prefs.setInt(_keyChildSessionEndEpochMs, 0);
      return 0;
    }
    final int endEpochMs = (now ?? DateTime.now())
        .add(Duration(minutes: durationMinutes))
        .millisecondsSinceEpoch;
    await prefs.setInt(_keyChildSessionEndEpochMs, endEpochMs);
    return endEpochMs;
  }

  static Future<void> clearChildSessionTimer() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyChildSessionEndEpochMs, 0);
  }

  /// Returns `-1` when no session timer is active, `0` when expired, or remaining seconds > 0.
  static int getRemainingSessionSeconds(int endEpochMs, {DateTime? now}) {
    if (endEpochMs <= 0) return -1;
    final int nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final int diffMs = endEpochMs - nowMs;
    if (diffMs <= 0) return 0;
    return (diffMs + 999) ~/ 1000;
  }

  static String formatCountdownMmSs(int totalSeconds) {
    final int safe = totalSeconds < 0 ? 0 : totalSeconds;
    final int mins = safe ~/ 60;
    final int secs = safe % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  static Future<Map<String, String>?> getActiveScheduleBlock({
    DateTime? now,
    int? overrideUsedSeconds,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    final DateTime current = now ?? DateTime.now();
    final int nowMs = current.millisecondsSinceEpoch;

    // 1. Dedicated Child Session Countdown Timer Check (wall-clock epoch)
    final int sessionEndMs = prefs.getInt(_keyChildSessionEndEpochMs) ?? 0;
    if (sessionEndMs > 0 && nowMs >= sessionEndMs) {
      return {
        'reason': 'SESSION_TIME_UP',
        'windowLabel': 'Child Session Timer Finished',
      };
    }

    // Respect temporary parent override (+15 / +30 min) for daily limit & schedules
    final int overrideUntilMs = prefs.getInt(_keyScheduleOverrideUntilMs) ?? 0;
    if (overrideUntilMs > nowMs) {
      return null;
    }

    // 2. Wall-Clock Daily Screen-Time Limit Check (decoupled from ML Kit sitting_minutes)
    final int dailyLimitMins = prefs.getInt(_keyDailyLimitMinutes) ?? 120;
    if (dailyLimitMins > 0) {
      final String today = todayDateKey(current);
      final int usedSeconds =
          overrideUsedSeconds ?? (prefs.getInt('$_keyChildUsedSecondsPrefix$today') ?? 0);
      if (usedSeconds >= dailyLimitMins * 60) {
        final int usedMins = usedSeconds ~/ 60;
        return {
          'reason': 'DAILY_TIME_LIMIT',
          'windowLabel': 'Daily Limit: $usedMins / $dailyLimitMins mins used today',
        };
      }
    }

    final int currentTotalMins = current.hour * 60 + current.minute;

    // 2. Bedtime Check
    final bool bedtimeEnabled = prefs.getBool(_keyBedtimeEnabled) ?? false;
    if (bedtimeEnabled) {
      final int bStart = await getBedtimeStartTotalMins();
      final int bEnd = await getBedtimeEndTotalMins();
      if (isTimeInRange(currentTotalMins, bStart, bEnd)) {
        return {
          'reason': 'BEDTIME',
          'windowLabel': 'Bedtime Window: ${formatTotalMinutes(bStart)} – ${formatTotalMinutes(bEnd)}',
        };
      }
    }

    // 3. Allowed Screen Window Check
    final bool allowedEnabled = prefs.getBool(_keyAllowedWindowEnabled) ?? false;
    if (allowedEnabled) {
      final int aStart = await getAllowedStartTotalMins();
      final int aEnd = await getAllowedEndTotalMins();
      if (isOutsideAllowedWindow(currentTotalMins, aStart, aEnd)) {
        return {
          'reason': 'OUTSIDE_ALLOWED_HOURS',
          'windowLabel': 'Allowed Hours: ${formatTotalMinutes(aStart)} – ${formatTotalMinutes(aEnd)}',
        };
      }
    }

    return null;
  }

  // General Alert & Warning Settings (Default: 2.5 seconds / 2500ms grace period)
  static Future<int> getWarningDelayMs() async {
    final prefs = await SharedPreferences.getInstance();
    final int? ms = prefs.getInt(_keyWarningDelayMs);
    if (ms != null && ms > 0) {
      return ms;
    }
    // Backward compatibility: migrate legacy integer seconds key if present
    final int? legacySecs = prefs.getInt(_keyWarningDurationSecs) ?? prefs.getInt(_keyWarningDelaySecs);
    if (legacySecs != null && legacySecs > 0) {
      return legacySecs * 1000;
    }
    return defaultWarningDelayMs;
  }

  static Future<void> setWarningDelayMs(int milliseconds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyWarningDelayMs, milliseconds);
  }

  static Future<int> getWarningDelay() async {
    final int ms = await getWarningDelayMs();
    return (ms / 1000).round();
  }

  static Future<void> setWarningDelay(int seconds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyWarningDelayMs, seconds * 1000);
    await prefs.setInt(_keyWarningDelaySecs, seconds);
    await prefs.setInt(_keyWarningDurationSecs, seconds);
  }

  static Future<int> getWarningDuration() async {
    final int ms = await getWarningDelayMs();
    return (ms / 1000).round();
  }

  static Future<void> setWarningDuration(int seconds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyWarningDelayMs, seconds * 1000);
    await prefs.setInt(_keyWarningDurationSecs, seconds);
    await prefs.setInt(_keyWarningDelaySecs, seconds);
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

  // Posture Sensitivity Presets: 'relaxed' | 'balanced' | 'strict'
  static Future<String> getPostureSensitivity() async {
    final prefs = await SharedPreferences.getInstance();
    final val = prefs.getString(_keyPostureSensitivity) ?? 'balanced';
    return (val == 'relaxed' || val == 'strict' || val == 'balanced') ? val : 'balanced';
  }

  static Future<void> setPostureSensitivity(String sensitivity) async {
    final prefs = await SharedPreferences.getInstance();
    final clean = (sensitivity == 'relaxed' || sensitivity == 'strict') ? sensitivity : 'balanced';
    await prefs.setString(_keyPostureSensitivity, clean);
  }

  // Dual-Theme Mode Persistence: 'dark' (default) | 'light'
  static Future<bool> isLightThemeEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getString(_keyThemeMode) ?? 'dark') == 'light';
  }

  static Future<void> setLightThemeEnabled(bool isLight) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyThemeMode, isLight ? 'light' : 'dark');
  }
}

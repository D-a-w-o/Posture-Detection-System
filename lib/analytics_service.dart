import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class AnalyticsService {
  static const String _keyDailyScores = 'daily_scores';
  static const String _keySittingMinutes = 'sitting_minutes';

  static const String _keyViolationTooClose = 'violation_too_close';
  static const String _keyViolationTooFar = 'violation_too_far';
  static const String _keyViolationSlouch = 'violation_slouch';
  static const String _keyViolationNeckTilt = 'violation_neck_tilt';
  static const String _keyViolationLyingDown = 'violation_lying_down';

  static String _todayDateString() {
    return DateTime.now().toIso8601String().split('T')[0];
  }

  static Future<void> saveTodayScore(int score) async {
    final prefs = await SharedPreferences.getInstance();
    final String today = _todayDateString();

    final Map<String, dynamic> scoresMap = await getDailyScores();
    scoresMap[today] = score;

    await prefs.setString(_keyDailyScores, jsonEncode(scoresMap));
  }

  static Future<Map<String, dynamic>> getDailyScores() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final String? jsonString = prefs.getString(_keyDailyScores);
    if (jsonString == null) return {};
    return jsonDecode(jsonString) as Map<String, dynamic>;
  }

  static Future<void> addSittingTime(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    final String today = _todayDateString();

    final prefsKey = '${_keySittingMinutes}_$today';
    final int currentMinutes = prefs.getInt(prefsKey) ?? 0;
    await prefs.setInt(prefsKey, currentMinutes + minutes);
  }

  static Future<int> getTodaySittingTime() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final String today = _todayDateString();
    return prefs.getInt('${_keySittingMinutes}_$today') ?? 0;
  }

  static Future<void> incrementViolationCategory(String violationType) async {
    final prefs = await SharedPreferences.getInstance();
    final String today = _todayDateString();
    String? prefix;
    switch (violationType) {
      case 'TOO_CLOSE':
        prefix = _keyViolationTooClose;
        break;
      case 'TOO_FAR':
        prefix = _keyViolationTooFar;
        break;
      case 'SLOUCHING':
        prefix = _keyViolationSlouch;
        break;
      case 'NECK_TILTED':
        prefix = _keyViolationNeckTilt;
        break;
      case 'LYING_DOWN':
        prefix = _keyViolationLyingDown;
        break;
    }
    if (prefix == null) return;
    final String key = '${prefix}_$today';
    final int current = prefs.getInt(key) ?? 0;
    await prefs.setInt(key, current + 1);
  }

  static Future<Map<String, int>> getTodayViolationBreakdown() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final String today = _todayDateString();

    return {
      'tooCloseCount': prefs.getInt('${_keyViolationTooClose}_$today') ?? 0,
      'tooFarCount': prefs.getInt('${_keyViolationTooFar}_$today') ?? 0,
      'slouchCount': prefs.getInt('${_keyViolationSlouch}_$today') ?? 0,
      'neckTiltCount': prefs.getInt('${_keyViolationNeckTilt}_$today') ?? 0,
      'lyingDownCount': prefs.getInt('${_keyViolationLyingDown}_$today') ?? 0,
    };
  }
}

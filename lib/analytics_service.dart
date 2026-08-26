import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class AnalyticsService {
  static const String _keyDailyScores = 'daily_scores';
  static const String _keySittingMinutes = 'sitting_minutes';

  static Future<void> saveTodayScore(int score) async {
    final prefs = await SharedPreferences.getInstance();
    String today = DateTime.now().toIso8601String().split('T')[0];
    
    Map<String, dynamic> scoresMap = await getDailyScores();
    scoresMap[today] = score;

    await prefs.setString(_keyDailyScores, jsonEncode(scoresMap));
  }

  static Future<Map<String, dynamic>> getDailyScores() async {
    final prefs = await SharedPreferences.getInstance();
    String? jsonString = prefs.getString(_keyDailyScores);
    if (jsonString == null) return {};
    return jsonDecode(jsonString) as Map<String, dynamic>;
  }

  static Future<void> addSittingTime(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    String today = DateTime.now().toIso8601String().split('T')[0];
    
    final prefsKey = '${_keySittingMinutes}_$today';
    int currentMinutes = prefs.getInt(prefsKey) ?? 0;
    await prefs.setInt(prefsKey, currentMinutes + minutes);
  }

  static Future<int> getTodaySittingTime() async {
    final prefs = await SharedPreferences.getInstance();
    String today = DateTime.now().toIso8601String().split('T')[0];
    return prefs.getInt('${_keySittingMinutes}_$today') ?? 0;
  }
}
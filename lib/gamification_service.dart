import 'package:shared_preferences/shared_preferences.dart';

class GamificationService {
  static const String _keyStreak = 'current_streak';
  static const String _keyLastStreakDate = 'last_streak_date';
  static const String _keyPoints = 'total_points';

  static Future<int> getStreak() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyStreak) ?? 0;
  }

  static Future<int> getPoints() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyPoints) ?? 0;
  }

  static Future<void> checkAndUpdateStreak(int todayScore) async {
    if (todayScore < 75) return;

    final prefs = await SharedPreferences.getInstance();
    String today = DateTime.now().toIso8601String().split('T')[0];
    String? lastDate = prefs.getString(_keyLastStreakDate);

    if (lastDate == today) return;

    int currentStreak = prefs.getInt(_keyStreak) ?? 0;

    if (lastDate != null) {
      DateTime last = DateTime.parse(lastDate);
      DateTime now = DateTime.parse(today);
      int difference = now.difference(last).inDays;

      if (difference == 1) {
        currentStreak += 1;
      } else if (difference > 1) {
        currentStreak = 1;
      }
    } else {
      currentStreak = 1;
    }

    await prefs.setInt(_keyStreak, currentStreak);
    await prefs.setString(_keyLastStreakDate, today);
    await addPoints(50);
  }

  static Future<void> addPoints(int points) async {
    final prefs = await SharedPreferences.getInstance();
    int currentPoints = prefs.getInt(_keyPoints) ?? 0;
    await prefs.setInt(_keyPoints, currentPoints + points);
  }

  static Future<List<Map<String, dynamic>>> getBadges() async {
    int streak = await getStreak();
    int points = await getPoints();

    return [
      {
        'title': 'Posture Starter',
        'description': 'Achieved a posture score above 75',
        'unlocked': points >= 50,
        'icon': '🌟',
      },
      {
        'title': '3-Day Streak Warrior',
        'description': 'Maintained good posture for 3 consecutive days',
        'unlocked': streak >= 3,
        'icon': '🔥',
      },
      {
        'title': 'Posture Champion',
        'description': 'Earned 500+ Posture Points',
        'unlocked': points >= 500,
        'icon': '🏆',
      },
      {
        'title': '7-Day Master',
        'description': 'Maintained good posture for a full week',
        'unlocked': streak >= 7,
        'icon': '👑',
      },
    ];
  }
}
import 'package:flutter/material.dart';
import 'gamification_service.dart';
import 'analytics_service.dart';

class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  int _streak = 0;
  int _points = 0;
  int _sittingMinutes = 0;
  static const int _dailyGoalMinutes = 30;
  List<Map<String, dynamic>> _badges = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final streak = await GamificationService.getStreak();
    final points = await GamificationService.getPoints();
    final badges = await GamificationService.getBadges();
    final minutes = await AnalyticsService.getTodaySittingTime();

    if (!mounted) return;
    setState(() {
      _streak = streak;
      _points = points;
      _badges = badges;
      _sittingMinutes = minutes;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    double goalProgress = (_sittingMinutes / _dailyGoalMinutes).clamp(0.0, 1.0);

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Daily Goals & Achievements', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        ),
        backgroundColor: const Color(0xFF1E293B),
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator(color: Colors.tealAccent))
            : SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Card(
                            color: const Color(0xFF1E293B),
                            elevation: 2,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                children: [
                                  const Text('🔥 Day Streak',
                                      style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.orangeAccent)),
                                  const SizedBox(height: 8),
                                  Text('$_streak Days',
                                      style: const TextStyle(
                                          fontSize: 22,
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Card(
                            color: const Color(0xFF1E293B),
                            elevation: 2,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                children: [
                                  const Text('⭐ Total Points',
                                      style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.amberAccent)),
                                  const SizedBox(height: 8),
                                  Text('$_points pts',
                                      style: const TextStyle(
                                          fontSize: 22,
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    const Text('Daily Goal Progress',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                    const SizedBox(height: 8),
                    Card(
                      color: const Color(0xFF1E293B),
                      elevation: 2,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Expanded(
                                  child: Text('Target: 30 Mins Healthy Sitting',
                                      style: TextStyle(fontSize: 13, color: Colors.white70)),
                                ),
                                Text('$_sittingMinutes / $_dailyGoalMinutes min',
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.tealAccent)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(5),
                              child: LinearProgressIndicator(
                                value: goalProgress,
                                minHeight: 10,
                                backgroundColor: Colors.white12,
                                color: Colors.tealAccent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text('Badges & Rewards',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                    const SizedBox(height: 8),
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _badges.length,
                      itemBuilder: (context, index) {
                        final badge = _badges[index];
                        final bool unlocked = badge['unlocked'] ?? false;
                        return Card(
                          color: const Color(0xFF1E293B),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          child: ListTile(
                            leading: Text(
                              badge['icon'],
                              style: const TextStyle(fontSize: 28),
                            ),
                            title: Text(
                              badge['title'],
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: unlocked ? Colors.white : Colors.white38,
                              ),
                            ),
                            subtitle: Text(badge['description'], style: const TextStyle(color: Colors.white54, fontSize: 12)),
                            trailing: Icon(
                              unlocked ? Icons.check_circle : Icons.lock_outline,
                              color: unlocked ? Colors.greenAccent : Colors.white38,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
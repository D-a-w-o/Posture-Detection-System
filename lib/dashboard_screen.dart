import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'analytics_service.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic> _scoresHistory = {};
  int _todaySittingMinutes = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAnalyticsData();
  }

  Future<void> _loadAnalyticsData() async {
    final scores = await AnalyticsService.getDailyScores();
    final minutes = await AnalyticsService.getTodaySittingTime();
    if (!mounted) return;
    setState(() {
      _scoresHistory = scores;
      _todaySittingMinutes = minutes;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Posture Analytics & Reports', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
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
                    Card(
                      color: const Color(0xFF1E293B),
                      elevation: 3,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            Expanded(
                              child: Column(
                                children: [
                                  const Icon(Icons.timer, color: Colors.tealAccent, size: 32),
                                  const SizedBox(height: 6),
                                  const Text('Sitting Time', style: TextStyle(color: Colors.white54, fontSize: 12)),
                                  Text('$_todaySittingMinutes mins',
                                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                                ],
                              ),
                            ),
                            Container(height: 40, width: 1, color: Colors.white12),
                            const Expanded(
                              child: Column(
                                children: [
                                  Icon(Icons.health_and_safety, color: Colors.greenAccent, size: 32),
                                  SizedBox(height: 6),
                                  Text('Health Status', style: TextStyle(color: Colors.white54, fontSize: 12)),
                                  Text('Good',
                                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.greenAccent)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Weekly Posture Score Trend',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 220,
                      child: Card(
                        color: const Color(0xFF1E293B),
                        elevation: 3,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 20, left: 12, top: 24, bottom: 12),
                          child: LineChart(
                            LineChartData(
                              gridData: const FlGridData(show: true),
                              titlesData: const FlTitlesData(
                                rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              ),
                              borderData: FlBorderData(show: false),
                              minY: 0,
                              maxY: 100,
                              lineBarsData: [
                                LineChartBarData(
                                  spots: _generateSpots(),
                                  isCurved: true,
                                  color: Colors.tealAccent,
                                  barWidth: 4,
                                  isStrokeCapRound: true,
                                  dotData: const FlDotData(show: true),
                                  belowBarData: BarAreaData(
                                    show: true,
                                    color: Colors.tealAccent.withValues(alpha: 0.15),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  List<FlSpot> _generateSpots() {
    if (_scoresHistory.isEmpty) {
      return const [FlSpot(0, 80), FlSpot(1, 85), FlSpot(2, 78), FlSpot(3, 92)];
    }
    List<FlSpot> spots = [];
    int index = 0;
    _scoresHistory.forEach((key, value) {
      spots.add(FlSpot(index.toDouble(), (value as num).toDouble()));
      index++;
    });
    return spots;
  }
}
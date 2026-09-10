import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'analytics_service.dart';
import 'gamification_service.dart';
import 'voice_service.dart';
import 'storage_service.dart';
import 'app_blocker_service.dart';
import 'parent_dashboard_screen.dart';
import 'kids_hub_screen.dart';

class MonitorScreen extends StatefulWidget {
  const MonitorScreen({super.key});

  @override
  State<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends State<MonitorScreen> with WidgetsBindingObserver {
  static const EventChannel _metricsChannel =
      EventChannel('com.example.safeguard/posture_metrics');

  StreamSubscription<dynamic>? _metricsSubscription;
  Timer? _analyticsTimer;

  bool _isCalibrated = false;
  bool _isManualCalibrating = false;
  int _calibrationFrameCount = 0;
  static const int _requiredCalibrationFrames = 15;

  int _postureScore = 100;
  bool _postureWarning = false;
  bool _distanceWarning = false;
  bool _serviceRunning = false;

  // Face Visual Feedback
  bool _hasFace = false;
  double _faceLeft = 0.0;
  double _faceTop = 0.0;
  double _faceWidthRel = 0.0;
  double _faceHeightRel = 0.0;
  double _headYaw = 0.0;
  double _headRoll = 0.0;

  bool _isKidsMode = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkKidsModeStatus();
    _startMonitoring();
    _listenToNativeMetrics();

    _analyticsTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (_serviceRunning && _isCalibrated) {
        AnalyticsService.addSittingTime(1);
        AnalyticsService.saveTodayScore(_postureScore);
        GamificationService.checkAndUpdateStreak(_postureScore);
      }
    });
  }

  Future<void> _checkKidsModeStatus() async {
    final active = await StorageService.isKidsModeActive();
    if (mounted) setState(() => _isKidsMode = active);
  }

  Future<void> _startMonitoring() async {
    final bool isEnabled = await StorageService.isMonitoringEnabled();
    if (!isEnabled) return;

    final cameraStatus = await Permission.camera.request();
    if (!cameraStatus.isGranted) return;

    await Permission.notification.request();
    await AppBlockerService.startBackgroundService();
    await AppBlockerService.startPostureMonitoringService();
  }

  void _listenToNativeMetrics() {
    _metricsSubscription = _metricsChannel.receiveBroadcastStream().listen(
      (data) {
        if (!mounted || data is! Map) return;

        setState(() {
          _postureScore = (data['postureScore'] as num?)?.toInt() ?? 100;
          _hasFace = data['hasFace'] as bool? ?? false;
          _faceLeft = (data['faceLeft'] as num?)?.toDouble() ?? 0.0;
          _faceTop = (data['faceTop'] as num?)?.toDouble() ?? 0.0;
          _faceWidthRel = (data['faceWidthRel'] as num?)?.toDouble() ?? 0.0;
          _faceHeightRel = (data['faceHeightRel'] as num?)?.toDouble() ?? 0.0;
          _headYaw = (data['headYaw'] as num?)?.toDouble() ?? 0.0;
          _headRoll = (data['headRoll'] as num?)?.toDouble() ?? 0.0;
          _isCalibrated = data['isCalibrated'] as bool? ?? false;
          _isManualCalibrating = data['isManualCalibrating'] as bool? ?? false;
          _calibrationFrameCount = (data['calibrationProgress'] as num?)?.toInt() ?? 0;
          _postureWarning = data['postureWarning'] as bool? ?? false;
          _distanceWarning = data['distanceWarning'] as bool? ?? false;
          _serviceRunning = data['serviceRunning'] as bool? ?? false;
        });
      },
      onError: (err) => debugPrint("Metrics stream error: $err"),
    );
  }

  Future<void> _handleManualCalibration() async {
    if (_isManualCalibrating) return;
    setState(() => _isManualCalibrating = true);
    await AppBlockerService.triggerCalibration();
    VoiceService.speakAlert("Hold phone at eye level and sit straight. Calibrating.");
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _metricsSubscription?.cancel();
    _analyticsTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        elevation: 0,
        title: Row(
          children: [
            const Icon(Icons.shield_outlined, color: Colors.tealAccent, size: 24),
            const SizedBox(width: 8),
            Text(
              _isKidsMode ? 'PostureShield Kids' : 'PostureShield Pro',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.child_care, color: Colors.amberAccent),
            tooltip: 'Kids Zone',
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const KidsHubScreen()));
            },
          ),
          IconButton(
            icon: const Icon(Icons.tune, color: Colors.white70),
            tooltip: 'Parent Settings',
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const ParentDashboardScreen()));
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          // Background Smart Camera Canvas
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF0F172A), Color(0xFF161F30)],
              ),
            ),
            child: Stack(
              children: [
                CustomPaint(
                  size: Size.infinite,
                  painter: PostureLandmarkPainter(
                    hasFace: _hasFace,
                    faceLeft: _faceLeft,
                    faceTop: _faceTop,
                    faceWidth: _faceWidthRel,
                    faceHeight: _faceHeightRel,
                    headYaw: _headYaw,
                    headRoll: _headRoll,
                    postureWarning: _postureWarning,
                    distanceWarning: _distanceWarning,
                  ),
                ),
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(height: 100),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B).withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _serviceRunning ? Colors.tealAccent.withValues(alpha: 0.5) : Colors.orangeAccent.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _serviceRunning ? Icons.verified_user : Icons.sync,
                              color: _serviceRunning ? Colors.tealAccent : Colors.orangeAccent,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _serviceRunning ? 'AI Posture Protection Active' : 'Initializing AI Service...',
                              style: TextStyle(
                                color: _serviceRunning ? Colors.tealAccent : Colors.orangeAccent,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Manual Calibration Top Card
          if (!_isCalibrated && !_isManualCalibrating)
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.tealAccent, width: 2),
                ),
                child: Column(
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.center_focus_strong, color: Colors.tealAccent, size: 26),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Posture Calibration Required\nSit up straight and tap Calibrate.',
                            style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.tealAccent,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.straighten, color: Colors.black, size: 20),
                        label: const Text('Calibrate Posture Now', style: TextStyle(fontWeight: FontWeight.bold)),
                        onPressed: _handleManualCalibration,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          if (_isManualCalibrating)
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.teal.shade900.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.tealAccent, width: 2),
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 3, color: Colors.tealAccent),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Calibrating Posture Baseline ($_calibrationFrameCount/$_requiredCalibrationFrames)...\nKeep posture stable.',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class PostureLandmarkPainter extends CustomPainter {
  final bool hasFace;
  final double faceLeft;
  final double faceTop;
  final double faceWidth;
  final double faceHeight;
  final double headYaw;
  final double headRoll;
  final bool postureWarning;
  final bool distanceWarning;

  PostureLandmarkPainter({
    required this.hasFace,
    required this.faceLeft,
    required this.faceTop,
    required this.faceWidth,
    required this.faceHeight,
    required this.headYaw,
    required this.headRoll,
    required this.postureWarning,
    required this.distanceWarning,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final statusColor = (postureWarning || distanceWarning)
        ? Colors.amberAccent
        : (hasFace ? Colors.tealAccent : Colors.white30);

    final Paint borderPaint = Paint()
      ..color = statusColor.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    final Paint fillPaint = Paint()
      ..color = statusColor.withValues(alpha: 0.08)
      ..style = PaintingStyle.fill;

    if (hasFace && faceWidth > 0 && faceHeight > 0) {
      final double rectWidth = (faceWidth * size.width).clamp(120.0, size.width * 0.8);
      final double rectHeight = (faceHeight * size.height).clamp(140.0, size.height * 0.8);
      final double rectLeft = (size.width - rectWidth) / 2;
      final double rectTop = (size.height - rectHeight) / 2 - 20;

      final Rect faceRect = Rect.fromLTWH(rectLeft, rectTop, rectWidth, rectHeight);
      final RRect rrect = RRect.fromRectAndRadius(faceRect, const Radius.circular(20));

      canvas.drawRRect(rrect, fillPaint);
      canvas.drawRRect(rrect, borderPaint);

      // Corner Brackets
      const double cornerLen = 24.0;
      final Paint cornerPaint = Paint()
        ..color = statusColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(Offset(rectLeft, rectTop), Offset(rectLeft + cornerLen, rectTop), cornerPaint);
      canvas.drawLine(Offset(rectLeft, rectTop), Offset(rectLeft, rectTop + cornerLen), cornerPaint);

      canvas.drawLine(Offset(rectLeft + rectWidth, rectTop), Offset(rectLeft + rectWidth - cornerLen, rectTop), cornerPaint);
      canvas.drawLine(Offset(rectLeft + rectWidth, rectTop), Offset(rectLeft + rectWidth, rectTop + cornerLen), cornerPaint);

      canvas.drawLine(Offset(rectLeft, rectTop + rectHeight), Offset(rectLeft + cornerLen, rectTop + rectHeight), cornerPaint);
      canvas.drawLine(Offset(rectLeft, rectTop + rectHeight), Offset(rectLeft, rectTop + rectHeight - cornerLen), cornerPaint);

      canvas.drawLine(Offset(rectLeft + rectWidth, rectTop + rectHeight), Offset(rectLeft + rectWidth - cornerLen, rectTop + rectHeight), cornerPaint);
      canvas.drawLine(Offset(rectLeft + rectWidth, rectTop + rectHeight), Offset(rectLeft + rectWidth, rectTop + rectHeight - cornerLen), cornerPaint);

      // Center Point & Tilt Bar
      final Offset center = faceRect.center;
      canvas.drawCircle(center, 8, Paint()..color = statusColor);
      canvas.drawCircle(center, 14, Paint()..color = statusColor.withValues(alpha: 0.3)..style = PaintingStyle.stroke..strokeWidth = 2);

      const double barLen = 60.0;
      final double rollRad = (headRoll * math.pi / 180.0);
      final Offset p1 = Offset(center.dx - barLen * 0.5 * math.cos(rollRad), center.dy - barLen * 0.5 * math.sin(rollRad));
      final Offset p2 = Offset(center.dx + barLen * 0.5 * math.cos(rollRad), center.dy + barLen * 0.5 * math.sin(rollRad));
      canvas.drawLine(p1, p2, Paint()..color = Colors.cyanAccent..strokeWidth = 3.0);
    } else {
      final Offset center = Offset(size.width / 2, size.height / 2 - 30);
      canvas.drawCircle(center, 80, Paint()..color = Colors.white10..style = PaintingStyle.stroke..strokeWidth = 2);
      canvas.drawCircle(center, 6, Paint()..color = Colors.white30);
    }
  }

  @override
  bool shouldRepaint(covariant PostureLandmarkPainter oldDelegate) => true;
}

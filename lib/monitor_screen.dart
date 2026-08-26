import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'analytics_service.dart';
import 'gamification_service.dart';
import 'voice_service.dart';
import 'biometric_service.dart';
import 'storage_service.dart';
import 'overlay_service.dart';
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
  bool _isLockedOut = false;
  bool _serviceRunning = false;

  // Real-time Face Visual Feedback Points
  bool _hasFace = false;
  double _faceLeft = 0.0;
  double _faceTop = 0.0;
  double _faceWidthRel = 0.0;
  double _faceHeightRel = 0.0;
  double _headYaw = 0.0;
  double _headRoll = 0.0;

  final TextEditingController _lockoutPinController = TextEditingController();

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
    if (!isEnabled) {
      debugPrint("Monitoring is currently disabled by user in Settings.");
      return;
    }

    final cameraStatus = await Permission.camera.request();
    if (!cameraStatus.isGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Camera permission is required for posture monitoring'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    await Permission.notification.request();
    await AppBlockerService.startBackgroundService();
    await AppBlockerService.startPostureMonitoringService();
    await AppBlockerService.resumeNativeCamera();
    await AppBlockerService.hideFloatingBubble();
  }

  void _listenToNativeMetrics() {
    _metricsSubscription = _metricsChannel.receiveBroadcastStream().listen(
      (event) {
        if (event is! Map) return;
        if (!mounted) return;

        final wasCalibrated = _isCalibrated;
        final wasLockedOut = _isLockedOut;

        setState(() {
          _postureScore = (event['postureScore'] as num?)?.toInt() ?? _postureScore;
          _isCalibrated = event['isCalibrated'] == true;
          _isManualCalibrating = event['isManualCalibrating'] == true;
          _calibrationFrameCount =
              (event['calibrationProgress'] as num?)?.toInt() ?? _calibrationFrameCount;
          _isLockedOut = event['isLockedOut'] == true;
          _postureWarning = event['postureWarning'] == true;
          _distanceWarning = event['distanceWarning'] == true;
          _serviceRunning = event['serviceRunning'] == true;

          _hasFace = event['hasFace'] == true;
          _faceLeft = (event['faceLeft'] as num?)?.toDouble() ?? 0.0;
          _faceTop = (event['faceTop'] as num?)?.toDouble() ?? 0.0;
          _faceWidthRel = (event['faceWidthRel'] as num?)?.toDouble() ?? 0.0;
          _faceHeightRel = (event['faceHeightRel'] as num?)?.toDouble() ?? 0.0;
          _headYaw = (event['headYaw'] as num?)?.toDouble() ?? 0.0;
          _headRoll = (event['headRoll'] as num?)?.toDouble() ?? 0.0;
        });

        if (!wasCalibrated && _isCalibrated) {
          VoiceService.speakAlert('Posture Calibration Saved');
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✨ Posture Calibration Complete! Ideal baseline saved.'),
              backgroundColor: Colors.green,
            ),
          );
        }

        if (!wasLockedOut && _isLockedOut) {
          VoiceService.speakAlert('Sit straight and hold screen away!');
          SharedPreferences.getInstance().then((prefs) {
            prefs.setBool('is_locked_out', true);
          });
        } else if (wasLockedOut && !_isLockedOut) {
          SharedPreferences.getInstance().then((prefs) {
            prefs.setBool('is_locked_out', false);
          });
        }
      },
      onError: (error) {
        debugPrint('Posture metrics stream error: $error');
      },
    );
  }

  Future<void> _handleManualCalibration() async {
    final success = await AppBlockerService.triggerCalibration();
    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🎯 Position your head straight to complete calibration...'),
          backgroundColor: Colors.teal,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      AppBlockerService.hideFloatingBubble();
      StorageService.isMonitoringEnabled().then((isEnabled) {
        if (isEnabled) {
          AppBlockerService.resumeNativeCamera();
        }
      });
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      StorageService.isMonitoringEnabled().then((isEnabled) {
        if (isEnabled) {
          AppBlockerService.showFloatingBubble();
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _metricsSubscription?.cancel();
    _analyticsTimer?.cancel();
    _lockoutPinController.dispose();
    VoiceService.stop();
    super.dispose();
  }

  Future<void> _openParentGateway() async {
    final navigator = Navigator.of(context);
    final bool authSuccess = await BiometricService.authenticateParent();
    if (authSuccess && mounted) {
      navigator.push(
        MaterialPageRoute(builder: (context) => const ParentDashboardScreen(isPreAuthenticated: true)),
      );
      return;
    }

    _showParentPinDialog();
  }

  void _showParentPinDialog() {
    _lockoutPinController.clear();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.security, color: Colors.indigoAccent),
              SizedBox(width: 10),
              Text('Parent Authorization', style: TextStyle(color: Colors.white, fontSize: 18)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Enter 4-digit Parent PIN to open Control Center:',
                  style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 16),
              TextField(
                controller: _lockoutPinController,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 24, letterSpacing: 8),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFF0F172A),
                  hintText: '••••',
                  hintStyle: const TextStyle(color: Colors.white24, letterSpacing: 0, fontSize: 14),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.indigoAccent,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                final navigator = Navigator.of(context);
                final messenger = ScaffoldMessenger.of(context);
                final bool isValid = await StorageService.verifyPin(_lockoutPinController.text);
                if (isValid && mounted) {
                  navigator.pop();
                  navigator.push(
                    MaterialPageRoute(builder: (context) => const ParentDashboardScreen(isPreAuthenticated: true)),
                  );
                } else if (mounted) {
                  messenger.showSnackBar(
                    const SnackBar(content: Text('Incorrect Parent PIN! Access Denied.'), backgroundColor: Colors.red),
                  );
                }
              },
              child: const Text('Unlock Settings', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.shield, color: Colors.tealAccent, size: 24),
            SizedBox(width: 8),
            Text('PostureShield Kids', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
          ],
        ),
        backgroundColor: const Color(0xFF1E293B),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.child_care, color: Colors.orangeAccent, size: 26),
            tooltip: 'Kids Safe Zone',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const KidsHubScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.admin_panel_settings, color: Colors.indigoAccent, size: 26),
            tooltip: 'Parent Dashboard',
            onPressed: _openParentGateway,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background Smart Camera & Live Posture Vision Canvas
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
                // Live Posture Landmarks & Alignment Painter Overlay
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
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _serviceRunning ? Icons.verified_user : Icons.sync,
                                  color: _serviceRunning ? Colors.tealAccent : Colors.orangeAccent,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _serviceRunning ? 'AI Live Posture Protection Active' : 'Initializing AI Camera Service...',
                                  style: TextStyle(
                                    color: _serviceRunning ? Colors.tealAccent : Colors.orangeAccent,
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Continuous background protection while using YouTube & learning apps',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white54, fontSize: 11),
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

          // Manual Calibration Bar / Card (Top Overlay)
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
                  boxShadow: [
                    BoxShadow(
                      color: Colors.tealAccent.withValues(alpha: 0.2),
                      blurRadius: 16,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.center_focus_strong, color: Colors.tealAccent, size: 28),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Posture Calibration Required',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Sit up straight, hold phone at eye level, then tap Calibrate.',
                                style: TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.tealAccent,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(Icons.straighten, color: Colors.black),
                        label: const Text(
                          'Calibrate Posture Now',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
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
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 3, color: Colors.tealAccent),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Calibrating Posture Baseline...',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            'Keep posture stable and look forward ($_calibrationFrameCount/$_requiredCalibrationFrames)',
                            style: const TextStyle(color: Colors.tealAccent, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Aligned Top Header Controls: Posture Calibrated Status & Posture Score
          if (_isCalibrated)
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Posture Calibrated / Alert Badge
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B).withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.tealAccent.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              (_postureWarning || _distanceWarning) ? Icons.warning_amber_rounded : Icons.check_circle,
                              color: (_postureWarning || _distanceWarning) ? Colors.amberAccent : Colors.tealAccent,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      (_postureWarning || _distanceWarning) ? 'Posture Alert ⚠️' : 'Posture Calibrated ✓',
                                      style: TextStyle(
                                        color: (_postureWarning || _distanceWarning) ? Colors.amberAccent : Colors.tealAccent,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  const Text(
                                    'AI Safeguard Active',
                                    style: TextStyle(color: Colors.white54, fontSize: 10),
                                    maxLines: 1,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: _handleManualCalibration,
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.refresh, color: Colors.cyanAccent, size: 14),
                                    const SizedBox(width: 2),
                                    Text(
                                      'Recalibrate',
                                      style: TextStyle(
                                        color: Colors.cyanAccent.shade100,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Posture Score Badge
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B).withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: _postureScore > 75
                              ? Colors.tealAccent
                              : (_postureScore > 50 ? Colors.orangeAccent : Colors.redAccent),
                          width: 2,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text('Score', style: TextStyle(color: Colors.white70, fontSize: 10)),
                          Text(
                            '$_postureScore',
                            style: TextStyle(
                              color: _postureScore > 75
                                  ? Colors.tealAccent
                                  : (_postureScore > 50 ? Colors.orangeAccent : Colors.redAccent),
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

          if (_isLockedOut)
            Container(
              color: const Color(0xFF0F172A).withValues(alpha: 0.96),
              padding: const EdgeInsets.all(24),
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_isKidsMode ? '🦁' : '🧘', style: const TextStyle(fontSize: 84)),
                      const SizedBox(height: 16),
                      Text(
                        _isKidsMode ? 'Sit Straight & Hold the Screen Away!' : 'Sit Up Straight & Maintain Safe Distance',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.amberAccent,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _isKidsMode
                            ? 'Screen lockout active. Correct your posture and hold phone at a safe distance.'
                            : 'PostureShield Ergonomic Warning: Incorrect posture or close screen distance detected. Straighten posture to resume.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      const SizedBox(height: 32),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.tealAccent,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        icon: const Icon(Icons.check_circle, color: Colors.black),
                        label: Text(
                          _isKidsMode ? 'I am Sitting Straight Now' : 'I Have Corrected My Posture',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        onPressed: () async {
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setBool('is_locked_out', false);
                          setState(() => _isLockedOut = false);
                          await OverlayService.closeOverlay();
                        },
                      ),
                      const SizedBox(height: 16),
                      TextButton.icon(
                        onPressed: _openParentGateway,
                        icon: const Icon(Icons.lock_open, color: Colors.white54, size: 18),
                        label: const Text('Parent Override PIN', style: TextStyle(color: Colors.white54)),
                      ),
                    ],
                  ),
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

      // Target Corner Brackets
      const double cornerLen = 24.0;
      final Paint cornerPaint = Paint()
        ..color = statusColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round;

      // Top-Left Corner
      canvas.drawLine(Offset(rectLeft, rectTop), Offset(rectLeft + cornerLen, rectTop), cornerPaint);
      canvas.drawLine(Offset(rectLeft, rectTop), Offset(rectLeft, rectTop + cornerLen), cornerPaint);

      // Top-Right Corner
      canvas.drawLine(Offset(rectLeft + rectWidth, rectTop), Offset(rectLeft + rectWidth - cornerLen, rectTop), cornerPaint);
      canvas.drawLine(Offset(rectLeft + rectWidth, rectTop), Offset(rectLeft + rectWidth, rectTop + cornerLen), cornerPaint);

      // Bottom-Left Corner
      canvas.drawLine(Offset(rectLeft, rectTop + rectHeight), Offset(rectLeft + cornerLen, rectTop + rectHeight), cornerPaint);
      canvas.drawLine(Offset(rectLeft, rectTop + rectHeight), Offset(rectLeft, rectTop + rectHeight - cornerLen), cornerPaint);

      // Bottom-Right Corner
      canvas.drawLine(Offset(rectLeft + rectWidth, rectTop + rectHeight), Offset(rectLeft + rectWidth - cornerLen, rectTop + rectHeight), cornerPaint);
      canvas.drawLine(Offset(rectLeft + rectWidth, rectTop + rectHeight), Offset(rectLeft + rectWidth, rectTop + rectHeight - cornerLen), cornerPaint);

      // Live Posture Center Point & Target Dot
      final Offset center = faceRect.center;
      canvas.drawCircle(center, 8, Paint()..color = statusColor);
      canvas.drawCircle(center, 14, Paint()..color = statusColor.withValues(alpha: 0.3)..style = PaintingStyle.stroke..strokeWidth = 2);

      // Head Roll Level Indicator Bar
      const double barLen = 60.0;
      final double rollRad = (headRoll * 3.14159 / 180.0);
      final Offset p1 = Offset(center.dx - barLen * 0.5 * math.cos(rollRad), center.dy - barLen * 0.5 * math.sin(rollRad));
      final Offset p2 = Offset(center.dx + barLen * 0.5 * math.cos(rollRad), center.dy + barLen * 0.5 * math.sin(rollRad));
      canvas.drawLine(p1, p2, Paint()..color = Colors.cyanAccent..strokeWidth = 3.0);
    } else {
      // Searching Visual Canvas Target
      final Offset center = Offset(size.width / 2, size.height / 2 - 30);
      canvas.drawCircle(center, 80, Paint()..color = Colors.white10..style = PaintingStyle.stroke..strokeWidth = 2);
      canvas.drawCircle(center, 6, Paint()..color = Colors.white30);
    }
  }

  @override
  bool shouldRepaint(covariant PostureLandmarkPainter oldDelegate) => true;
}

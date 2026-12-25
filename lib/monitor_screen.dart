import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'app_theme.dart';
import 'analytics_service.dart';
import 'gamification_service.dart';
import 'voice_service.dart';
import 'storage_service.dart';
import 'app_blocker_service.dart';
import 'parent_dashboard_screen.dart';
import 'kids_hub_screen.dart';
import 'goals_screen.dart';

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
  int _requiredCalibrationFrames = 10;
  String _calibrationMessage = 'Sit up straight and tap Calibrate';

  int _postureScore = 100;
  double _tiltAngle = 0.0;
  double _pitchAngle = 0.0;
  double _phoneTiltDeg = 0.0;
  double _distanceRatio = 1.0;
  String _sensitivity = 'balanced';
  String _violationType = 'NONE';
  bool _isLyingDown = false;
  bool _isLockedOut = false;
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
    _checkPendingParentDashboardOrKidsMode();
    _startMonitoring();
    _listenToNativeMetrics();

    _analyticsTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (_serviceRunning && _isCalibrated && _hasFace) {
        AnalyticsService.saveTodayScore(_postureScore);
        GamificationService.checkAndUpdateStreak(_postureScore);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPendingParentDashboardOrKidsMode();
    }
  }

  Future<void> _checkPendingParentDashboardOrKidsMode() async {
    final bool openParent = await AppBlockerService.consumeOpenParentDashboardPending();
    if (openParent && mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const ParentDashboardScreen(isPreAuthenticated: true),
        ),
      );
      return;
    }
    await _checkKidsModeStatus();
  }

  Future<void> _checkKidsModeStatus() async {
    final active = await StorageService.isKidsModeActive();
    if (!mounted) return;
    setState(() => _isKidsMode = active);
    if (active && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const KidsHubScreen()),
      );
    }
  }

  Future<void> _startMonitoring() async {
    final bool isEnabled = await StorageService.isMonitoringEnabled();
    if (!isEnabled) return;

    final cameraStatus = await Permission.camera.request();
    if (!cameraStatus.isGranted) return;

    await Permission.notification.request();
    await AppBlockerService.startPostureMonitoringService();
  }

  void _listenToNativeMetrics() {
    _metricsSubscription = _metricsChannel.receiveBroadcastStream().listen(
      (data) {
        if (!mounted || data is! Map) return;

        setState(() {
          _postureScore = (data['postureScore'] as num?)?.toInt() ?? 100;
          _tiltAngle = (data['tiltAngle'] as num?)?.toDouble() ?? 0.0;
          _pitchAngle = (data['pitchAngle'] as num?)?.toDouble() ?? 0.0;
          _phoneTiltDeg = (data['phoneTiltDeg'] as num?)?.toDouble() ?? 0.0;
          _distanceRatio = (data['distanceRatio'] as num?)?.toDouble() ?? 1.0;
          _sensitivity = data['sensitivity'] as String? ?? 'balanced';
          _violationType = data['violationType'] as String? ?? 'NONE';
          _isLyingDown = data['isLyingDown'] as bool? ?? false;
          _isLockedOut = data['isLockedOut'] as bool? ?? false;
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
          _requiredCalibrationFrames = (data['calibrationRequired'] as num?)?.toInt() ?? 10;
          _calibrationMessage = data['calibrationMessage'] as String? ?? 'Keep posture steady.';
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

  String _getDistanceStatusLabel() {
    if (!_serviceRunning || !_hasFace || !_isCalibrated) return 'Waiting';
    if (_violationType == 'TOO_CLOSE') return 'Too Close';
    if (_violationType == 'TOO_FAR') return 'Too Far';
    return 'Optimal';
  }

  Color _getDistanceStatusColor(AppPalette p) {
    final label = _getDistanceStatusLabel();
    if (label == 'Too Close' || label == 'Too Far') return p.warning;
    if (label == 'Optimal') return p.success;
    return p.textMuted;
  }

  String _getStatusPillText() {
    if (!_serviceRunning) return 'PAUSED';
    if (!_isCalibrated) return 'CALIBRATE';
    if (!_hasFace) return 'NO FACE';
    if (_isLockedOut) return 'LOCKED';
    if (_postureWarning || _distanceWarning || _violationType != 'NONE') return 'WARNING';
    return 'GOOD';
  }

  Color _getStatusPillColor(AppPalette p) {
    switch (_getStatusPillText()) {
      case 'GOOD':
        return p.success;
      case 'WARNING':
        return p.warning;
      case 'LOCKED':
        return p.danger;
      default:
        return p.textMuted;
    }
  }

  Future<void> _openKidsZoneWithOptionalTimer() async {
    final int existingEndMs = await AppBlockerService.getChildSessionEndEpochMs();
    final int existingRemaining = StorageService.getRemainingSessionSeconds(existingEndMs);

    if (!mounted) return;
    if (existingRemaining > 0) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const KidsHubScreen()));
      return;
    }

    final p = AppPalette.of(context);
    int selectedMinutes = 0;
    final TextEditingController customController = TextEditingController();

    final bool? launch = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              backgroundColor: p.bgSurfaceElevated,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: p.borderSubtle),
              ),
              title: Row(
                children: [
                  IosIconBadge(icon: Icons.child_care_rounded, color: p.accentPrimary, size: 36, iconSize: 19),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Start Kids Safe Zone',
                      style: TextStyle(color: p.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Optional Session Countdown Timer (locks Kids Zone & YouTube Kids behind Parent PIN when time ends):',
                      style: TextStyle(color: p.textSecondary, fontSize: 12, height: 1.4),
                    ),
                    const SizedBox(height: 14),
                    IosSegmentedControl<int>(
                      values: const [0, 5, 15, 30, 60],
                      selected: [0, 5, 15, 30, 60].contains(selectedMinutes) ? selectedMinutes : -1,
                      labelBuilder: (m) => m == 0 ? 'Off' : '${m}m',
                      onChanged: (mins) {
                        setDialogState(() {
                          selectedMinutes = mins;
                          customController.text = mins > 0 ? mins.toString() : '';
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: customController,
                      keyboardType: TextInputType.number,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                      onChanged: (val) {
                        final int? parsed = int.tryParse(val.trim());
                        setDialogState(() {
                          selectedMinutes = (parsed != null && parsed > 0) ? parsed : 0;
                        });
                      },
                      decoration: InputDecoration(
                        labelText: 'Custom Minutes (optional)',
                        labelStyle: TextStyle(color: p.textMuted, fontSize: 12),
                        suffixText: 'mins',
                        suffixStyle: TextStyle(color: p.accentPrimary, fontWeight: FontWeight.w800),
                        filled: true,
                        fillColor: p.bgSubtle,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppTheme.radiusInput),
                          borderSide: BorderSide(color: p.borderSubtle),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppTheme.radiusInput),
                          borderSide: BorderSide(color: p.borderSubtle),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text('Cancel', style: TextStyle(color: p.textMuted, fontWeight: FontWeight.w700)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: p.accentPrimary,
                    foregroundColor: p.accentOnPrimary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Enter Kids Zone', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            );
          },
        );
      },
    );

    customController.dispose();
    if (launch != true || !mounted) return;

    if (selectedMinutes > 0) {
      await AppBlockerService.setChildSessionTimer(selectedMinutes);
    }
    if (!mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => const KidsHubScreen()));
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
    final p = AppPalette.of(context);
    final Color statusColor = _getStatusPillColor(p);
    final String statusText = _getStatusPillText();
    final String distanceLabel = _getDistanceStatusLabel();
    final Color distanceColor = _getDistanceStatusColor(p);
    final String orientationLabel = _isLyingDown ? 'Lying Down' : 'Upright';
    final Color orientationColor = _isLyingDown ? p.danger : p.success;

    return Scaffold(
      backgroundColor: p.bgCanvas,
      appBar: IosGlassAppBar(
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: p.accentSoft,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(Icons.shield_outlined, color: p.accentPrimary, size: 17),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                _isKidsMode ? 'PostureShield Kids' : 'PostureShield',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          const ThemeToggleButton(),
          IconButton(
            icon: Icon(Icons.emoji_events_outlined, color: p.accentPrimary, size: 22),
            tooltip: 'Goals & Achievements',
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const GoalsScreen()));
            },
          ),
          IconButton(
            icon: Icon(Icons.child_care_rounded, color: p.warning, size: 22),
            tooltip: 'Kids Zone',
            onPressed: _openKidsZoneWithOptionalTimer,
          ),
          IconButton(
            icon: Icon(Icons.admin_panel_settings_outlined, color: p.textSecondary, size: 22),
            tooltip: 'Parent Control',
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const ParentDashboardScreen()));
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          // Background Smart Telemetry Canvas
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: p.isDark
                    ? const [Color(0xFF0B0F19), Color(0xFF131B2C)]
                    : const [Color(0xFFF6F7F9), Color(0xFFEAEFF5)],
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
                    isDark: p.isDark,
                    accentColor: p.accentPrimary,
                  ),
                ),
                Align(
                  alignment: const Alignment(0, -0.15),
                  child: IosSoftPill(
                    text: _serviceRunning
                        ? (_violationType == 'NONE'
                            ? 'AI Posture Protection Active'
                            : 'Alert: ${_violationType.replaceAll('_', ' ')}')
                        : 'Monitoring Paused',
                    icon: _serviceRunning ? Icons.verified_user_rounded : Icons.pause_circle_outline_rounded,
                    color: _serviceRunning
                        ? (_violationType == 'NONE' ? p.accentPrimary : p.warning)
                        : p.textMuted,
                  ),
                ),
              ],
            ),
          ),

          // Manual Calibration Top Card
          if (!_isCalibrated && !_isManualCalibrating)
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: IosCard(
                padding: const EdgeInsets.all(16),
                borderColor: p.accentPrimary.withValues(alpha: 0.45),
                child: Column(
                  children: [
                    Row(
                      children: [
                        IosIconBadge(icon: Icons.center_focus_strong_rounded, color: p.accentPrimary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Posture Calibration Required',
                                style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Sit up straight at a comfortable viewing distance, then tap Calibrate.',
                                style: TextStyle(color: p.textMuted, fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: p.accentPrimary,
                          foregroundColor: p.accentOnPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.straighten_rounded, size: 18),
                        label: const Text('Calibrate Posture Now', style: TextStyle(fontWeight: FontWeight.w800)),
                        onPressed: _handleManualCalibration,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          if (_isManualCalibrating)
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: IosCard(
                padding: const EdgeInsets.all(16),
                borderColor: p.accentPrimary,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: p.accentPrimary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Calibrating Baseline ($_calibrationFrameCount/$_requiredCalibrationFrames)',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: _requiredCalibrationFrames > 0
                            ? (_calibrationFrameCount / _requiredCalibrationFrames).clamp(0.0, 1.0)
                            : 0.0,
                        minHeight: 5,
                        backgroundColor: p.bgSubtle,
                        color: p.accentPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _calibrationMessage,
                      style: TextStyle(color: p.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),

          // Live Sensor & Vision Telemetry HUD (Foundry Expert Card)
          Positioned(
            bottom: 16,
            left: 16,
            right: 16,
            child: IosCard(
              padding: const EdgeInsets.all(16),
              borderColor: statusColor.withValues(alpha: 0.35),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      IosIconBadge(
                        icon: Icons.sensors_rounded,
                        color: p.accentPrimary,
                        size: 32,
                        iconSize: 17,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Live Sensor & Vision Telemetry',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'Sensitivity: ${_sensitivity.toUpperCase()}',
                              style: TextStyle(
                                color: p.textMuted,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IosSoftPill(text: statusText, color: statusColor),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Row 1: Posture Score, Head Pitch, Neck Roll
                  Row(
                    children: [
                      Expanded(
                        child: _buildTelemetryMetricBox(
                          label: 'SCORE',
                          value: '$_postureScore%',
                          valueColor: statusColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildTelemetryMetricBox(
                          label: 'HEAD PITCH',
                          value: '${_pitchAngle.toStringAsFixed(1)}°',
                          valueColor: p.info,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildTelemetryMetricBox(
                          label: 'NECK ROLL',
                          value: '${_tiltAngle.toStringAsFixed(1)}°',
                          valueColor: p.warning,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Row 2: Eye Distance, Phone Tilt (IMU), Orientation
                  Row(
                    children: [
                      Expanded(
                        child: _buildTelemetryMetricBox(
                          label: 'DISTANCE (${_distanceRatio.toStringAsFixed(2)}x)',
                          value: distanceLabel,
                          valueColor: distanceColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildTelemetryMetricBox(
                          label: 'PHONE TILT',
                          value: '${_phoneTiltDeg.toStringAsFixed(0)}°',
                          valueColor: p.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildTelemetryMetricBox(
                          label: 'IMU POSTURE',
                          value: orientationLabel,
                          valueColor: orientationColor,
                        ),
                      ),
                    ],
                  ),

                  if (_isCalibrated && !_isManualCalibrating) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: p.accentPrimary,
                          foregroundColor: p.accentOnPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text(
                          'Re-Calibrate Posture Baseline',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                        onPressed: _handleManualCalibration,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetryMetricBox({
    required String label,
    required String value,
    required Color valueColor,
  }) {
    final p = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: p.bgSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: p.textMuted,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                color: valueColor,
                fontWeight: FontWeight.w800,
                fontSize: 14,
                fontFeatures: AppTheme.tabularFigures,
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
  final bool isDark;
  final Color accentColor;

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
    required this.isDark,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Color idleColor = isDark ? Colors.white24 : const Color(0xFF64748B).withValues(alpha: 0.35);
    final Color statusColor = (postureWarning || distanceWarning)
        ? const Color(0xFFF59E0B)
        : (hasFace ? accentColor : idleColor);

    final Paint borderPaint = Paint()
      ..color = statusColor.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;

    final Paint fillPaint = Paint()
      ..color = statusColor.withValues(alpha: 0.08)
      ..style = PaintingStyle.fill;

    if (hasFace && faceWidth > 0 && faceHeight > 0) {
      final double rectWidth = (faceWidth * size.width).clamp(110.0, size.width * 0.75);
      final double rectHeight = (faceHeight * size.height).clamp(130.0, size.height * 0.65);

      final double mirroredLeftNorm = (1.0 - faceLeft - faceWidth).clamp(0.05, 0.85);
      final double topNorm = faceTop.clamp(0.08, 0.55);

      final double rectLeft = (mirroredLeftNorm * size.width).clamp(16.0, size.width - rectWidth - 16.0);
      final double rectTop = (topNorm * size.height).clamp(24.0, size.height - rectHeight - 210.0);

      final Rect faceRect = Rect.fromLTWH(rectLeft, rectTop, rectWidth, rectHeight);
      final RRect rrect = RRect.fromRectAndRadius(faceRect, const Radius.circular(20));

      canvas.drawRRect(rrect, fillPaint);
      canvas.drawRRect(rrect, borderPaint);

      const double cornerLen = 24.0;
      final Paint cornerPaint = Paint()
        ..color = statusColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(Offset(rectLeft, rectTop), Offset(rectLeft + cornerLen, rectTop), cornerPaint);
      canvas.drawLine(Offset(rectLeft, rectTop), Offset(rectLeft, rectTop + cornerLen), cornerPaint);

      canvas.drawLine(Offset(rectLeft + rectWidth, rectTop), Offset(rectLeft + rectWidth - cornerLen, rectTop), cornerPaint);
      canvas.drawLine(Offset(rectLeft + rectWidth, rectTop), Offset(rectLeft + rectWidth, rectTop + cornerLen), cornerPaint);

      canvas.drawLine(Offset(rectLeft, rectTop + rectHeight), Offset(rectLeft + cornerLen, rectTop + rectHeight), cornerPaint);
      canvas.drawLine(Offset(rectLeft, rectTop + rectHeight), Offset(rectLeft, rectTop + rectHeight - cornerLen), cornerPaint);

      canvas.drawLine(Offset(rectLeft + rectWidth, rectTop + rectHeight), Offset(rectLeft + rectWidth - cornerLen, rectTop + rectHeight), cornerPaint);
      canvas.drawLine(Offset(rectLeft + rectWidth, rectTop + rectHeight), Offset(rectLeft + rectWidth, rectTop + rectHeight - cornerLen), cornerPaint);

      final Offset center = faceRect.center;
      canvas.drawCircle(center, 7, Paint()..color = statusColor);
      canvas.drawCircle(
        center,
        14,
        Paint()
          ..color = statusColor.withValues(alpha: 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );

      const double barLen = 60.0;
      final double rollRad = (headRoll * math.pi / 180.0);
      final Offset p1 = Offset(center.dx - barLen * 0.5 * math.cos(rollRad), center.dy - barLen * 0.5 * math.sin(rollRad));
      final Offset p2 = Offset(center.dx + barLen * 0.5 * math.cos(rollRad), center.dy + barLen * 0.5 * math.sin(rollRad));
      canvas.drawLine(p1, p2, Paint()..color = accentColor..strokeWidth = 3.0);
    } else {
      final Offset center = Offset(size.width / 2, size.height / 2 - 80);
      canvas.drawCircle(
        center,
        75,
        Paint()
          ..color = idleColor.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      canvas.drawCircle(center, 6, Paint()..color = idleColor);
    }
  }

  @override
  bool shouldRepaint(covariant PostureLandmarkPainter oldDelegate) => true;
}

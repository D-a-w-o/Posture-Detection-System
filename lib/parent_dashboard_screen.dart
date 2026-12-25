import 'dart:async';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:permission_handler/permission_handler.dart';
import 'app_theme.dart';
import 'storage_service.dart';
import 'biometric_service.dart';
import 'analytics_service.dart';
import 'settings_screen.dart';
import 'overlay_service.dart';
import 'app_blocker_service.dart';

class ParentDashboardScreen extends StatefulWidget {
  final bool isPreAuthenticated;

  const ParentDashboardScreen({super.key, this.isPreAuthenticated = false});

  @override
  State<ParentDashboardScreen> createState() => _ParentDashboardScreenState();
}

class _ParentDashboardScreenState extends State<ParentDashboardScreen> with WidgetsBindingObserver {
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _customLimitController = TextEditingController();
  final TextEditingController _customSessionController = TextEditingController();
  Timer? _liveRefreshTimer;

  bool _isUnlocked = false;
  int _activeTab = 0; // 0 = Timers, 1 = Schedules & Apps, 2 = Analytics & Setup

  int _dailyLimitMinutes = 120;
  int _todayChildUsedSeconds = 0;
  int _childSessionEndEpochMs = 0;
  int? _selectedSessionPresetMins;
  bool _allowedWindowEnabled = false;
  int _allowedStartTotalMins = 8 * 60;
  int _allowedEndTotalMins = 20 * 60;
  bool _bedtimeEnabled = false;
  int _bedtimeStartTotalMins = 21 * 60;
  int _bedtimeEndTotalMins = 7 * 60;

  int _todaySittingMins = 0;
  List<Map<String, dynamic>> _manageableApps = [];
  Set<String> _blockedPackages = {};
  Map<String, dynamic> _scoresHistory = {};
  Map<String, int> _violationBreakdown = {
    'tooCloseCount': 0,
    'tooFarCount': 0,
    'slouchCount': 0,
    'neckTiltCount': 0,
    'lyingDownCount': 0,
  };

  bool _overlayPermissionGranted = false;
  bool _accessibilityPermissionGranted = false;
  bool _cameraPermissionGranted = false;
  bool _notificationPermissionGranted = false;
  bool _isAutoGranting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isUnlocked = widget.isPreAuthenticated;
    if (_isUnlocked) {
      AppBlockerService.setParentAuthenticatedSession(true);
    } else {
      _checkBiometricsAutoUnlock();
    }
    _loadSettings();
    _checkPermissionsStatus();
    _liveRefreshTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isUnlocked) {
        _refreshLiveUsageAndSession();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _liveRefreshTimer?.cancel();
    AppBlockerService.setParentAuthenticatedSession(false);
    _pinController.dispose();
    _customLimitController.dispose();
    _customSessionController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPermissionsStatus();
      _loadSettings();
    }
  }

  Future<void> _refreshLiveUsageAndSession() async {
    final usedSecs = await AppBlockerService.getTodayUsedSeconds();
    final sessionEndMs = await AppBlockerService.getChildSessionEndEpochMs();
    if (!mounted) return;
    setState(() {
      _todayChildUsedSeconds = usedSecs;
      _childSessionEndEpochMs = sessionEndMs;
      if (sessionEndMs <= 0) {
        _selectedSessionPresetMins = 0;
      }
    });
  }

  Future<void> _checkPermissionsStatus() async {
    final overlay = await OverlayService.isPermissionGranted();
    final accessibility = await AppBlockerService.checkAccessibilityPermission();
    final camera = await Permission.camera.isGranted;
    final notification = await Permission.notification.isGranted;

    if (mounted) {
      setState(() {
        _overlayPermissionGranted = overlay;
        _accessibilityPermissionGranted = accessibility;
        _cameraPermissionGranted = camera;
        _notificationPermissionGranted = notification;
      });
    }
  }

  Future<void> _grantAllPermissionsWizard() async {
    setState(() => _isAutoGranting = true);
    try {
      await [Permission.camera, Permission.notification].request();
      if (!_overlayPermissionGranted) {
        await OverlayService.requestPermission();
      }
      await _checkPermissionsStatus();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Runtime permissions requested. Enable Accessibility if still inactive.'),
            backgroundColor: Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      debugPrint("Error in auto grant permissions: $e");
    } finally {
      if (mounted) setState(() => _isAutoGranting = false);
    }
  }

  Future<void> _checkBiometricsAutoUnlock() async {
    final bool authSuccess = await BiometricService.authenticateParent();
    if (authSuccess && mounted) {
      await AppBlockerService.setParentAuthenticatedSession(true);
      if (!mounted) return;
      setState(() => _isUnlocked = true);
    }
  }

  Future<void> _loadSettings() async {
    final limit = await StorageService.getDailyLimitMinutes();
    final usedSecs = await AppBlockerService.getTodayUsedSeconds();
    final sessionEndMs = await AppBlockerService.getChildSessionEndEpochMs();
    final allowedEnabled = await StorageService.getAllowedWindowEnabled();
    final startMins = await StorageService.getAllowedStartTotalMins();
    final endMins = await StorageService.getAllowedEndTotalMins();
    final bedtimeEnabled = await StorageService.getBedtimeEnabled();
    final bStartMins = await StorageService.getBedtimeStartTotalMins();
    final bEndMins = await StorageService.getBedtimeEndTotalMins();

    final sitting = await AnalyticsService.getTodaySittingTime();
    final scores = await AnalyticsService.getDailyScores();
    final breakdown = await AnalyticsService.getTodayViolationBreakdown();
    final manageableApps = await AppBlockerService.getManageableApps();
    final blockedList = await AppBlockerService.getBlockedPackageNames();

    if (!mounted) return;
    setState(() {
      _dailyLimitMinutes = limit;
      _customLimitController.text = limit.toString();
      _todayChildUsedSeconds = usedSecs;
      _childSessionEndEpochMs = sessionEndMs;
      if (sessionEndMs <= 0) {
        _selectedSessionPresetMins = 0;
      }
      _allowedWindowEnabled = allowedEnabled;
      _allowedStartTotalMins = startMins;
      _allowedEndTotalMins = endMins;
      _bedtimeEnabled = bedtimeEnabled;
      _bedtimeStartTotalMins = bStartMins;
      _bedtimeEndTotalMins = bEndMins;
      _todaySittingMins = sitting;
      _manageableApps = manageableApps;
      _blockedPackages = blockedList.toSet();
      _scoresHistory = scores;
      _violationBreakdown = breakdown;
    });
  }

  Future<void> _verifyPin() async {
    final int cooldownSecs = await StorageService.getLockoutRemainingSeconds();
    if (cooldownSecs > 0) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Too many wrong attempts. Try again in $cooldownSecs seconds.'),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
      return;
    }

    final bool valid = await StorageService.verifyPin(_pinController.text);
    if (valid && mounted) {
      await AppBlockerService.setParentAuthenticatedSession(true);
      if (!mounted) return;
      setState(() => _isUnlocked = true);
    } else if (mounted) {
      final int newCooldown = await StorageService.getLockoutRemainingSeconds();
      if (!mounted) return;
      final String msg = newCooldown > 0
          ? 'Too many failed attempts. Locked out for $newCooldown seconds.'
          : 'Incorrect Parent PIN. Access Denied.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: const Color(0xFFEF4444)),
      );
    }
  }

  int get _grantedPermissionsCount => [
        _cameraPermissionGranted,
        _notificationPermissionGranted,
        _overlayPermissionGranted,
        _accessibilityPermissionGranted,
      ].where((e) => e).length;

  int get _totalViolations =>
      (_violationBreakdown['tooCloseCount'] ?? 0) +
      (_violationBreakdown['tooFarCount'] ?? 0) +
      (_violationBreakdown['slouchCount'] ?? 0) +
      (_violationBreakdown['neckTiltCount'] ?? 0) +
      (_violationBreakdown['lyingDownCount'] ?? 0);

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);

    return Scaffold(
      backgroundColor: p.bgCanvas,
      appBar: IosGlassAppBar(
        title: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: p.accentSoft,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(Icons.admin_panel_settings_rounded, color: p.accentPrimary, size: 17),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text('Parent Control', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          const ThemeToggleButton(),
          if (_isUnlocked)
            IconButton(
              icon: Icon(Icons.settings_rounded, color: p.accentPrimary, size: 22),
              tooltip: 'Safeguard Settings',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                );
              },
            ),
        ],
      ),
      body: SafeArea(
        child: !_isUnlocked ? _buildPinVerificationLock() : _buildDashboardBody(),
      ),
    );
  }

  Widget _buildPinVerificationLock() {
    final p = AppPalette.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: IosCard(
            padding: const EdgeInsets.all(26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IosIconBadge(
                  icon: Icons.shield_outlined,
                  color: p.accentPrimary,
                  size: 58,
                  iconSize: 30,
                ),
                const SizedBox(height: 18),
                Text(
                  'Parent Gateway Lock',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: p.textPrimary),
                ),
                const SizedBox(height: 6),
                Text(
                  'Verify fingerprint or enter your 4-digit PIN to manage limits, schedules, and permissions.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.textSecondary, fontSize: 12.5, height: 1.4),
                ),
                const SizedBox(height: 22),
                TextField(
                  controller: _pinController,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  maxLength: 4,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 22,
                    letterSpacing: 8,
                    fontWeight: FontWeight.w800,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: p.bgSubtle,
                    hintText: '••••',
                    hintStyle: TextStyle(color: p.textMuted, letterSpacing: 4, fontSize: 16),
                    contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radiusInput),
                      borderSide: BorderSide(color: p.borderSubtle),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radiusInput),
                      borderSide: BorderSide(color: p.borderSubtle),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radiusInput),
                      borderSide: BorderSide(color: p.accentPrimary, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: p.accentPrimary,
                      foregroundColor: p.accentOnPrimary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.lock_open_rounded, size: 19),
                    label: const Text('Verify PIN', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                    onPressed: _verifyPin,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: OutlinedButton.icon(
                    onPressed: _checkBiometricsAutoUnlock,
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: p.borderSubtle),
                      foregroundColor: p.textPrimary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: Icon(Icons.fingerprint_rounded, color: p.accentPrimary, size: 20),
                    label: const Text('Scan Fingerprint / Face ID', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardBody() {
    final p = AppPalette.of(context);
    final int usedMins = _todayChildUsedSeconds ~/ 60;
    final int remSecs = _todayChildUsedSeconds % 60;
    final double usageRatio = _dailyLimitMinutes > 0
        ? (_todayChildUsedSeconds / (_dailyLimitMinutes * 60)).clamp(0.0, 1.0)
        : 0.0;
    final Color usageColor = usageRatio >= 1.0
        ? p.danger
        : (usageRatio >= 0.8 ? p.warning : p.success);
    final int remainingSession = StorageService.getRemainingSessionSeconds(_childSessionEndEpochMs);
    final String sessionDisplay = remainingSession > 0
        ? StorageService.formatCountdownMmSs(remainingSession)
        : (remainingSession == 0 ? "Time's Up" : 'Off');

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Executive Hero Summary Card (Foundry Expert Pattern)
          IosHeroCard(
            glowColor: p.accentPrimary,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IosSoftPill(
                      text: _grantedPermissionsCount == 4
                          ? '4/4 PERMISSIONS ACTIVE'
                          : '$_grantedPermissionsCount/4 SETUP NEEDED',
                      icon: _grantedPermissionsCount == 4
                          ? Icons.verified_user_rounded
                          : Icons.warning_amber_rounded,
                      color: _grantedPermissionsCount == 4 ? p.success : p.warning,
                    ),
                    const Spacer(),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        _loadSettings();
                        _checkPermissionsStatus();
                      },
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: p.bgSubtle,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.refresh_rounded, size: 17, color: p.textSecondary),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  "TODAY'S CHILD SCREEN TIME",
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '${usedMins}m',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.8,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '/ ${_dailyLimitMinutes}m  (${remSecs.toString().padLeft(2, '0')}s)',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: usageRatio,
                    minHeight: 6,
                    backgroundColor: p.bgSubtle,
                    color: usageColor,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Divider(height: 1, color: p.borderSubtle),
                ),
                Row(
                  children: [
                    Expanded(
                      child: _buildHeroSubMetric(
                        label: 'SESSION TIMER',
                        value: sessionDisplay,
                        color: remainingSession == 0
                            ? p.danger
                            : (remainingSession > 0 ? p.accentPrimary : p.textPrimary),
                      ),
                    ),
                    Expanded(
                      child: _buildHeroSubMetric(
                        label: 'MANAGED APPS',
                        value: '${_blockedPackages.length} Apps',
                        color: p.info,
                      ),
                    ),
                    Expanded(
                      child: _buildHeroSubMetric(
                        label: 'POSTURE ALERTS',
                        value: '$_totalViolations',
                        color: _totalViolations > 0 ? p.warning : p.success,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 3-Tab Segmented Navigation (Eliminates Long Cluttered Scrolling)
          IosSegmentedControl<int>(
            values: const [0, 1, 2],
            selected: _activeTab,
            labelBuilder: (tab) {
              switch (tab) {
                case 0:
                  return 'Timers';
                case 1:
                  return 'Schedules';
                default:
                  return 'Analytics';
              }
            },
            onChanged: (tab) => setState(() => _activeTab = tab),
          ),
          const SizedBox(height: 18),

          if (_activeTab == 0) ...[
            _buildScreenTimeLimitCard(),
            const SizedBox(height: 18),
            _buildChildSessionTimerCard(),
          ] else if (_activeTab == 1) ...[
            _buildBedtimeScheduleCard(),
            const SizedBox(height: 18),
            _buildManagedAppsCard(),
          ] else ...[
            _buildSystemPermissionsCard(),
            const SizedBox(height: 18),
            _buildPostureAnalyticsCard(),
          ],
        ],
      ),
    );
  }

  Widget _buildHeroSubMetric({
    required String label,
    required String value,
    required Color color,
  }) {
    final p = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: p.textMuted,
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 14,
            fontWeight: FontWeight.w800,
            fontFeatures: AppTheme.tabularFigures,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Future<void> _confirmAndResetTodayUsage() async {
    final p = AppPalette.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: p.bgSurfaceElevated,
          title: Row(
            children: [
              IosIconBadge(icon: Icons.restart_alt_rounded, color: p.info, size: 36, iconSize: 18),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  "Reset Today's Usage?",
                  style: TextStyle(color: p.textPrimary, fontSize: 16.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: Text(
            "This resets today's active child screen-time counter to 0m and immediately clears any active daily-limit lock.",
            style: TextStyle(color: p.textSecondary, fontSize: 13, height: 1.4),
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
              child: const Text('Reset Usage', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;
    await AppBlockerService.resetTodayUsage();
    if (!mounted) return;
    setState(() => _todayChildUsedSeconds = 0);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Today's child screen-time usage reset to 0m."),
        backgroundColor: Color(0xFF10B981),
      ),
    );
  }

  Future<void> _applyChildSessionTimer(int durationMinutes) async {
    final int endEpochMs = await AppBlockerService.setChildSessionTimer(durationMinutes);
    if (!mounted) return;
    setState(() {
      _childSessionEndEpochMs = endEpochMs;
      _selectedSessionPresetMins = durationMinutes;
      if (durationMinutes > 0) {
        _customSessionController.text = durationMinutes.toString();
      } else {
        _customSessionController.clear();
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          durationMinutes > 0
              ? 'Child Session Countdown started: $durationMinutes min${durationMinutes == 1 ? "" : "s"}'
              : 'Child Session Countdown turned OFF',
        ),
        backgroundColor: const Color(0xFF10B981),
      ),
    );
  }

  Widget _buildScreenTimeLimitCard() {
    final p = AppPalette.of(context);
    final int usedMins = _todayChildUsedSeconds ~/ 60;
    final int remSecs = _todayChildUsedSeconds % 60;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IosSectionLabel('Daily Screen-Time Limit'),
        IosCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IosIconBadge(icon: Icons.timer_outlined, color: p.warning),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Today's Used Time: ${usedMins}m / ${_dailyLimitMinutes}m",
                          style: TextStyle(
                            color: p.textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Wall-clock active time: ${usedMins}m ${remSecs.toString().padLeft(2, '0')}s',
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 11.5,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: IosPressable(
                  onTap: _confirmAndResetTodayUsage,
                  child: IosSoftPill(
                    text: "Reset Today's Usage",
                    icon: Icons.restart_alt_rounded,
                    color: p.info,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Divider(height: 1, color: p.borderSubtle),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customLimitController,
                      keyboardType: TextInputType.number,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Daily Limit (Minutes)',
                        labelStyle: TextStyle(color: p.textMuted, fontSize: 12),
                        suffixText: 'mins',
                        suffixStyle: TextStyle(color: p.accentPrimary, fontWeight: FontWeight.w800),
                        filled: true,
                        fillColor: p.bgSubtle,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: p.accentPrimary,
                      foregroundColor: p.accentOnPrimary,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () async {
                      final int? parsed = int.tryParse(_customLimitController.text.trim());
                      if (parsed != null && parsed > 0) {
                        setState(() => _dailyLimitMinutes = parsed);
                        await AppBlockerService.syncDailyLimitMinutes(parsed);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Saved daily screen limit: $parsed mins'),
                            backgroundColor: const Color(0xFF10B981),
                          ),
                        );
                      }
                    },
                    child: const Text('Save', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: [15, 30, 45, 60, 90, 120, 180].map((mins) {
                    final bool selected = _dailyLimitMinutes == mins;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('${mins}m'),
                        selected: selected,
                        selectedColor: p.accentPrimary,
                        backgroundColor: p.bgSubtle,
                        side: BorderSide(color: selected ? p.accentPrimary : p.borderSubtle),
                        labelStyle: TextStyle(
                          color: selected ? p.accentOnPrimary : p.textSecondary,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                        onSelected: (isSelected) async {
                          if (isSelected) {
                            setState(() {
                              _dailyLimitMinutes = mins;
                              _customLimitController.text = mins.toString();
                            });
                            await AppBlockerService.syncDailyLimitMinutes(mins);
                          }
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildChildSessionTimerCard() {
    final p = AppPalette.of(context);
    final int remainingSecs = StorageService.getRemainingSessionSeconds(_childSessionEndEpochMs);
    final bool isTimerActive = remainingSecs > 0;
    final bool isTimerExpired = remainingSecs == 0;
    final String statusText = isTimerActive
        ? '${StorageService.formatCountdownMmSs(remainingSecs)} left'
        : (isTimerExpired ? "TIME'S UP" : 'OFF');
    final Color statusColor = isTimerExpired
        ? p.danger
        : (isTimerActive ? p.accentPrimary : p.textMuted);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IosSectionLabel('Child Session Countdown'),
        IosCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IosIconBadge(icon: Icons.hourglass_bottom_rounded, color: p.accentPrimary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Session Countdown Timer',
                          style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Locks Kids Zone & YouTube Kids behind Parent PIN at 00:00.',
                          style: TextStyle(color: p.textMuted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IosSoftPill(text: statusText, color: statusColor, tabular: true),
                ],
              ),
              const SizedBox(height: 14),
              IosSegmentedControl<int>(
                values: const [0, 5, 15, 30, 60],
                selected: _childSessionEndEpochMs <= 0 ? 0 : (_selectedSessionPresetMins ?? -1),
                labelBuilder: (m) => m == 0 ? 'Off' : '${m}m',
                onChanged: _applyChildSessionTimer,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customSessionController,
                      keyboardType: TextInputType.number,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Custom Minutes',
                        hintText: 'e.g. 1, 10, 20',
                        hintStyle: TextStyle(color: p.textMuted, fontSize: 12),
                        labelStyle: TextStyle(color: p.textMuted, fontSize: 12),
                        suffixText: 'mins',
                        suffixStyle: TextStyle(color: p.accentPrimary, fontWeight: FontWeight.w800),
                        filled: true,
                        fillColor: p.bgSubtle,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: p.accentPrimary,
                      foregroundColor: p.accentOnPrimary,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      final int? parsed = int.tryParse(_customSessionController.text.trim());
                      if (parsed != null && parsed > 0) {
                        _applyChildSessionTimer(parsed);
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Enter a valid positive number of minutes.'),
                            backgroundColor: Color(0xFFEF4444),
                          ),
                        );
                      }
                    },
                    child: const Text('Start', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBedtimeScheduleCard() {
    final p = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IosSectionLabel('Bedtime & Allowed Hours'),
        IosCard(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    const IosIconBadge(icon: Icons.nightlight_round, color: Color(0xFF8B5CF6)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Bedtime Lockout',
                            style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800, fontSize: 14),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${StorageService.formatTotalMinutes(_bedtimeStartTotalMins)} – ${StorageService.formatTotalMinutes(_bedtimeEndTotalMins)}',
                            style: TextStyle(
                              color: _bedtimeEnabled ? p.accentPrimary : p.textMuted,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: _bedtimeEnabled,
                      activeTrackColor: p.accentPrimary,
                      activeThumbColor: Colors.white,
                      onChanged: (val) async {
                        setState(() => _bedtimeEnabled = val);
                        await StorageService.setBedtimeScheduleMins(
                          _bedtimeStartTotalMins,
                          _bedtimeEndTotalMins,
                          enabled: val,
                        );
                      },
                    ),
                    const SizedBox(width: 6),
                    IosPressable(
                      onTap: _pickBedtimeSchedule,
                      child: IosSoftPill(text: 'Set', color: p.accentPrimary),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, indent: 68, color: p.borderSubtle),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    IosIconBadge(icon: Icons.schedule_rounded, color: p.success),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Allowed Screen Window',
                            style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800, fontSize: 14),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${StorageService.formatTotalMinutes(_allowedStartTotalMins)} – ${StorageService.formatTotalMinutes(_allowedEndTotalMins)}',
                            style: TextStyle(
                              color: _allowedWindowEnabled ? p.success : p.textMuted,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: _allowedWindowEnabled,
                      activeTrackColor: p.accentPrimary,
                      activeThumbColor: Colors.white,
                      onChanged: (val) async {
                        setState(() => _allowedWindowEnabled = val);
                        await StorageService.setAllowedTimeWindowMins(
                          _allowedStartTotalMins,
                          _allowedEndTotalMins,
                          enabled: val,
                        );
                      },
                    ),
                    const SizedBox(width: 6),
                    IosPressable(
                      onTap: _pickAllowedWindowSchedule,
                      child: IosSoftPill(text: 'Set', color: p.success),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openBlockedAppsSheet() async {
    final apps = _manageableApps.isNotEmpty
        ? _manageableApps
        : await AppBlockerService.getManageableApps();
    if (!mounted) return;
    final p = AppPalette.of(context);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.bgSurfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusSheet)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return DraggableScrollableSheet(
              initialChildSize: 0.72,
              minChildSize: 0.45,
              maxChildSize: 0.9,
              expand: false,
              builder: (_, scrollController) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                            color: p.textMuted.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          IosIconBadge(icon: Icons.apps_rounded, color: p.info, size: 38, iconSize: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Managed / Blocked Apps',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IosSoftPill(text: '${_blockedPackages.length} Active', color: p.info),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Selected apps count toward daily screen time and lock during Bedtime or Outside Allowed Hours.',
                        style: TextStyle(color: p.textMuted, fontSize: 12, height: 1.35),
                      ),
                      const SizedBox(height: 12),
                      Divider(height: 1, color: p.borderSubtle),
                      Expanded(
                        child: ListView.separated(
                          controller: scrollController,
                          itemCount: apps.length,
                          separatorBuilder: (_, __) => Divider(color: p.borderSubtle, height: 1),
                          itemBuilder: (_, index) {
                            final app = apps[index];
                            final String name = (app['name'] ?? '').toString();
                            final String pkg = (app['package'] ?? '').toString();
                            final String category = (app['category'] ?? 'App').toString();
                            final bool installed = app['installed'] == true;
                            final bool isBlocked = _blockedPackages.contains(pkg);

                            return SwitchListTile.adaptive(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                              activeTrackColor: p.accentPrimary,
                              activeThumbColor: Colors.white,
                              title: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      name,
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (installed) ...[
                                    const SizedBox(width: 8),
                                    IosSoftPill(text: 'Installed', color: p.success),
                                  ],
                                ],
                              ),
                              subtitle: Text(
                                '$category • $pkg',
                                style: TextStyle(color: p.textMuted, fontSize: 11),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              value: isBlocked,
                              onChanged: (val) async {
                                await AppBlockerService.toggleAppBlock(pkg, val);
                                setSheetState(() {
                                  if (val) {
                                    _blockedPackages.add(pkg);
                                  } else {
                                    _blockedPackages.remove(pkg);
                                  }
                                });
                                if (mounted) setState(() {});
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildManagedAppsCard() {
    final p = AppPalette.of(context);
    final List<String> previewNames = _manageableApps
        .where((a) => _blockedPackages.contains(a['package']))
        .map((a) => (a['name'] ?? '').toString())
        .where((n) => n.isNotEmpty)
        .take(5)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IosSectionLabel('Managed / Blocked Apps'),
        IosCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IosIconBadge(icon: Icons.apps_rounded, color: p.info),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Restricted App List',
                          style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Monitored for daily limits, bedtime & allowed hours',
                          style: TextStyle(color: p.textMuted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IosSoftPill(text: '${_blockedPackages.length} Active', color: p.info),
                ],
              ),
              if (previewNames.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: previewNames
                      .map(
                        (name) => Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: p.bgSubtle,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: p.borderSubtle),
                          ),
                          child: Text(
                            name,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: p.accentPrimary,
                    foregroundColor: p.accentOnPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _openBlockedAppsSheet,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Manage Blocked Apps', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSystemPermissionsCard() {
    final p = AppPalette.of(context);
    final int grantedCount = _grantedPermissionsCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IosSectionLabel('Background Permissions'),
        IosCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IosIconBadge(
                    icon: Icons.verified_user_rounded,
                    color: grantedCount == 4 ? p.success : p.warning,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'System Safeguards',
                          style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Required for background posture & app containment',
                          style: TextStyle(color: p.textMuted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IosSoftPill(
                    text: '$grantedCount/4',
                    color: grantedCount == 4 ? p.success : p.warning,
                    tabular: true,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: p.accentPrimary,
                    foregroundColor: p.accentOnPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: _isAutoGranting
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: p.accentOnPrimary),
                        )
                      : const Icon(Icons.bolt_rounded, size: 19),
                  label: Text(
                    _isAutoGranting ? 'Requesting Permissions...' : 'Auto-Grant Essential Permissions',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                  onPressed: _isAutoGranting ? null : _grantAllPermissionsWizard,
                ),
              ),
              const SizedBox(height: 14),
              _buildPermissionTile(
                title: '1. Camera & AI Vision',
                subtitle: 'On-device posture & eye distance tracking',
                isGranted: _cameraPermissionGranted,
                onTap: () async {
                  final status = await Permission.camera.request();
                  if (status.isPermanentlyDenied) await openAppSettings();
                  await _checkPermissionsStatus();
                },
              ),
              const SizedBox(height: 8),
              _buildPermissionTile(
                title: '2. System Notifications',
                subtitle: 'Foreground service status & break alerts',
                isGranted: _notificationPermissionGranted,
                onTap: () async {
                  final status = await Permission.notification.request();
                  if (status.isPermanentlyDenied) await openAppSettings();
                  await _checkPermissionsStatus();
                },
              ),
              const SizedBox(height: 8),
              _buildPermissionTile(
                title: '3. Display Over Other Apps',
                subtitle: 'Full-screen posture, schedule & PIN overlays',
                isGranted: _overlayPermissionGranted,
                onTap: () async {
                  await OverlayService.requestPermission();
                  await _checkPermissionsStatus();
                },
              ),
              const SizedBox(height: 8),
              _buildPermissionTile(
                title: '4. Accessibility Service',
                subtitle: 'App containment & wall-clock screen timer',
                isGranted: _accessibilityPermissionGranted,
                onTap: () async {
                  await AppBlockerService.requestAccessibilityPermission();
                  await _checkPermissionsStatus();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPermissionTile({
    required String title,
    required String subtitle,
    required bool isGranted,
    required VoidCallback onTap,
  }) {
    final p = AppPalette.of(context);
    final Color statusColor = isGranted ? p.success : p.danger;
    return IosPressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: p.bgSubtle,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: statusColor.withValues(alpha: 0.30)),
        ),
        child: Row(
          children: [
            Icon(
              isGranted ? Icons.check_circle_rounded : Icons.error_outline_rounded,
              color: statusColor,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800, fontSize: 13),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(color: p.textMuted, fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            IosSoftPill(text: isGranted ? 'ACTIVE' : 'ENABLE', color: statusColor),
          ],
        ),
      ),
    );
  }

  Widget _buildPostureAnalyticsCard() {
    final p = AppPalette.of(context);
    final int tooClose = _violationBreakdown['tooCloseCount'] ?? 0;
    final int tooFar = _violationBreakdown['tooFarCount'] ?? 0;
    final int slouch = _violationBreakdown['slouchCount'] ?? 0;
    final int neckTilt = _violationBreakdown['neckTiltCount'] ?? 0;
    final int lyingDown = _violationBreakdown['lyingDownCount'] ?? 0;
    final int totalViolations = _totalViolations;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IosSectionLabel('Posture Analytics'),
        IosCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: p.bgSubtle,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ACTIVE FACE TIME',
                            style: TextStyle(
                              color: p.textMuted,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$_todaySittingMins mins',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: p.success,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: p.bgSubtle,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ALLOWED HOURS',
                            style: TextStyle(
                              color: p.textMuted,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${StorageService.formatTotalMinutes(_allowedStartTotalMins)} – ${StorageService.formatTotalMinutes(_allowedEndTotalMins)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: p.textPrimary,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Icon(Icons.pie_chart_outline_rounded, color: p.accentPrimary, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Today's Violation Breakdown",
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: p.textPrimary),
                    ),
                  ),
                  IosSoftPill(text: '$totalViolations Alerts', color: p.warning, tabular: true),
                ],
              ),
              const SizedBox(height: 12),
              _buildViolationCategoryRow(
                icon: Icons.zoom_in_rounded,
                label: 'Screen Too Close',
                count: tooClose,
                total: totalViolations,
                color: p.warning,
              ),
              const SizedBox(height: 8),
              _buildViolationCategoryRow(
                icon: Icons.zoom_out_rounded,
                label: 'Screen Too Far',
                count: tooFar,
                total: totalViolations,
                color: p.info,
              ),
              const SizedBox(height: 8),
              _buildViolationCategoryRow(
                icon: Icons.accessibility_new_rounded,
                label: 'Slouching (Tech Neck)',
                count: slouch,
                total: totalViolations,
                color: p.danger,
              ),
              const SizedBox(height: 8),
              _buildViolationCategoryRow(
                icon: Icons.screen_rotation_rounded,
                label: 'Neck Tilted (Roll / Yaw)',
                count: neckTilt,
                total: totalViolations,
                color: const Color(0xFF8B5CF6),
              ),
              const SizedBox(height: 8),
              _buildViolationCategoryRow(
                icon: Icons.airline_seat_flat_rounded,
                label: 'Lying Down (IMU Gravity)',
                count: lyingDown,
                total: totalViolations,
                color: const Color(0xFFEC4899),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Icon(Icons.insights_rounded, color: p.success, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'Posture Score History',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: p.textPrimary),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_scoresHistory.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 26),
                  decoration: BoxDecoration(
                    color: p.bgSubtle,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.borderSubtle),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.insights_outlined, color: p.textMuted, size: 30),
                      const SizedBox(height: 8),
                      Text(
                        'No posture history recorded yet — start monitoring to see daily trends',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.textMuted, fontSize: 12, height: 1.4),
                      ),
                    ],
                  ),
                )
              else
                SizedBox(
                  height: 180,
                  child: LineChart(
                    LineChartData(
                      gridData: const FlGridData(show: true, drawVerticalLine: false),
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
                          color: p.accentPrimary,
                          barWidth: 3.5,
                          dotData: const FlDotData(show: true),
                          belowBarData: BarAreaData(
                            show: true,
                            color: p.accentPrimary.withValues(alpha: 0.14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildViolationCategoryRow({
    required IconData icon,
    required String label,
    required int count,
    required int total,
    required Color color,
  }) {
    final p = AppPalette.of(context);
    final double ratio = total > 0 ? (count / total).clamp(0.0, 1.0) : 0.0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.bgSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.borderSubtle),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: p.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w700),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IosSoftPill(text: '$count', color: color, tabular: true),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 5,
              backgroundColor: p.bgSurface,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  List<FlSpot> _generateSpots() {
    if (_scoresHistory.isEmpty) return const [];
    final List<FlSpot> spots = [];
    int index = 0;
    _scoresHistory.forEach((key, value) {
      spots.add(FlSpot(index.toDouble(), (value as num).toDouble()));
      index++;
    });
    return spots;
  }

  Future<void> _pickBedtimeSchedule() async {
    final TimeOfDay? start = await showTimePicker(
      context: context,
      helpText: 'SELECT BEDTIME START TIME',
      initialTime: TimeOfDay(
        hour: _bedtimeStartTotalMins ~/ 60,
        minute: _bedtimeStartTotalMins % 60,
      ),
    );
    if (start == null || !mounted) return;

    final TimeOfDay? end = await showTimePicker(
      context: context,
      helpText: 'SELECT BEDTIME END TIME',
      initialTime: TimeOfDay(
        hour: _bedtimeEndTotalMins ~/ 60,
        minute: _bedtimeEndTotalMins % 60,
      ),
    );
    if (end == null || !mounted) return;

    final int startMins = start.hour * 60 + start.minute;
    final int endMins = end.hour * 60 + end.minute;
    if (startMins == endMins) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bedtime start and end time cannot be identical.'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }

    setState(() {
      _bedtimeStartTotalMins = startMins;
      _bedtimeEndTotalMins = endMins;
      _bedtimeEnabled = true;
    });
    await StorageService.setBedtimeScheduleMins(startMins, endMins, enabled: true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Bedtime Lock saved: ${StorageService.formatTotalMinutes(startMins)} – ${StorageService.formatTotalMinutes(endMins)}',
        ),
        backgroundColor: const Color(0xFF10B981),
      ),
    );
  }

  Future<void> _pickAllowedWindowSchedule() async {
    final TimeOfDay? start = await showTimePicker(
      context: context,
      helpText: 'SELECT ALLOWED WINDOW START',
      initialTime: TimeOfDay(
        hour: _allowedStartTotalMins ~/ 60,
        minute: _allowedStartTotalMins % 60,
      ),
    );
    if (start == null || !mounted) return;

    final TimeOfDay? end = await showTimePicker(
      context: context,
      helpText: 'SELECT ALLOWED WINDOW END',
      initialTime: TimeOfDay(
        hour: _allowedEndTotalMins ~/ 60,
        minute: _allowedEndTotalMins % 60,
      ),
    );
    if (end == null || !mounted) return;

    final int startMins = start.hour * 60 + start.minute;
    final int endMins = end.hour * 60 + end.minute;
    if (startMins == endMins) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Allowed window start and end time cannot be identical.'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }

    setState(() {
      _allowedStartTotalMins = startMins;
      _allowedEndTotalMins = endMins;
      _allowedWindowEnabled = true;
    });
    await StorageService.setAllowedTimeWindowMins(startMins, endMins, enabled: true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Allowed Window saved: ${StorageService.formatTotalMinutes(startMins)} – ${StorageService.formatTotalMinutes(endMins)}',
        ),
        backgroundColor: const Color(0xFF10B981),
      ),
    );
  }
}

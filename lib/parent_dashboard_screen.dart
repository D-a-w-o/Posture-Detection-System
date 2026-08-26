import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:permission_handler/permission_handler.dart';
import 'storage_service.dart';
import 'biometric_service.dart';
import 'analytics_service.dart';
import 'settings_screen.dart';
import 'overlay_service.dart';
import 'app_blocker_service.dart';

class ParentDashboardScreen extends StatefulWidget {
  final bool isPreAuthenticated;

  const ParentDashboardScreen({super.key, this.isPreAuthenticated = true});

  @override
  State<ParentDashboardScreen> createState() => _ParentDashboardScreenState();
}

class _ParentDashboardScreenState extends State<ParentDashboardScreen> with WidgetsBindingObserver {
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _customLimitController = TextEditingController();

  bool _isUnlocked = true;

  int _dailyLimitMinutes = 120;
  int _allowedStartHour = 8;
  int _allowedEndHour = 20;
  int _bedtimeStartHour = 21;
  int _bedtimeEndHour = 7;

  int _todaySittingMins = 0;
  Map<String, dynamic> _scoresHistory = {};

  bool _overlayPermissionGranted = false;
  bool _usagePermissionGranted = false;
  bool _accessibilityPermissionGranted = false;
  bool _batteryOptimizationIgnored = false;
  bool _cameraPermissionGranted = false;
  bool _notificationPermissionGranted = false;

  bool _isAutoGranting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!widget.isPreAuthenticated) {
      _checkBiometricsAutoUnlock();
    } else {
      _isUnlocked = true;
    }
    _loadSettings();
    _checkPermissionsStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pinController.dispose();
    _customLimitController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPermissionsStatus();
    }
  }

  Future<void> _checkPermissionsStatus() async {
    final overlay = await OverlayService.isPermissionGranted();
    final usage = await AppBlockerService.checkUsagePermission();
    final accessibility = await AppBlockerService.checkAccessibilityPermission();
    final battery = await AppBlockerService.isBatteryOptimizationIgnored();
    final camera = await Permission.camera.isGranted;
    final notification = await Permission.notification.isGranted;

    if (mounted) {
      setState(() {
        _overlayPermissionGranted = overlay;
        _usagePermissionGranted = usage;
        _accessibilityPermissionGranted = accessibility;
        _batteryOptimizationIgnored = battery;
        _cameraPermissionGranted = camera;
        _notificationPermissionGranted = notification;
      });
    }
  }

  Future<void> _grantAllPermissionsWizard() async {
    setState(() => _isAutoGranting = true);

    try {
      // 1. Batch Request System Runtime Permissions (Camera & Notification)
      await [Permission.camera, Permission.notification].request();

      // 2. Request Display Over Other Apps
      if (!_overlayPermissionGranted) {
        await OverlayService.requestPermission();
      }

      // 3. Request Usage Stats Permission
      if (!_usagePermissionGranted) {
        await AppBlockerService.requestUsagePermission();
      }

      // 4. Request Battery Optimization Exemption
      if (!_batteryOptimizationIgnored) {
        await AppBlockerService.requestIgnoreBatteryOptimizations();
      }

      await _checkPermissionsStatus();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('⚡ Auto-Grant Permission Wizard Completed!'),
            backgroundColor: Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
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
      setState(() {
        _isUnlocked = true;
      });
    }
  }

  Future<void> _loadSettings() async {
    final limit = await StorageService.getDailyLimitMinutes();
    final startH = await StorageService.getAllowedStartHour();
    final endH = await StorageService.getAllowedEndHour();
    final bStart = await StorageService.getBedtimeStartHour();
    final bEnd = await StorageService.getBedtimeEndHour();

    final sitting = await AnalyticsService.getTodaySittingTime();
    final scores = await AnalyticsService.getDailyScores();

    if (!mounted) return;
    setState(() {
      _dailyLimitMinutes = limit;
      _customLimitController.text = limit.toString();
      _allowedStartHour = startH;
      _allowedEndHour = endH;
      _bedtimeStartHour = bStart;
      _bedtimeEndHour = bEnd;
      _todaySittingMins = sitting;
      _scoresHistory = scores;
    });
  }

  Future<void> _verifyPin() async {
    final bool valid = await StorageService.verifyPin(_pinController.text);
    if (valid && mounted) {
      setState(() {
        _isUnlocked = true;
      });
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Incorrect Parent PIN! Access Denied.'),
          backgroundColor: Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0F19),
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.admin_panel_settings_rounded, color: Color(0xFF6366F1), size: 24),
            SizedBox(width: 10),
            Text(
              'Parental Control Center',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF151D2A),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (_isUnlocked)
            IconButton(
              icon: const Icon(Icons.settings_suggest_rounded, color: Color(0xFF10B981)),
              tooltip: 'Settings',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const SettingsScreen()),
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
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: const Color(0xFF151D2A),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFF6366F1), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                blurRadius: 24,
                spreadRadius: 4,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.shield_outlined, color: Color(0xFF6366F1), size: 48),
              ),
              const SizedBox(height: 20),
              const Text(
                'Parent Gateway Lock',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white),
              ),
              const SizedBox(height: 8),
              const Text(
                'Verify fingerprint or enter 4-digit PIN to configure time limits, bedtime locks, & permissions.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _pinController,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                style: const TextStyle(color: Colors.white, fontSize: 22, letterSpacing: 8, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFF0B0F19),
                  hintText: '••••',
                  hintStyle: const TextStyle(color: Colors.white24, letterSpacing: 0, fontSize: 16),
                  contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: Color(0xFF263346)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: Color(0xFF6366F1), width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6366F1),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.lock_open_rounded, size: 20),
                  label: const Text('Verify PIN', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  onPressed: _verifyPin,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _checkBiometricsAutoUnlock,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF10B981)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
                icon: const Icon(Icons.fingerprint_rounded, color: Color(0xFF10B981)),
                label: const Text('Scan Fingerprint / Face ID', style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardBody() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSystemPermissionsCard(),
          const SizedBox(height: 18),
          _buildScreenTimeLimitCard(),
          const SizedBox(height: 18),
          _buildBedtimeScheduleCard(),
          const SizedBox(height: 18),
          _buildPostureAnalyticsCard(),
        ],
      ),
    );
  }

  Widget _buildSystemPermissionsCard() {
    final int grantedCount = [
      _cameraPermissionGranted,
      _notificationPermissionGranted,
      _overlayPermissionGranted,
      _usagePermissionGranted,
      _accessibilityPermissionGranted,
      _batteryOptimizationIgnored
    ].where((e) => e).length;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF151D2A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.4), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.verified_user_rounded, color: Color(0xFFF59E0B), size: 22),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Background Permissions & Safeguards',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: grantedCount == 6 ? const Color(0xFF10B981).withValues(alpha: 0.2) : const Color(0xFFF59E0B).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$grantedCount/6 Granted',
                  style: TextStyle(
                    color: grantedCount == 6 ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Grant these permissions to ensure PostureShield runs 24/7 over YouTube, Games, and Web Browsers.',
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 14),

          // ⚡ ONE-TAP AUTO GRANT ALL PERMISSIONS BUTTON
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6366F1),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                elevation: 2,
              ),
              icon: _isAutoGranting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.bolt_rounded, color: Color(0xFFF59E0B), size: 22),
              label: Text(
                _isAutoGranting ? 'Requesting Permissions...' : '⚡ Auto-Grant All Permissions (1-Tap)',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              onPressed: _isAutoGranting ? null : _grantAllPermissionsWizard,
            ),
          ),

          const SizedBox(height: 16),

          // Individual Permission Tiles (Fully Overflow-Free)
          _buildPermissionTile(
            title: '1. Camera & AI Vision Permission',
            subtitle: 'Continuous posture & eye distance tracking',
            isGranted: _cameraPermissionGranted,
            onTap: () async {
              await Permission.camera.request();
              await _checkPermissionsStatus();
            },
          ),
          const SizedBox(height: 8),

          _buildPermissionTile(
            title: '2. System Notifications',
            subtitle: 'Foreground alert & status bar protection',
            isGranted: _notificationPermissionGranted,
            onTap: () async {
              await Permission.notification.request();
              await _checkPermissionsStatus();
            },
          ),
          const SizedBox(height: 8),

          _buildPermissionTile(
            title: '3. Display Over Other Apps (Overlay)',
            subtitle: 'Required for lockout alerts over YouTube & Games',
            isGranted: _overlayPermissionGranted,
            onTap: () async {
              await OverlayService.requestPermission();
              await _checkPermissionsStatus();
            },
          ),
          const SizedBox(height: 8),

          _buildPermissionTile(
            title: '4. Android Usage Stats Access',
            subtitle: 'Daily screen time tracking & app restriction',
            isGranted: _usagePermissionGranted,
            onTap: () async {
              await AppBlockerService.requestUsagePermission();
              await _checkPermissionsStatus();
            },
          ),
          const SizedBox(height: 8),

          _buildPermissionTile(
            title: '5. Accessibility Service (24/7 Blocker)',
            subtitle: 'Continuous app monitoring & protection',
            isGranted: _accessibilityPermissionGranted,
            onTap: () async {
              await AppBlockerService.requestAccessibilityPermission();
              await _checkPermissionsStatus();
            },
          ),
          const SizedBox(height: 8),

          _buildPermissionTile(
            title: '6. Ignore Battery Optimization',
            subtitle: 'Prevents Android OS from killing background safeguard',
            isGranted: _batteryOptimizationIgnored,
            onTap: () async {
              await AppBlockerService.requestIgnoreBatteryOptimizations();
              await _checkPermissionsStatus();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionTile({
    required String title,
    required String subtitle,
    required bool isGranted,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isGranted ? const Color(0xFF10B981).withValues(alpha: 0.1) : const Color(0xFFEF4444).withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isGranted ? const Color(0xFF10B981).withValues(alpha: 0.4) : const Color(0xFFEF4444).withValues(alpha: 0.4),
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Icon(
              isGranted ? Icons.check_circle_rounded : Icons.error_outline_rounded,
              color: isGranted ? const Color(0xFF10B981) : const Color(0xFFEF4444),
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isGranted ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                isGranted ? 'ACTIVE' : 'ENABLE',
                style: TextStyle(
                  color: isGranted ? Colors.black : Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScreenTimeLimitCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF151D2A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF263346), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.timer_outlined, color: Color(0xFFF59E0B), size: 22),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Daily Screen-Time Limit',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _customLimitController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                  decoration: InputDecoration(
                    labelText: 'Limit (Minutes)',
                    labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                    suffixText: 'mins',
                    suffixStyle: const TextStyle(color: Color(0xFFF59E0B), fontWeight: FontWeight.bold),
                    filled: true,
                    fillColor: const Color(0xFF0B0F19),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF263346))),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF59E0B),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () {
                  final int? parsed = int.tryParse(_customLimitController.text);
                  if (parsed != null && parsed > 0) {
                    setState(() {
                      _dailyLimitMinutes = parsed;
                    });
                    StorageService.setDailyLimitMinutes(parsed);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Saved daily screen limit: $parsed mins'),
                        backgroundColor: const Color(0xFF10B981),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
                child: const Text('Save Limit', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [15, 30, 45, 60, 90, 120, 180].map((mins) {
                final selected = _dailyLimitMinutes == mins;
                return Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: ChoiceChip(
                    label: Text('$mins mins'),
                    selected: selected,
                    selectedColor: const Color(0xFFF59E0B),
                    backgroundColor: const Color(0xFF0B0F19),
                    side: BorderSide(color: selected ? const Color(0xFFF59E0B) : const Color(0xFF263346)),
                    labelStyle: TextStyle(color: selected ? Colors.black : Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                    onSelected: (bool isSelected) {
                      if (isSelected) {
                        setState(() {
                          _dailyLimitMinutes = mins;
                          _customLimitController.text = mins.toString();
                        });
                        StorageService.setDailyLimitMinutes(mins);
                      }
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBedtimeScheduleCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF151D2A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF263346), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.bedtime_outlined, color: Color(0xFF6366F1), size: 22),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Bedtime Schedule & Restrictions',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0B0F19),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF263346)),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 18,
                  backgroundColor: Color(0xFF6366F1),
                  child: Icon(Icons.nightlight_round, color: Colors.white, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Bedtime Lockout', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 2),
                      Text(
                        'Active: ${_formatHour(_bedtimeStartHour)} – ${_formatHour(_bedtimeEndHour)}',
                        style: const TextStyle(color: Color(0xFF6366F1), fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6366F1),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                  onPressed: _pickBedtimeSchedule,
                  child: const Text('Set Schedule', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPostureAnalyticsCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF151D2A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF263346), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Expanded(
                child: Column(
                  children: [
                    const Text('Sitting Time Today', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                    const SizedBox(height: 4),
                    Text('$_todaySittingMins mins',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF10B981))),
                  ],
                ),
              ),
              Container(height: 30, width: 1, color: const Color(0xFF263346)),
              Expanded(
                child: Column(
                  children: [
                    const Text('Allowed Hours', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                    const SizedBox(height: 4),
                    Text('${_formatHour(_allowedStartHour)} - ${_formatHour(_allowedEndHour)}',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Row(
            children: [
              Icon(Icons.insights_rounded, color: Color(0xFF10B981), size: 20),
              SizedBox(width: 8),
              Text('Posture Score History', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
            ],
          ),
          const SizedBox(height: 14),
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
                    color: const Color(0xFF10B981),
                    barWidth: 3.5,
                    dotData: const FlDotData(show: true),
                    belowBarData: BarAreaData(
                      show: true,
                      color: const Color(0xFF10B981).withValues(alpha: 0.12),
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

  List<FlSpot> _generateSpots() {
    if (_scoresHistory.isEmpty) {
      return const [FlSpot(0, 82), FlSpot(1, 88), FlSpot(2, 80), FlSpot(3, 94)];
    }
    List<FlSpot> spots = [];
    int index = 0;
    _scoresHistory.forEach((key, value) {
      spots.add(FlSpot(index.toDouble(), (value as num).toDouble()));
      index++;
    });
    return spots;
  }

  String _formatHour(int hour) {
    if (hour == 0) return '12 AM';
    if (hour == 12) return '12 PM';
    return hour > 12 ? '${hour - 12} PM' : '$hour AM';
  }

  Future<void> _pickBedtimeSchedule() async {
    final TimeOfDay? start = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _bedtimeStartHour, minute: 0),
    );
    if (start == null || !mounted) return;

    final TimeOfDay? end = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _bedtimeEndHour, minute: 0),
    );
    if (end == null || !mounted) return;

    setState(() {
      _bedtimeStartHour = start.hour;
      _bedtimeEndHour = end.hour;
    });

    await StorageService.setBedtimeSchedule(start.hour, end.hour);
  }
}

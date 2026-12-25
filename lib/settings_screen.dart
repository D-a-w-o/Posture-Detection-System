import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'storage_service.dart';
import 'app_blocker_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _warningDelayMs = 2500;
  String _sensitivity = 'balanced';
  bool _blackScreenLockout = true;
  bool _vibrationFeedback = true;
  bool _audioWarnings = true;
  bool _breakReminders = true;
  bool _serviceRunning = true;

  final TextEditingController _currentPinController = TextEditingController();
  final TextEditingController _newPinController = TextEditingController();

  @override
  void initState() {
    super.initState();
    AppBlockerService.setParentAuthenticatedSession(true);
    _loadSettings();
  }

  @override
  void dispose() {
    _currentPinController.dispose();
    _newPinController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final warningDelayMs = await StorageService.getWarningDelayMs();
    final sensitivity = await StorageService.getPostureSensitivity();
    final blackScreenLock = await StorageService.getBlackScreenLockEnabled();
    final vibration = await StorageService.getVibrationAlertsEnabled();
    final soundAlerts = await StorageService.getSoundAlertsEnabled();
    final breakReminders = await StorageService.getBreakRemindersEnabled();
    final isEnabled = await StorageService.isMonitoringEnabled();

    if (!mounted) return;
    setState(() {
      _warningDelayMs = warningDelayMs;
      _sensitivity = sensitivity;
      _blackScreenLockout = blackScreenLock;
      _vibrationFeedback = vibration;
      _audioWarnings = soundAlerts;
      _breakReminders = breakReminders;
      _serviceRunning = isEnabled;
    });
  }

  String _sensitivitySummary(String mode) {
    switch (mode) {
      case 'strict':
        return 'Strict: ±12° pitch/tilt • 1.18x too-close • 0.76x too-far';
      case 'relaxed':
        return 'Relaxed: ±20° pitch/tilt • 1.32x too-close • 0.64x too-far';
      default:
        return 'Balanced: ±15° pitch/tilt • 1.25x too-close • 0.70x too-far';
    }
  }

  void _showChangePinDialog() {
    _currentPinController.clear();
    _newPinController.clear();
    final p = AppPalette.of(context);

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: p.bgSurfaceElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: p.borderSubtle),
          ),
          title: Row(
            children: [
              IosIconBadge(icon: Icons.key_rounded, color: p.accentPrimary, size: 36, iconSize: 18),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Change Parent PIN',
                  style: TextStyle(color: p.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Verify your current 4-digit PIN before saving a new encrypted security PIN.',
                style: TextStyle(color: p.textSecondary, fontSize: 12, height: 1.4),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _currentPinController,
                keyboardType: TextInputType.number,
                maxLength: 4,
                obscureText: true,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 20,
                  letterSpacing: 8,
                  fontWeight: FontWeight.w800,
                  fontFeatures: AppTheme.tabularFigures,
                ),
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  labelText: 'Current 4-Digit PIN',
                  labelStyle: TextStyle(color: p.textMuted, fontSize: 13),
                  filled: true,
                  fillColor: p.bgSubtle,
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
              const SizedBox(height: 8),
              TextField(
                controller: _newPinController,
                keyboardType: TextInputType.number,
                maxLength: 4,
                obscureText: true,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 20,
                  letterSpacing: 8,
                  fontWeight: FontWeight.w800,
                  fontFeatures: AppTheme.tabularFigures,
                ),
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  labelText: 'New 4-Digit PIN',
                  labelStyle: TextStyle(color: p.accentPrimary, fontSize: 13),
                  filled: true,
                  fillColor: p.bgSubtle,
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
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('Cancel', style: TextStyle(color: p.textMuted, fontWeight: FontWeight.w700)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: p.accentPrimary,
                foregroundColor: p.accentOnPrimary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              ),
              onPressed: () async {
                final navigator = Navigator.of(dialogContext);
                final messenger = ScaffoldMessenger.of(context);

                final int cooldown = await StorageService.getLockoutRemainingSeconds();
                if (cooldown > 0) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('PIN locked. Please wait $cooldown seconds before trying again.'),
                      backgroundColor: const Color(0xFFEF4444),
                    ),
                  );
                  return;
                }

                if (!RegExp(r'^\d{4}$').hasMatch(_newPinController.text.trim())) {
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('New PIN must be exactly 4 numeric digits.'),
                      backgroundColor: Color(0xFFEF4444),
                    ),
                  );
                  return;
                }

                final bool currentValid = await StorageService.verifyPin(_currentPinController.text);
                if (!currentValid) {
                  final int remainingLock = await StorageService.getLockoutRemainingSeconds();
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        remainingLock > 0
                            ? 'Too many wrong attempts. Locked for $remainingLock seconds.'
                            : 'Current Parent PIN is incorrect.',
                      ),
                      backgroundColor: const Color(0xFFEF4444),
                    ),
                  );
                  return;
                }

                await StorageService.setParentPin(_newPinController.text);
                navigator.pop();
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Parent PIN updated and encrypted in Secure Storage.'),
                    backgroundColor: Color(0xFF10B981),
                  ),
                );
              },
              child: const Text('Verify & Save', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);

    return Scaffold(
      backgroundColor: p.bgCanvas,
      appBar: const IosGlassAppBar(
        title: Text('Safeguard Settings'),
        actions: [ThemeToggleButton()],
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        children: [
          // Top Identity Card (Foundry Expert Monogram Style)
          IosCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: p.isDark
                        ? const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                          )
                        : null,
                    color: p.isDark ? null : p.accentSoft,
                    border: Border.all(color: p.accentPrimary.withValues(alpha: 0.28)),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'PS',
                    style: TextStyle(
                      color: p.accentPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PostureShield Engine',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '100% On-Device Vision + IMU Sensor Fusion',
                        style: TextStyle(color: p.textMuted, fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                IosSoftPill(
                  text: _serviceRunning ? 'ACTIVE' : 'PAUSED',
                  color: _serviceRunning ? p.success : p.danger,
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // Section 1: Monitoring Engine
          const IosSectionLabel('Monitoring Engine'),
          IosCard(
            child: _buildSwitchRow(
              title: 'AI Posture Camera Service',
              subtitle: _serviceRunning
                  ? 'Camera & IMU posture tracking is active. Parental timers always run independently.'
                  : 'Camera posture tracking paused. Parental schedules & timers remain active.',
              icon: Icons.power_settings_new_rounded,
              iconColor: _serviceRunning ? p.success : p.danger,
              value: _serviceRunning,
              onChanged: (val) async {
                await StorageService.setMonitoringEnabled(val);
                if (!val) {
                  await AppBlockerService.stopPostureMonitoringService();
                  await AppBlockerService.hideFloatingBubble();
                  await AppBlockerService.resetLockoutState();
                } else {
                  await AppBlockerService.startPostureMonitoringService();
                  await AppBlockerService.resumeNativeCamera();
                }
                setState(() => _serviceRunning = val);
              },
            ),
          ),
          const SizedBox(height: 22),

          // Section 2: Detection Accuracy & Timing
          const IosSectionLabel('Detection Accuracy & Timing'),
          IosCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IosIconBadge(icon: Icons.tune_rounded, color: p.accentPrimary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Posture Sensitivity Preset',
                            style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _sensitivitySummary(_sensitivity),
                            style: TextStyle(
                              color: p.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                IosSegmentedControl<String>(
                  values: const ['relaxed', 'balanced', 'strict'],
                  selected: _sensitivity,
                  labelBuilder: (val) {
                    switch (val) {
                      case 'relaxed':
                        return 'Relaxed';
                      case 'strict':
                        return 'Strict';
                      default:
                        return 'Balanced';
                    }
                  },
                  onChanged: (val) async {
                    setState(() => _sensitivity = val);
                    await StorageService.setPostureSensitivity(val);
                    await AppBlockerService.syncPostureSettings(sensitivity: val);
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Divider(height: 1, color: p.borderSubtle),
                ),
                Row(
                  children: [
                    IosIconBadge(icon: Icons.timer_outlined, color: p.warning),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Bad Posture Grace Period',
                            style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Continuous poor posture before warning & lock screen triggers.',
                            style: TextStyle(color: p.textMuted, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                IosSegmentedControl<int>(
                  values: const [2500, 5000, 7000, 10000, 15000],
                  selected: _warningDelayMs,
                  labelBuilder: (ms) => ms == 2500 ? '2.5s' : '${ms ~/ 1000}s',
                  onChanged: (ms) async {
                    setState(() => _warningDelayMs = ms);
                    await StorageService.setWarningDelayMs(ms);
                    await AppBlockerService.syncPostureSettings(warningDelayMs: ms);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // Section 3: Enforcement, Alerts & Eye Health
          const IosSectionLabel('Alerts & Eye Health'),
          IosCard(
            child: Column(
              children: [
                _buildSwitchRow(
                  title: 'Full-Screen Posture Lockout',
                  subtitle: 'Pause viewing until posture returns to healthy alignment.',
                  icon: Icons.phonelink_lock_rounded,
                  iconColor: p.danger,
                  value: _blackScreenLockout,
                  onChanged: (val) async {
                    setState(() => _blackScreenLockout = val);
                    await StorageService.setBlackScreenLockEnabled(val);
                    await AppBlockerService.syncPostureSettings(fullScreenLockoutEnabled: val);
                  },
                ),
                Divider(height: 1, indent: 68, color: p.borderSubtle),
                _buildSwitchRow(
                  title: 'Haptic Vibration Alert',
                  subtitle: 'Tactile pulse feedback when bad posture is sustained.',
                  icon: Icons.vibration_rounded,
                  iconColor: p.warning,
                  value: _vibrationFeedback,
                  onChanged: (val) async {
                    setState(() => _vibrationFeedback = val);
                    await StorageService.setVibrationAlertsEnabled(val);
                    await AppBlockerService.syncPostureSettings(vibrationEnabled: val);
                  },
                ),
                Divider(height: 1, indent: 68, color: p.borderSubtle),
                _buildSwitchRow(
                  title: 'Offline Voice Guidance',
                  subtitle: 'Spoken corrective prompts using on-device Text-to-Speech.',
                  icon: Icons.record_voice_over_rounded,
                  iconColor: p.info,
                  value: _audioWarnings,
                  onChanged: (val) async {
                    setState(() => _audioWarnings = val);
                    await StorageService.setSoundAlertsEnabled(val);
                    await AppBlockerService.syncPostureSettings(voiceAlertEnabled: val);
                  },
                ),
                Divider(height: 1, indent: 68, color: p.borderSubtle),
                _buildSwitchRow(
                  title: '20-20-20 Eye Break Reminders',
                  subtitle: '20s eye-rest overlay every 20 mins of continuous screen-ON time.',
                  icon: Icons.visibility_rounded,
                  iconColor: p.success,
                  value: _breakReminders,
                  onChanged: (val) async {
                    setState(() => _breakReminders = val);
                    await AppBlockerService.setBreakRemindersEnabled(val);
                  },
                ),
                if (_breakReminders)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(68, 0, 16, 14),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: IosPressable(
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final hasOverlay = await AppBlockerService.checkOverlayPermission();
                          await AppBlockerService.triggerEyeBreakNow();
                          if (!mounted) return;
                          if (!hasOverlay) {
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text('Grant Display Over Other Apps permission to preview the 20s Eye Break overlay.'),
                                backgroundColor: Color(0xFFF59E0B),
                              ),
                            );
                          }
                        },
                        child: IosSoftPill(
                          text: 'Preview 20s Eye Break',
                          icon: Icons.play_arrow_rounded,
                          color: p.accentPrimary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // Section 4: Appearance & Parent Security
          const IosSectionLabel('Appearance & Security'),
          IosCard(
            child: Column(
              children: [
                _buildSwitchRow(
                  title: 'Dark Mode Interface',
                  subtitle: p.isDark
                      ? 'Matte Charcoal Dark theme active'
                      : 'Clean Light surface theme active',
                  icon: p.isDark ? Icons.dark_mode_rounded : Icons.wb_sunny_rounded,
                  iconColor: p.isDark ? const Color(0xFFF59E0B) : p.accentPrimary,
                  value: p.isDark,
                  onChanged: (_) => ThemeController.toggle(),
                ),
                Divider(height: 1, indent: 68, color: p.borderSubtle),
                InkWell(
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(AppTheme.radiusCard)),
                  onTap: _showChangePinDialog,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(
                      children: [
                        IosIconBadge(icon: Icons.key_rounded, color: p.accentPrimary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Change Parent PIN',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Salted SHA-256 encrypted • Synced for offline PIN overlays',
                                style: TextStyle(color: p.textMuted, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.chevron_right_rounded, color: p.textMuted, size: 22),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSwitchRow({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final p = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          IosIconBadge(icon: icon, color: iconColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: p.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 11.5, color: p.textMuted, height: 1.3),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Switch.adaptive(
            value: value,
            activeTrackColor: p.accentPrimary,
            activeThumbColor: Colors.white,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

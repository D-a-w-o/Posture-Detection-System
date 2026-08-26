import 'package:flutter/material.dart';
import 'settings_service.dart';
import 'app_blocker_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _warningDelay = 10;
  bool _blackScreenLockout = true;
  bool _vibrationFeedback = true;
  bool _audioWarnings = true;
  bool _breakReminders = true;
  bool _serviceRunning = true;
  String _parentPin = '1234';

  final TextEditingController _newPinController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final warningDuration = await SettingsService.getWarningDuration();
    final blackScreenLock = await SettingsService.getBlackScreenLockEnabled();
    final vibration = await SettingsService.getVibrationEnabled();
    final soundAlerts = await SettingsService.getSoundAlertsEnabled();
    final breakReminders = await SettingsService.getBreakRemindersEnabled();
    final pin = await SettingsService.getParentPin();
    final isEnabled = await SettingsService.isMonitoringEnabled();

    if (!mounted) return;
    setState(() {
      _warningDelay = warningDuration;
      _blackScreenLockout = blackScreenLock;
      _vibrationFeedback = vibration;
      _audioWarnings = soundAlerts;
      _breakReminders = breakReminders;
      _parentPin = pin;
      _serviceRunning = isEnabled;
    });
  }

  void _showChangePinDialog() {
    _newPinController.clear();
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF151D2A),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.key_rounded, color: Color(0xFF6366F1)),
              SizedBox(width: 10),
              Text('Change Parent PIN', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Current Security PIN is: $_parentPin', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
              const SizedBox(height: 14),
              TextField(
                controller: _newPinController,
                keyboardType: TextInputType.number,
                maxLength: 4,
                obscureText: true,
                style: const TextStyle(color: Colors.white, fontSize: 20, letterSpacing: 6, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  labelText: 'Enter New 4-Digit PIN',
                  labelStyle: const TextStyle(color: Color(0xFF6366F1), fontSize: 13),
                  filled: true,
                  fillColor: const Color(0xFF0B0F19),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF6366F1), width: 1.5)),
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
                backgroundColor: const Color(0xFF6366F1),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                if (_newPinController.text.length == 4) {
                  setState(() {
                    _parentPin = _newPinController.text;
                  });
                  SettingsService.setParentPin(_parentPin);
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('✨ Parent PIN updated successfully!'),
                      backgroundColor: Color(0xFF10B981),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('PIN must be exactly 4 digits!'),
                      backgroundColor: Color(0xFFEF4444),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              },
              child: const Text('Save PIN', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0F19),
      appBar: AppBar(
        title: const Text('Safeguard Settings', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white)),
        backgroundColor: const Color(0xFF151D2A),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(16.0),
        children: [
          // Section 1: Protection Service Control (Master Toggle)
          _buildSectionHeader('Protection Service Control', Icons.power_settings_new_rounded),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF151D2A),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _serviceRunning ? const Color(0xFF10B981).withValues(alpha: 0.5) : const Color(0xFFEF4444).withValues(alpha: 0.5),
                width: 1.5,
              ),
            ),
            child: _buildSwitchTile(
              title: 'AI Posture & Safeguard Service',
              subtitle: _serviceRunning
                  ? 'Protection is ACTIVE in background. Toggle OFF to completely turn off app services.'
                  : 'Protection is TURNED OFF. Toggle ON to resume monitoring.',
              icon: Icons.power_settings_new_rounded,
              iconColor: _serviceRunning ? const Color(0xFF10B981) : const Color(0xFFEF4444),
              value: _serviceRunning,
              onChanged: (val) async {
                await SettingsService.setMonitoringEnabled(val);
                if (!val) {
                  await AppBlockerService.stopPostureMonitoringService();
                  await AppBlockerService.stopBackgroundService();
                  await AppBlockerService.hideFloatingBubble();
                  await AppBlockerService.resetLockoutState();
                } else {
                  await AppBlockerService.startBackgroundService();
                  await AppBlockerService.startPostureMonitoringService();
                  await AppBlockerService.resumeNativeCamera();
                }
                setState(() => _serviceRunning = val);
              },
            ),
          ),
          const SizedBox(height: 20),

          // Section 2: Posture Alert Settings
          _buildSectionHeader('Posture Sensitivity & Timing', Icons.accessibility_new_rounded),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF151D2A),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF263346), width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Bad Posture Warning Delay',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Continuous slouching time before showing warning pop-up & lock screen.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                ),
                const SizedBox(height: 14),

                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      _buildDelayOption(10, '10 Seconds'),
                      const SizedBox(width: 8),
                      _buildDelayOption(20, '20 Seconds'),
                      const SizedBox(width: 8),
                      _buildDelayOption(30, '30 Seconds'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Section 3: Lock & Enforcement Behavior
          _buildSectionHeader('Lock & Enforcement Behavior', Icons.lock_clock_rounded),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF151D2A),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF263346), width: 1.5),
            ),
            child: _buildSwitchTile(
              title: 'Full Screen Lockout',
              subtitle: 'Block screen when bad posture continues until sitting straight.',
              icon: Icons.phone_android_rounded,
              iconColor: const Color(0xFFEF4444),
              value: _blackScreenLockout,
              onChanged: (val) {
                setState(() => _blackScreenLockout = val);
                SettingsService.setBlackScreenLockEnabled(val);
              },
            ),
          ),
          const SizedBox(height: 20),

          // Section 4: Sound, Vibration & Reminders
          _buildSectionHeader('Sound, Vibration & Reminders', Icons.volume_up_rounded),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF151D2A),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF263346), width: 1.5),
            ),
            child: Column(
              children: [
                _buildSwitchTile(
                  title: 'Vibration Feedback',
                  subtitle: 'Haptic vibration alert when slouching.',
                  icon: Icons.vibration_rounded,
                  iconColor: const Color(0xFFF59E0B),
                  value: _vibrationFeedback,
                  onChanged: (val) {
                    setState(() => _vibrationFeedback = val);
                    SettingsService.setVibrationEnabled(val);
                  },
                ),
                const Divider(color: Color(0xFF263346)),
                _buildSwitchTile(
                  title: 'Audio Voice Alerts',
                  subtitle: 'Voice alert sound ("Sit straight & hold screen away").',
                  icon: Icons.volume_up_rounded,
                  iconColor: const Color(0xFF38BDF8),
                  value: _audioWarnings,
                  onChanged: (val) {
                    setState(() => _audioWarnings = val);
                    SettingsService.setSoundAlertsEnabled(val);
                  },
                ),
                const Divider(color: Color(0xFF263346)),
                _buildSwitchTile(
                  title: '20-20-20 Eye Break Reminders',
                  subtitle: 'Remind user to rest eyes every 20 minutes.',
                  icon: Icons.timer_outlined,
                  iconColor: const Color(0xFF10B981),
                  value: _breakReminders,
                  onChanged: (val) {
                    setState(() => _breakReminders = val);
                    SettingsService.setBreakRemindersEnabled(val);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Section 5: Parent Security & PIN
          _buildSectionHeader('Parent Security & PIN', Icons.shield_rounded),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF151D2A),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF263346), width: 1.5),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.key_rounded, color: Color(0xFF6366F1), size: 22),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Change Parent PIN',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Update 4-digit security password',
                        style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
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
                  onPressed: _showChangePinDialog,
                  child: const Text('Change', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: const Color(0xFF6366F1)),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF6366F1)),
          ),
        ],
      ),
    );
  }

  Widget _buildDelayOption(int seconds, String label) {
    final bool isSelected = _warningDelay == seconds;
    return InkWell(
      onTap: () {
        setState(() => _warningDelay = seconds);
        SettingsService.setWarningDuration(seconds);
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF6366F1) : const Color(0xFF0B0F19),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? const Color(0xFF6366F1) : const Color(0xFF263346),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isSelected) ...[
              const Icon(Icons.check_rounded, size: 16, color: Colors.white),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : const Color(0xFF94A3B8),
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(
            value: value,
            activeThumbColor: const Color(0xFF10B981),
            activeTrackColor: const Color(0xFF10B981).withValues(alpha: 0.3),
            inactiveThumbColor: Colors.grey.shade400,
            inactiveTrackColor: const Color(0xFF0B0F19),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'settings_service.dart';
import 'storage_service.dart';
import 'analytics_service.dart';

class AppBlockerService {
  static const MethodChannel _channel = MethodChannel('com.example.safeguard/app_blocker');
  static const String _keyBlockedAppsList = 'blocked_apps_list';
  static const String _keyTempUnlockedUntilPrefix = 'temp_unlocked_until_';
  static const String myPackageName = 'com.example.posture_monitor';

  static const List<Map<String, String>> defaultBlockedApps = [
    {'name': 'YouTube', 'package': 'com.google.android.youtube', 'category': 'Video & Streaming'},
    {'name': 'YouTube Kids', 'package': 'com.google.android.apps.youtube.kids', 'category': 'Kids Video'},
    {'name': 'Facebook', 'package': 'com.facebook.katana', 'category': 'Social Media'},
    {'name': 'Instagram', 'package': 'com.instagram.android', 'category': 'Social Media'},
    {'name': 'TikTok', 'package': 'com.zhiliaoapp.musically', 'category': 'Social Media'},
    {'name': 'Google Chrome', 'package': 'com.android.chrome', 'category': 'Web Browser'},
    {'name': 'Roblox / Mobile Games', 'package': 'com.roblox.client', 'category': 'Gaming'},
  ];

  // Temporary Unlock Handler (Allows YouTube/Instagram to run for 30 mins after PIN verification)
  static Future<void> grantTemporaryUnlock(String packageName, {int durationMinutes = 30}) async {
    final unlockUntil = DateTime.now().add(Duration(minutes: durationMinutes));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('$_keyTempUnlockedUntilPrefix$packageName', unlockUntil.millisecondsSinceEpoch);
  }

  static Future<bool> isAppTemporarilyUnlocked(String packageName) async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getInt('$_keyTempUnlockedUntilPrefix$packageName');
    if (timestamp != null) {
      final expiry = DateTime.fromMillisecondsSinceEpoch(timestamp);
      if (DateTime.now().isBefore(expiry)) {
        return true;
      }
    }
    return false;
  }

  static Future<void> clearAllTemporaryUnlocks() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith(_keyTempUnlockedUntilPrefix)).toList();
    for (final key in keys) {
      await prefs.remove(key);
    }
  }

  // Android Permissions & Accessibility Service Handlers
  static Future<bool> checkUsagePermission() async {
    try {
      final bool granted = await _channel.invokeMethod('checkUsagePermission') ?? false;
      return granted;
    } catch (e) {
      return false;
    }
  }

  static Future<void> requestUsagePermission() async {
    try {
      await _channel.invokeMethod('requestUsagePermission');
    } catch (e) {
      debugPrint("Error requesting usage permission: $e");
    }
  }

  static Future<bool> checkOverlayPermission() async {
    try {
      final bool granted = await _channel.invokeMethod('checkOverlayPermission') ?? false;
      return granted;
    } catch (e) {
      return false;
    }
  }

  static Future<void> requestOverlayPermission() async {
    try {
      await _channel.invokeMethod('requestOverlayPermission');
    } catch (e) {
      debugPrint("Error requesting overlay permission: $e");
    }
  }

  static Future<void> startBackgroundService() async {
    try {
      await _channel.invokeMethod('startBackgroundService');
    } catch (e) {
      debugPrint("Error starting background service: $e");
    }
  }

  static Future<void> stopBackgroundService() async {
    try {
      await _channel.invokeMethod('stopBackgroundService');
    } catch (e) {
      debugPrint("Error stopping background service: $e");
    }
  }

  static Future<void> startPostureMonitoringService() async {
    try {
      await _channel.invokeMethod('startPostureMonitoringService');
    } catch (e) {
      debugPrint("Error starting posture monitoring camera service: $e");
    }
  }

  static Future<void> pauseNativeCamera() async {
    try {
      await _channel.invokeMethod('pauseNativeCamera');
    } catch (e) {
      debugPrint("Error pausing native camera: $e");
    }
  }

  static Future<void> resumeNativeCamera() async {
    try {
      await _channel.invokeMethod('resumeNativeCamera');
    } catch (e) {
      debugPrint("Error resuming native camera: $e");
    }
  }

  static Future<bool> triggerCalibration() async {
    try {
      final bool success = await _channel.invokeMethod('triggerCalibration') ?? false;
      return success;
    } catch (e) {
      debugPrint("Error triggering manual calibration: $e");
      return false;
    }
  }

  static Future<void> resetLockoutState() async {
    try {
      await _channel.invokeMethod('resetLockoutState');
    } catch (e) {
      debugPrint("Error resetting native lockout state: $e");
    }
  }

  static Future<void> showFloatingBubble() async {
    try {
      await _channel.invokeMethod('showFloatingBubble');
    } catch (e) {
      debugPrint("Error showing floating bubble overlay: $e");
    }
  }

  static Future<void> hideFloatingBubble() async {
    try {
      await _channel.invokeMethod('hideFloatingBubble');
    } catch (e) {
      debugPrint("Error hiding floating bubble overlay: $e");
    }
  }

  static Future<void> stopPostureMonitoringService() async {
    try {
      await _channel.invokeMethod('stopPostureMonitoringService');
    } catch (e) {
      debugPrint("Error stopping posture monitoring camera service: $e");
    }
  }

  static Future<bool> isPostureMonitoringServiceRunning() async {
    try {
      final bool running = await _channel.invokeMethod('isPostureMonitoringServiceRunning') ?? false;
      return running;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> isBatteryOptimizationIgnored() async {
    try {
      final bool ignored = await _channel.invokeMethod('isBatteryOptimizationIgnored') ?? false;
      return ignored;
    } catch (e) {
      return false;
    }
  }

  static Future<void> requestIgnoreBatteryOptimizations() async {
    try {
      await _channel.invokeMethod('requestIgnoreBatteryOptimizations');
    } catch (e) {
      debugPrint("Error requesting battery optimization exemption: $e");
    }
  }

  static Future<bool> checkAccessibilityPermission() async {
    try {
      final bool granted = await _channel.invokeMethod('checkAccessibilityPermission') ?? false;
      return granted;
    } catch (e) {
      return false;
    }
  }

  static Future<void> requestAccessibilityPermission() async {
    try {
      await _channel.invokeMethod('openAccessibilitySettings');
    } catch (e) {
      debugPrint("Error opening accessibility settings: $e");
    }
  }

  static Future<void> bringAppToFront() async {
    try {
      await _channel.invokeMethod('bringAppToFront');
    } catch (e) {
      debugPrint("Error bringing app to front: $e");
    }
  }

  static Future<void> launchApp(String packageName, {String fallbackUrl = 'https://www.youtubekids.com'}) async {
    try {
      await _channel.invokeMethod('openApp', {
        'package': packageName,
        'fallbackUrl': fallbackUrl,
      });
    } catch (e) {
      debugPrint("Error launching app $packageName: $e");
    }
  }

  static Future<String?> getForegroundPackage() async {
    try {
      final String? pkg = await _channel.invokeMethod('getForegroundApp');
      return pkg;
    } catch (e) {
      return null;
    }
  }

  static Future<List<String>> getBlockedPackageNames() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_keyBlockedAppsList) ?? [
      'com.google.android.youtube',
      'com.google.android.apps.youtube.kids',
      'com.facebook.katana',
      'com.instagram.android',
      'com.zhiliaoapp.musically',
      'com.android.chrome',
      'com.roblox.client',
    ];
  }

  static Future<void> toggleAppBlock(String packageName, bool isBlocked) async {
    final prefs = await SharedPreferences.getInstance();
    List<String> list = await getBlockedPackageNames();
    if (isBlocked) {
      if (!list.contains(packageName)) list.add(packageName);
    } else {
      list.remove(packageName);
    }
    await prefs.setStringList(_keyBlockedAppsList, list);
  }

  static Future<bool> isAppBlocked(String packageName) async {
    // Safeguard app itself is NEVER blocked!
    if (packageName == myPackageName) return false;

    // Temporarily unlocked apps by Parent PIN are NOT blocked!
    if (await isAppTemporarilyUnlocked(packageName)) return false;

    List<String> blockedList = await getBlockedPackageNames();
    return blockedList.contains(packageName);
  }

  // Check if overall conditions require app restriction
  static Future<bool> shouldBlockAppsNow() async {
    final dailyLimitMins = await SettingsService.getDailyLimitMinutes();
    final todaySittingMins = await AnalyticsService.getTodaySittingTime();
    final allowedStartH = await SettingsService.getAllowedStartHour();
    final allowedEndH = await SettingsService.getAllowedEndHour();
    final bedtimeStartH = await SettingsService.getBedtimeStartHour();
    final bedtimeEndH = await SettingsService.getBedtimeEndHour();

    if (todaySittingMins >= dailyLimitMins) {
      return true;
    }

    final now = DateTime.now();
    final currentHour = now.hour;

    // Check Bedtime Lock (e.g. 9 PM to 7 AM)
    if (bedtimeStartH > bedtimeEndH) {
      if (currentHour >= bedtimeStartH || currentHour < bedtimeEndH) {
        return true;
      }
    } else {
      if (currentHour >= bedtimeStartH && currentHour < bedtimeEndH) {
        return true;
      }
    }

    // Check Outside Allowed Window (e.g. 4 PM to 8 PM or 10 PM to 6 AM)
    if (allowedStartH < allowedEndH) {
      if (currentHour < allowedStartH || currentHour >= allowedEndH) {
        return true;
      }
    } else {
      if (currentHour < allowedStartH && currentHour >= allowedEndH) {
        return true;
      }
    }

    return false;
  }
}

class AppBlockerShieldOverlay extends StatefulWidget {
  final String appName;
  final String packageName;
  final VoidCallback onUnlockPressed;

  const AppBlockerShieldOverlay({
    super.key,
    required this.appName,
    required this.packageName,
    required this.onUnlockPressed,
  });

  @override
  State<AppBlockerShieldOverlay> createState() => _AppBlockerShieldOverlayState();
}

class _AppBlockerShieldOverlayState extends State<AppBlockerShieldOverlay> {
  final TextEditingController _pinController = TextEditingController();

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  void _verifyPin() async {
    final bool isCorrect = await StorageService.verifyPin(_pinController.text);
    if (isCorrect) {
      await AppBlockerService.grantTemporaryUnlock(widget.packageName, durationMinutes: 30);
      widget.onUnlockPressed();
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Incorrect Parent PIN Password! Access Denied.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: SafeArea(
        child: Container(
          width: double.infinity,
          height: double.infinity,
          color: const Color(0xFF0F172A),
          padding: const EdgeInsets.all(24),
          child: Center(
            child: SingleChildScrollView(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 420),
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5), width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.redAccent.withValues(alpha: 0.15),
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.red.shade900.withValues(alpha: 0.3),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.redAccent, width: 2),
                      ),
                      child: const Icon(Icons.lock, color: Colors.redAccent, size: 64),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      '${widget.appName} is Locked 🔒',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Access to ${widget.appName} (${widget.packageName}) is restricted by Parent Safeguard.\n(Outside allowed hours, bedtime, or daily limit finished).',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: Colors.white70, height: 1.4),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Enter Parent PIN Password to Unlock (30 Mins Access):',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _pinController,
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      maxLength: 4,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 22, letterSpacing: 8),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: const Color(0xFF0F172A),
                        hintText: 'PIN',
                        hintStyle: const TextStyle(color: Colors.white38, letterSpacing: 0, fontSize: 14),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.lock_open),
                        label: const Text('Verify & Unlock (30 Mins)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        onPressed: _verifyPin,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

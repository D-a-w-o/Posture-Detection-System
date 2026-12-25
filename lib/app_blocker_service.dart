import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'storage_service.dart';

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

  static Future<void> syncPostureSettings({
    int? warningDelayMs,
    int? warningDelaySeconds,
    bool? vibrationEnabled,
    bool? voiceAlertEnabled,
    bool? fullScreenLockoutEnabled,
    String? sensitivity,
  }) async {
    try {
      final int? resolvedDelayMs =
          warningDelayMs ?? (warningDelaySeconds != null ? warningDelaySeconds * 1000 : null);
      await _channel.invokeMethod('updatePostureSettings', {
        if (resolvedDelayMs != null) 'warningDelayMs': resolvedDelayMs,
        if (vibrationEnabled != null) 'vibrationEnabled': vibrationEnabled,
        if (voiceAlertEnabled != null) 'voiceAlertEnabled': voiceAlertEnabled,
        if (fullScreenLockoutEnabled != null) 'fullScreenLockoutEnabled': fullScreenLockoutEnabled,
        if (sensitivity != null) 'sensitivity': sensitivity,
      });
    } catch (e) {
      debugPrint("Error syncing posture settings to native service: $e");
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

  static Future<void> showScheduleLockOverlay({
    required String reason,
    required String windowLabel,
  }) async {
    try {
      await _channel.invokeMethod('showScheduleLockOverlay', {
        'reason': reason,
        'windowLabel': windowLabel,
      });
    } catch (e) {
      debugPrint("Error showing schedule lock overlay: $e");
    }
  }

  static Future<void> dismissScheduleLockOverlay() async {
    try {
      await _channel.invokeMethod('dismissScheduleLockOverlay');
    } catch (e) {
      debugPrint("Error dismissing schedule lock overlay: $e");
    }
  }

  static Future<void> setParentAuthenticatedSession(bool active) async {
    await StorageService.setParentAuthenticatedSession(active);
    try {
      await _channel.invokeMethod('setParentAuthenticatedSession', {'active': active});
    } catch (e) {
      debugPrint("Error setting parent authenticated session: $e");
    }
  }

  static Future<bool> consumeOpenParentDashboardPending() async {
    try {
      final bool pending = await _channel.invokeMethod('consumeOpenParentDashboardPending') ?? false;
      return pending;
    } catch (e) {
      return false;
    }
  }

  static Future<int> getTodayUsedSeconds() async {
    try {
      final dynamic result = await _channel.invokeMethod('getTodayUsedSeconds');
      if (result is int) return result;
      if (result is num) return result.toInt();
    } catch (_) {}
    return StorageService.getTodayChildUsedSeconds();
  }

  static Future<void> resetTodayUsage() async {
    await StorageService.resetTodayChildUsage();
    try {
      await _channel.invokeMethod('resetTodayUsage');
    } catch (e) {
      debugPrint("Error resetting today's child usage: $e");
    }
  }

  static Future<void> syncDailyLimitMinutes(int minutes) async {
    await StorageService.setDailyLimitMinutes(minutes);
    try {
      await _channel.invokeMethod('setDailyLimitMinutes', {'minutes': minutes});
    } catch (e) {
      debugPrint("Error syncing daily limit minutes: $e");
    }
  }

  static Future<int> setChildSessionTimer(int durationMinutes) async {
    try {
      final dynamic result = await _channel.invokeMethod(
        'setChildSessionTimer',
        {'durationMinutes': durationMinutes},
      );
      if (result is int) {
        // Keep local SharedPreferences cache reloaded & synced
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('child_session_end_epoch_ms', result);
        return result;
      }
      if (result is num) {
        final int endMs = result.toInt();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('child_session_end_epoch_ms', endMs);
        return endMs;
      }
    } catch (e) {
      debugPrint("Error setting child session timer via native: $e");
    }
    return StorageService.setChildSessionTimerMinutes(durationMinutes);
  }

  static Future<int> getChildSessionEndEpochMs() async {
    try {
      final dynamic result = await _channel.invokeMethod('getChildSessionEndEpochMs');
      if (result is int) return result;
      if (result is num) return result.toInt();
    } catch (_) {}
    return StorageService.getChildSessionEndEpochMs();
  }

  static Future<int> tickScreenTimeFallback() async {
    try {
      final dynamic result = await _channel.invokeMethod('tickScreenTimeFallback');
      if (result is int) return result;
      if (result is num) return result.toInt();
    } catch (_) {}
    return StorageService.getTodayChildUsedSeconds();
  }

  static Future<void> setBreakRemindersEnabled(bool enabled) async {
    await StorageService.setBreakRemindersEnabled(enabled);
    try {
      await _channel.invokeMethod('setBreakRemindersEnabled', {'enabled': enabled});
    } catch (e) {
      debugPrint("Error syncing break reminders setting: $e");
    }
  }

  static Future<void> triggerEyeBreakNow() async {
    try {
      await _channel.invokeMethod('triggerEyeBreakNow');
    } catch (e) {
      debugPrint("Error triggering eye break preview: $e");
    }
  }

  static Future<List<Map<String, dynamic>>> getManageableApps() async {
    try {
      final dynamic raw = await _channel.invokeMethod('getManageableApps');
      if (raw is List) {
        return raw
            .whereType<Map>()
            .map((m) => {
                  'name': (m['name'] ?? '').toString(),
                  'package': (m['package'] ?? '').toString(),
                  'category': (m['category'] ?? 'App').toString(),
                  'installed': m['installed'] == true,
                })
            .where((m) => (m['package'] as String).isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return defaultBlockedApps
        .map((a) => {
              'name': a['name'] ?? '',
              'package': a['package'] ?? '',
              'category': a['category'] ?? 'App',
              'installed': false,
            })
        .toList();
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

  static Future<void> setBlockedPackageNames(List<String> packages) async {
    final cleanList = packages
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty && p != myPackageName)
        .toSet()
        .toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyBlockedAppsList, cleanList);
    await prefs.setString('blocked_apps_csv', cleanList.join(','));
    try {
      await _channel.invokeMethod('setBlockedAppsList', {'packages': cleanList});
    } catch (e) {
      debugPrint("Error syncing blocked apps list to native: $e");
    }
  }

  static Future<void> toggleAppBlock(String packageName, bool isBlocked) async {
    final List<String> list = List<String>.from(await getBlockedPackageNames());
    if (isBlocked) {
      if (!list.contains(packageName) && packageName != myPackageName) {
        list.add(packageName);
      }
    } else {
      list.remove(packageName);
    }
    await setBlockedPackageNames(list);
  }

  static Future<bool> isAppBlocked(String packageName) async {
    // Safeguard app itself is NEVER blocked!
    if (packageName == myPackageName) return false;

    // Temporarily unlocked apps by Parent PIN are NOT blocked!
    if (await isAppTemporarilyUnlocked(packageName)) return false;

    List<String> blockedList = await getBlockedPackageNames();
    return blockedList.contains(packageName);
  }
}

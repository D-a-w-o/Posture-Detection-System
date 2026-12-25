import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:posture_monitor/app_blocker_service.dart';
import 'package:posture_monitor/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  group('AppBlockerService Unit Tests', () {
    test('Default blocked package names contain major streaming/social apps', () async {
      final list = await AppBlockerService.getBlockedPackageNames();
      expect(list, contains('com.google.android.youtube'));
      expect(list, contains('com.instagram.android'));
    });

    test('Toggling app block state adds and removes package', () async {
      const testPkg = 'com.example.testapp';
      expect(await AppBlockerService.isAppBlocked(testPkg), isFalse);

      await AppBlockerService.toggleAppBlock(testPkg, true);
      expect(await AppBlockerService.isAppBlocked(testPkg), isTrue);

      await AppBlockerService.toggleAppBlock(testPkg, false);
      expect(await AppBlockerService.isAppBlocked(testPkg), isFalse);
    });

    test('Safeguard app itself is never blocked', () async {
      expect(await AppBlockerService.isAppBlocked(AppBlockerService.myPackageName), isFalse);
    });

    test('Temporary unlock allows app for 30 minutes', () async {
      const testPkg = 'com.google.android.youtube';
      await AppBlockerService.grantTemporaryUnlock(testPkg, durationMinutes: 30);
      expect(await AppBlockerService.isAppTemporarilyUnlocked(testPkg), isTrue);
      expect(await AppBlockerService.isAppBlocked(testPkg), isFalse);

      await AppBlockerService.clearAllTemporaryUnlocks();
      expect(await AppBlockerService.isAppTemporarilyUnlocked(testPkg), isFalse);
    });

    test('Blocked apps list persists both list and CSV and excludes own package', () async {
      await AppBlockerService.setBlockedPackageNames([
        'com.google.android.youtube',
        AppBlockerService.myPackageName,
        'com.roblox.client',
      ]);

      final list = await AppBlockerService.getBlockedPackageNames();
      expect(list, equals(['com.google.android.youtube', 'com.roblox.client']));
      expect(list, isNot(contains(AppBlockerService.myPackageName)));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('blocked_apps_csv'), equals('com.google.android.youtube,com.roblox.client'));

      // Allowing empty selection persists cleanly
      await AppBlockerService.setBlockedPackageNames([]);
      expect(await AppBlockerService.getBlockedPackageNames(), isEmpty);
      expect(prefs.getString('blocked_apps_csv'), equals(''));
    });

    test('20-20-20 eye break reminders setting persists cleanly', () async {
      expect(await StorageService.getBreakRemindersEnabled(), isTrue);
      await AppBlockerService.setBreakRemindersEnabled(false);
      expect(await StorageService.getBreakRemindersEnabled(), isFalse);
      await AppBlockerService.setBreakRemindersEnabled(true);
      expect(await StorageService.getBreakRemindersEnabled(), isTrue);
    });
  });
}

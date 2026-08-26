import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:posture_monitor/app_blocker_service.dart';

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
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:posture_monitor/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  group('StorageService Unit Tests', () {
    test('Default values are correct', () async {
      expect(await StorageService.getDailyLimitMinutes(), equals(120));
      expect(await StorageService.getAllowedStartHour(), equals(8));
      expect(await StorageService.getAllowedEndHour(), equals(20));
      expect(await StorageService.getBedtimeStartHour(), equals(21));
      expect(await StorageService.getBedtimeEndHour(), equals(7));
      expect(await StorageService.getWarningDuration(), equals(10));
      expect(await StorageService.getSoundAlertsEnabled(), isTrue);
      expect(await StorageService.getVibrationAlertsEnabled(), isTrue);
      expect(await StorageService.getBlackScreenLockEnabled(), isTrue);
    });

    test('Updating parent PIN syncs correctly', () async {
      await StorageService.setParentPin('4321');
      final pin = await StorageService.getParentPin();
      expect(pin, equals('4321'));
      expect(await StorageService.verifyPin('4321'), isTrue);
      expect(await StorageService.verifyPin('0000'), isFalse);
    });

    test('Updating daily limit persists', () async {
      await StorageService.setDailyLimitMinutes(45);
      expect(await StorageService.getDailyLimitMinutes(), equals(45));
    });

    test('Updating allowed window persists', () async {
      await StorageService.setAllowedTimeWindow(9, 18);
      expect(await StorageService.getAllowedStartHour(), equals(9));
      expect(await StorageService.getAllowedEndHour(), equals(18));
    });

    test('Updating bedtime schedule persists', () async {
      await StorageService.setBedtimeSchedule(22, 6);
      expect(await StorageService.getBedtimeStartHour(), equals(22));
      expect(await StorageService.getBedtimeEndHour(), equals(6));
    });
  });
}

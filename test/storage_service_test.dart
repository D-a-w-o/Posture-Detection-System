import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:posture_monitor/storage_service.dart';
import 'package:posture_monitor/analytics_service.dart';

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
      expect(await StorageService.getWarningDelayMs(), equals(2500));
      expect(await StorageService.getSoundAlertsEnabled(), isTrue);
      expect(await StorageService.getVibrationAlertsEnabled(), isTrue);
      expect(await StorageService.getBlackScreenLockEnabled(), isTrue);
    });

    test('Updating parent PIN stores salted SHA-256 hash and verifies correctly', () async {
      await StorageService.setParentPin('4321');
      final pinHash = await StorageService.getParentPin();
      expect(pinHash, isNot(equals('4321')));
      expect(pinHash.length, equals(64));
      expect(await StorageService.verifyPin('4321'), isTrue);
      expect(await StorageService.verifyPin('0000'), isFalse);
    });

    test('Category-wise violation breakdown persists across reads', () async {
      await AnalyticsService.incrementViolationCategory('TOO_CLOSE');
      await AnalyticsService.incrementViolationCategory('TOO_CLOSE');
      await AnalyticsService.incrementViolationCategory('SLOUCHING');
      await AnalyticsService.incrementViolationCategory('LYING_DOWN');

      final breakdown = await AnalyticsService.getTodayViolationBreakdown();
      expect(breakdown['tooCloseCount'], equals(2));
      expect(breakdown['tooFarCount'], equals(0));
      expect(breakdown['slouchCount'], equals(1));
      expect(breakdown['neckTiltCount'], equals(0));
      expect(breakdown['lyingDownCount'], equals(1));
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

    test('Warning delay in ms persists and supports legacy seconds fallback', () async {
      SharedPreferences.setMockInitialValues({'warning_duration_secs': 5});
      expect(await StorageService.getWarningDelayMs(), equals(5000));

      await StorageService.setWarningDelayMs(2500);
      expect(await StorageService.getWarningDelayMs(), equals(2500));
    });

    test('Minute-accurate schedule evaluation handles same-hour, overnight, and daytime ranges', () async {
      // 1. Same-hour window: 12:05 AM (5) to 12:15 AM (15)
      expect(StorageService.isTimeInRange(4, 5, 15), isFalse);
      expect(StorageService.isTimeInRange(5, 5, 15), isTrue);
      expect(StorageService.isTimeInRange(14, 5, 15), isTrue);
      expect(StorageService.isTimeInRange(15, 5, 15), isFalse);
      expect(StorageService.isOutsideAllowedWindow(4, 5, 15), isTrue);
      expect(StorageService.isOutsideAllowedWindow(10, 5, 15), isFalse);
      expect(StorageService.isOutsideAllowedWindow(15, 5, 15), isTrue);

      // 2. Overnight bedtime wrap-around: 22:00 (1320) to 07:00 (420)
      expect(StorageService.isTimeInRange(21 * 60 + 59, 22 * 60, 7 * 60), isFalse);
      expect(StorageService.isTimeInRange(22 * 60, 22 * 60, 7 * 60), isTrue);
      expect(StorageService.isTimeInRange(0 * 60 + 30, 22 * 60, 7 * 60), isTrue);
      expect(StorageService.isTimeInRange(6 * 60 + 59, 22 * 60, 7 * 60), isTrue);
      expect(StorageService.isTimeInRange(7 * 60, 22 * 60, 7 * 60), isFalse);

      // 3. Daytime allowed window: 09:00 (540) to 18:00 (1080)
      expect(StorageService.isOutsideAllowedWindow(8 * 60 + 59, 9 * 60, 18 * 60), isTrue);
      expect(StorageService.isOutsideAllowedWindow(9 * 60, 9 * 60, 18 * 60), isFalse);
      expect(StorageService.isOutsideAllowedWindow(17 * 60 + 59, 9 * 60, 18 * 60), isFalse);
      expect(StorageService.isOutsideAllowedWindow(18 * 60, 9 * 60, 18 * 60), isTrue);

      // 4. Identical start == end guard
      expect(StorageService.isTimeInRange(600, 600, 600), isFalse);
      expect(StorageService.isOutsideAllowedWindow(600, 600, 600), isFalse);

      // 5. Exact hh:mm AM/PM formatting
      expect(StorageService.formatTotalMinutes(5), equals('12:05 AM'));
      expect(StorageService.formatTotalMinutes(16 * 60 + 15), equals('4:15 PM'));
      expect(StorageService.formatTotalMinutes(12 * 60), equals('12:00 PM'));

      // 6. Active schedule block evaluation with minute accuracy + override
      await StorageService.setAllowedTimeWindowMins(12 * 60 + 5, 12 * 60 + 15, enabled: true);
      final blockedBefore = await StorageService.getActiveScheduleBlock(
        now: DateTime(2026, 12, 5, 12, 4),
      );
      expect(blockedBefore?['reason'], equals('OUTSIDE_ALLOWED_HOURS'));

      final allowedInside = await StorageService.getActiveScheduleBlock(
        now: DateTime(2026, 12, 5, 12, 10),
      );
      expect(allowedInside, isNull);

      final blockedAfter = await StorageService.getActiveScheduleBlock(
        now: DateTime(2026, 12, 5, 12, 15),
      );
      expect(blockedAfter?['reason'], equals('OUTSIDE_ALLOWED_HOURS'));
    });

    test('Wall-clock daily limit and Child Session countdown trigger exact locks and reset cleanly', () async {
      final now = DateTime(2026, 12, 5, 14, 0);

      // 1. Daily limit uses child_used_seconds_<YYYY-MM-DD>, NOT sitting_minutes
      await StorageService.setDailyLimitMinutes(15);
      await StorageService.setTodayChildUsedSeconds(14 * 60 + 59, now: now);
      expect(await StorageService.getTodayChildUsedSeconds(now: now), equals(899));
      expect(await StorageService.getActiveScheduleBlock(now: now), isNull);

      await StorageService.setTodayChildUsedSeconds(15 * 60, now: now);
      final dailyBlock = await StorageService.getActiveScheduleBlock(now: now);
      expect(dailyBlock?['reason'], equals('DAILY_TIME_LIMIT'));
      expect(dailyBlock?['windowLabel'], contains('15 / 15 mins'));

      // Reset clears today's usage and lifts DAILY_TIME_LIMIT block immediately
      await StorageService.resetTodayChildUsage(now: now);
      expect(await StorageService.getTodayChildUsedSeconds(now: now), equals(0));
      expect(await StorageService.getActiveScheduleBlock(now: now), isNull);

      // 2. Dedicated Child Session Countdown Timer
      final int endEpochMs = await StorageService.setChildSessionTimerMinutes(5, now: now);
      expect(endEpochMs, equals(now.add(const Duration(minutes: 5)).millisecondsSinceEpoch));
      expect(
        StorageService.getRemainingSessionSeconds(
          endEpochMs,
          now: now.add(const Duration(minutes: 1, seconds: 25)),
        ),
        equals(215),
      );
      expect(StorageService.formatCountdownMmSs(215), equals('03:35'));
      expect(StorageService.formatCountdownMmSs(0), equals('00:00'));

      // Still allowed 1 second before expiry
      expect(
        await StorageService.getActiveScheduleBlock(
          now: now.add(const Duration(minutes: 4, seconds: 59)),
        ),
        isNull,
      );

      // Locks with SESSION_TIME_UP at exact expiry
      final sessionBlock = await StorageService.getActiveScheduleBlock(
        now: now.add(const Duration(minutes: 5)),
      );
      expect(sessionBlock?['reason'], equals('SESSION_TIME_UP'));

      // Clearing session timer lifts the lock
      await StorageService.clearChildSessionTimer();
      expect(await StorageService.getChildSessionEndEpochMs(), equals(0));
      expect(
        await StorageService.getActiveScheduleBlock(
          now: now.add(const Duration(minutes: 5)),
        ),
        isNull,
      );
    });

    test('Posture sensitivity preset and dual-theme mode persist cleanly', () async {
      expect(await StorageService.getPostureSensitivity(), equals('balanced'));
      await StorageService.setPostureSensitivity('strict');
      expect(await StorageService.getPostureSensitivity(), equals('strict'));
      await StorageService.setPostureSensitivity('relaxed');
      expect(await StorageService.getPostureSensitivity(), equals('relaxed'));
      // Invalid value safely falls back to balanced
      await StorageService.setPostureSensitivity('invalid');
      expect(await StorageService.getPostureSensitivity(), equals('balanced'));

      expect(await StorageService.isLightThemeEnabled(), isFalse);
      await StorageService.setLightThemeEnabled(true);
      expect(await StorageService.isLightThemeEnabled(), isTrue);
      await StorageService.setLightThemeEnabled(false);
      expect(await StorageService.isLightThemeEnabled(), isFalse);
    });
  });
}

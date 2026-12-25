# PostureShield Kids (`v2.1.0+2011`)

**100% On-Device Android Posture & Eye-Distance Guardian with PIN-Locked Child Mode**

PostureShield Kids is a Final Year Project (FYP) combining **Flutter** and **Native Android Kotlin** to prevent tech-neck, slouching, lying-down viewing, and eye strain in real time—without ever recording or uploading camera frames.

> **100% Offline & Air-Gapped:** No `.env` file, backend server, or cloud API keys are required. The Android manifest intentionally omits `INTERNET` permission; all ML Kit vision inference, IMU sensor fusion, Text-to-Speech alerts, and salted SHA-256 PIN verification run strictly on-device.

---

## Core Capabilities

- **Background Camera + IMU Posture Engine:** CameraX (`2 FPS` throttled) + Google ML Kit Face Detection (largest-face tracking) fused with the Android Gravity/Accelerometer sensor to detect **Too Close**, **Too Far**, **Slouching / Tech Neck**, **Neck Tilted (Roll/Yaw)**, and **Lying Down**.
- **Orientation-Invariant Calibration & Hysteresis:** 10-frame trimmed-median baseline calibration normalized for Portrait & Landscape viewing, with enter/exit hysteresis deadbands and selectable **Relaxed / Balanced / Strict** sensitivity presets.
- **Full-Screen Posture Lockout & Auto-Unlock:** Configurable grace period (`2.5s` default; `2.5s / 5s / 7s / 10s / 15s`), haptic vibration, offline TTS guidance, and automatic unlock after `2.0s` (4 consecutive valid frames) of corrected posture. Manual dismiss is hidden during Child Mode.
- **PIN-Locked Child Mode Safe Zone:** Strict whitelist containment (PostureShield + `com.google.android.apps.youtube.kids`) with 4 built-in offline modules (Stories, Drawing Canvas, Math Puzzles, Offline TTS Nursery Songs) and transient `SystemUI`/Biometric filtering to prevent false kicks.
- **Wall-Clock Timers & Minute-Accurate Schedules:** Independent of the posture camera toggle—tracks wall-clock daily screen time (`child_used_seconds_<YYYY-MM-DD>`), dedicated Child Session Countdown (`Off / 5m / 15m / 30m / 60m / Custom`), minute-accurate Bedtime & Allowed Hours windows, Managed/Blocked Apps selector, and a `WindowManager` lock overlay with a built-in `0–9` Parent PIN keypad.
- **20-20-20 Eye Break Reminders:** Continuous screen-ON timer with a 20-second eye-rest overlay and offline voice prompt.
- **Dual Dark/Light Theme:** Medical Teal accent (`#14B8A6` Dark / `#0D9488` Light) persisted offline with a live header toggle.

---

## Tech Stack & Prerequisites

### Tech Stack
| Layer | Technologies |
| :--- | :--- |
| **UI & State** | Flutter (Material 3), Dart SDK `>=3.0.0 <4.0.0`, `fl_chart`, `shared_preferences`, `flutter_secure_storage`, `local_auth`, `flutter_tts`, `permission_handler` |
| **Native Android** | Kotlin (JVM 17), AndroidX CameraX `1.3.4`, Google ML Kit Face Detection `16.1.6`, `SensorManager` (Gravity/Accelerometer), `ForegroundService` (`camera`), `WindowManager` (`TYPE_APPLICATION_OVERLAY`), `AccessibilityService`, Android `TextToSpeech` |

### Prerequisites
- **Flutter SDK** (with Dart `>=3.0.0 <4.0.0`)
- **Java Development Kit (JDK) 17**
- **Android SDK** (Android Studio / Command-Line Tools)
- **Physical Android Device** with a front-facing camera
  - Configured with `minSdk = 24` in `android/app/build.gradle.kts`, **tested & targeted for Android 10–15 (API 29–35)**
  - *(An emulator cannot accurately test front-camera posture calibration, IMU gravity tilt, or OEM overlay/accessibility behavior.)*

---

## Setup, Test, Run & Build Commands

No `.env` or API key configuration is needed. Clone the repository and run:

```bash
# 1. Install Flutter packages
flutter pub get

# 2. Run static analysis & all 17 unit/smoke tests
flutter analyze
flutter test

# 3. Run directly on a connected physical Android device (USB debugging enabled)
flutter run

# 4. Build lightweight split-per-ABI release APKs (arm64-v8a / armeabi-v7a / x86_64)
flutter build apk --release --split-per-abi
```

> **Single arm64 Release APK (for most modern Android phones):**
> ```bash
> flutter build apk --release --target-platform android-arm64
> ```
> Output path: `build/app/outputs/flutter-apk/app-release.apk` (or `app-arm64-v8a-release.apk` when using `--split-per-abi`).

---

## First-Time Android Setup Checklist

After installing the app on your Android phone:

1. **Default Parent PIN:** `1234` *(change anytime in **Parent Control → Settings → Change Parent PIN**; stored as a salted SHA-256 hash in `FlutterSecureStorage`).*
2. Open **Parent Control** (top-right shield icon on Monitor screen) → unlock with PIN `1234` or Fingerprint/Face ID → open the **Analytics** tab → grant all **4/4 System Safeguards**:
   - [x] **1. Camera & AI Vision** — required for front-camera posture & eye-distance tracking.
   - [x] **2. System Notifications** — required for Android 13+ Foreground Service status & break alerts.
   - [x] **3. Display Over Other Apps (Overlay)** — required for full-screen posture lockout, schedule/timer PIN keypad overlay, and 20-20-20 eye-break overlay.
   - [x] **4. Accessibility Service (`PostureShield`)** — required for Child Mode containment, YouTube Kids monitoring, and wall-clock screen-time enforcement.
3. Return to the **Monitor** screen, sit upright at a comfortable distance, and tap **Calibrate Posture Now**.

> **Reinstall Note:** Android automatically disables Accessibility Service whenever an APK is reinstalled or updated. Always verify **4/4 Permissions Active** after installing a fresh build.

---

## Project Folder & File Map (33 Custom Source Files)

### Dart Application (`lib/` — 19 files)
| File | Responsibility |
| :--- | :--- |
| `lib/main.dart` | Entry point (`main()` → `PostureShieldApp`), offline TTS/theme/PIN init, initial screen routing |
| `lib/app_theme.dart` | Dual Dark/Light theme tokens (`AppPalette`), `ThemeController`, frosted glass AppBar, cards, and segmented controls |
| `lib/onboarding_screen.dart` | 4-slide first-launch onboarding walkthrough |
| `lib/monitor_screen.dart` | Live 6-metric Sensor & Vision Telemetry HUD, face bounding-box painter, calibration UI, optional Kids Session launcher |
| `lib/parent_dashboard_screen.dart` | PIN/Biometric Parent Gateway + 3-tab Control Center (`Timers`, `Schedules` + Blocked Apps sheet, `Analytics` + Permissions) |
| `lib/settings_screen.dart` | Master camera toggle, Sensitivity presets, Grace Period (`2.5s–15s`), alerts, 20-20-20 toggle/preview, theme toggle, Change PIN |
| `lib/kids_hub_screen.dart` | PIN/Biometric-locked Child Mode hub with live `MM:SS` countdown hero card and schedule-guarded module cards |
| `lib/goals_screen.dart` | Posture streak, points, and unlockable badges screen |
| `lib/kids_modules/story_reader_screen.dart` | Offline interactive story reader |
| `lib/kids_modules/drawing_canvas_screen.dart` | Offline creative drawing canvas |
| `lib/kids_modules/math_puzzle_screen.dart` | Offline brain-training math puzzles |
| `lib/kids_modules/nursery_songs_screen.dart` | Offline TTS nursery songs player |
| `lib/storage_service.dart` | Salted FIPS 180-4 SHA-256 PIN auth, brute-force cooldown, minute-accurate schedule evaluator, settings/timer storage |
| `lib/app_blocker_service.dart` | `MethodChannel` bridge client (`com.example.safeguard/app_blocker`) + blocked-app list sync |
| `lib/analytics_service.dart` | Daily posture score history, active face sitting time, and 5-category violation counters |
| `lib/gamification_service.dart` | Daily streak calculation, points, and achievement badge logic |
| `lib/biometric_service.dart` | `local_auth` wrapper enforcing `biometricOnly: true` |
| `lib/voice_service.dart` | Offline Flutter TTS helper with cooldown throttling |
| `lib/overlay_service.dart` | Overlay permission check/request wrapper |

### Native Android Kotlin (`android/app/src/main/kotlin/com/example/posture_monitor/` — 11 files)
| File | Responsibility |
| :--- | :--- |
| `MainActivity.kt` | `MethodChannel` & `EventChannel` router, app launcher, manageable apps discovery |
| `PostureMonitoringService.kt` | CameraX `2 FPS` foreground service, ML Kit largest-face tracking, IMU gravity/tilt fusion, trimmed-median calibration, hysteresis, lockout overlay, vibration & offline TTS |
| `AppBlockerAccessibilityService.kt` | 1-second parental enforcement loop, Child Mode strict whitelist, transient `SystemUI`/Biometric filter, Screen ON/OFF receiver |
| `ScreenTimeTracker.kt` | Wall-clock (`SystemClock.elapsedRealtime()`) daily child screen-time counter with 15s & screen-OFF persistence |
| `ScheduleEvaluator.kt` | Single-source Kotlin evaluator for Session Timer, Daily Limit, Bedtime, and Allowed Window |
| `ScheduleLockOverlayManager.kt` | Full-screen `WindowManager` lock overlay with built-in `0–9` Parent PIN keypad, offline SHA-256 check, and `+15m`/`+30m`/Reset/Exit actions |
| `EyeBreakOverlayManager.kt` | 20-20-20 continuous screen-ON timer + 20-second countdown overlay with offline TTS |
| `ServiceHelper.kt` | Android 14+ camera FGS permission checks and safe service startup/restart management |
| `BlockerActivity.kt` | Fallback lockout activity used only when `SYSTEM_ALERT_WINDOW` permission is not granted |
| `BootReceiver.kt` | Restarts monitoring cleanly after device reboot when permissions and settings allow |
| `ServiceRestartReceiver.kt` | Handles scheduled service restart broadcasts when monitoring is enabled |

### Automated Tests (`test/` — 3 files, 17 passing tests)
- `test/storage_service_test.dart` — Salted SHA-256 PIN verification, violation counters, warning delay ms fallback, minute-accurate schedules, daily limit/session countdown, sensitivity & dual-theme persistence.
- `test/app_blocker_service_test.dart` — Default blocked packages, toggle/CSV persistence, own-package immunity, temporary unlocks, 20-20-20 toggle persistence.
- `test/widget_test.dart` — `PostureMonitorApp` smoke test.

---

## Teammate Onboarding & FYP Defense

See **[TEAM_GUIDE.md](TEAM_GUIDE.md)** for the end-to-end architecture flow, Flutter ↔ Kotlin channel contract, 3-minute live demo script, and 3-member viva role split.

# PostureShield Kids — FYP Team Guide (`Hayat`, `Yahya` & Lead)

This guide is designed so **Hayat** and **Yahya** can clone the repository, understand the full architecture in under 20 minutes, run a smooth 3-minute live FYP demo, and confidently answer examiner questions during viva defense.

---

## 1. End-to-End Application Flow

```text
App Launch (lib/main.dart)
  ├─ Initializes offline VoiceService, dual-theme ThemeController, and salted SHA-256 PIN sync
  ├─ Routes to OnboardingScreen (first launch), KidsHubScreen (if Child Mode was active), or MonitorScreen
  └─ MainActivity.kt registers MethodChannel & EventChannel + calls ServiceHelper.startAllSafely()

Posture Detection Pipeline (PostureMonitoringService.kt — Camera Foreground Service)
  ├─ CameraX ImageAnalysis (front camera, STRATEGY_KEEP_ONLY_LATEST, throttled to 2 FPS / 500ms)
  ├─ Google ML Kit Face Detection → picks largest face (bounding box area) to ignore background people
  ├─ Android SensorManager (TYPE_GRAVITY / TYPE_ACCELEROMETER) → computes downward phone tilt + lying-down state
  ├─ Calibration: 10 centered frames → Trimmed Median baseline (orientation-invariant face ratio, roll, pitch, phone tilt)
  ├─ Classification with Sensitivity Preset (Relaxed / Balanced / Strict) + Enter/Exit Hysteresis Deadbands:
  │     1. TOO_CLOSE       2. TOO_FAR       3. LYING_DOWN       4. SLOUCHING (Tech Neck)       5. NECK_TILTED (Roll/Yaw)
  ├─ Grace Period (default 2.5s = 5 bad frames) → triggers WindowManager Lockout Overlay + Vibration + Offline TTS
  │     • Auto-unlocks after 2.0s (4 consecutive valid frames) to prevent flicker
  │     • Manual dismiss button is hidden (View.GONE) during Child Mode
  ├─ Screen-OFF BroadcastReceiver unbinds camera & IMU sensors automatically to save battery
  └─ Streams live metrics every 500ms via EventChannel → MonitorScreen HUD + AnalyticsService + GamificationService

Parental Control & Child Mode Pipeline (AppBlockerAccessibilityService.kt — Independent of Posture Camera)
  ├─ Filters transient system events (com.android.systemui, BiometricPrompt, volume panels, GMS, IMEs) → zero false kicks
  ├─ 1-Second Background Loop:
  │     ├─ ScreenTimeTracker.kt → wall-clock (SystemClock.elapsedRealtime()) counter in child_used_seconds_<YYYY-MM-DD>
  │     ├─ EyeBreakOverlayManager.kt → 20-20-20 continuous screen-ON timer → 20s countdown overlay + offline TTS
  │     ├─ Child Mode Containment → redirects any non-whitelisted app back to KidsHubScreen (only own app + YouTube Kids allowed)
  │     └─ ScheduleEvaluator.kt → checks in priority order:
  │           1) SESSION_TIME_UP (child_session_end_epoch_ms)
  │           2) DAILY_TIME_LIMIT (child_used_seconds >= daily_limit_minutes * 60)
  │           3) BEDTIME (minute-accurate, supports overnight wrap-around e.g. 22:00–07:00)
  │           4) OUTSIDE_ALLOWED_HOURS (minute-accurate, supports same-hour windows e.g. 12:05–12:15)
  └─ On any block → ScheduleLockOverlayManager.kt draws TYPE_APPLICATION_OVERLAY with built-in 0–9 Parent PIN keypad
        • Verifies salted SHA-256 PIN offline (5-attempt / 30s lockout)
        • Parent Actions: +15m / +30m Override, Reset Today's Usage / End Session, or Exit to ParentDashboardScreen
```

---

## 2. Flutter ↔ Kotlin Platform Channel Contract

### A. `MethodChannel("com.example.safeguard/app_blocker")`
Defined in `android/app/src/main/kotlin/com/example/posture_monitor/MainActivity.kt` and called from `lib/app_blocker_service.dart`:

| Category | Method Name | Arguments | Returns | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| **Permissions** | `checkOverlayPermission` / `requestOverlayPermission` | — | `bool` | Check or open Android Display Over Other Apps settings |
| | `checkAccessibilityPermission` / `openAccessibilitySettings` | — | `bool` | Check or open Android Accessibility settings |
| **Posture Service** | `startPostureMonitoringService` / `stopPostureMonitoringService` | — | `bool` | Start/stop camera FGS without affecting parental timers |
| | `pauseNativeCamera` / `resumeNativeCamera` | — | `bool` | Pause/resume CameraX + IMU sensors |
| | `triggerCalibration` | — | `bool` | Start 10-frame trimmed-median baseline calibration |
| | `isPostureMonitoringServiceRunning` | — | `bool` | Query live service state |
| | `resetLockoutState` | — | `bool` | Clear posture lockout with 4s grace cooldown |
| | `updatePostureSettings` | `warningDelayMs`, `vibrationEnabled`, `voiceAlertEnabled`, `fullScreenLockoutEnabled`, `sensitivity` | `bool` | Live-sync Settings changes to running Kotlin service |
| | `showFloatingBubble` / `hideFloatingBubble` | — | `bool` | Toggle floating posture status indicator |
| **Schedules & Timers** | `showScheduleLockOverlay` / `dismissScheduleLockOverlay` | `reason`, `windowLabel` | `bool` | Show/dismiss native `WindowManager` PIN lockout overlay |
| | `setParentAuthenticatedSession` | `active` (`bool`) | `bool` | Pause child screen-time & locks while parent is in Dashboard/Settings |
| | `getTodayUsedSeconds` / `resetTodayUsage` | — | `Long` / `bool` | Read live wall-clock child usage or reset today's counter to `0` |
| | `setDailyLimitMinutes` | `minutes` (`int`) | `bool` | Sync daily screen-time limit immediately to Kotlin |
| | `setChildSessionTimer` / `getChildSessionEndEpochMs` | `durationMinutes` (`int`, `0` = Off) | `Long` | Start/clear Child Session countdown epoch timestamp |
| | `tickScreenTimeFallback` | — | `Long` | Fallback tick inside `KidsHubScreen` if Accessibility is inactive |
| **Eye Break & Apps** | `setBreakRemindersEnabled` / `triggerEyeBreakNow` | `enabled` (`bool`) | `bool` | Sync 20-20-20 Eye Break toggle or trigger 20s preview overlay |
| | `setBlockedAppsList` / `getManageableApps` | `packages` (`List<String>`) | `bool` / `List<Map>` | Sync restricted app packages & query curated + installed apps |
| **Navigation** | `consumeOpenParentDashboardPending` | — | `bool` | Routes app directly to unlocked `ParentDashboardScreen` after overlay PIN exit |
| | `bringAppToFront` / `openApp` | `package`, `fallbackUrl` | `bool` | Launch YouTube Kids (or Play Store fallback) / bring app to foreground |

### B. `EventChannel("com.example.safeguard/posture_metrics")`
Emitted every `500 ms` from `PostureMonitoringService.kt` → listened by `lib/monitor_screen.dart`:
- `postureScore` (`int`, 0–100), `distanceRatio` (`double`), `tiltAngle` (`double`, Roll °), `pitchAngle` (`double`, °), `phoneTiltDeg` (`double`, IMU °), `sensitivity` (`String`), `violationType` (`String`), `isLyingDown` (`bool`), `isLockedOut` (`bool`), `postureWarning` (`bool`), `distanceWarning` (`bool`), `hasFace` (`bool`), `faceLeft` / `faceTop` / `faceWidthRel` / `faceHeightRel` / `headYaw` / `headRoll` / `headPitch`, `isCalibrated` (`bool`), `isManualCalibrating` (`bool`), `calibrationProgress` / `calibrationRequired` / `calibrationMessage`, `serviceRunning` (`bool`).

---

## 3. Top 5 Core Files to Study First

1. **`android/app/src/main/kotlin/com/example/posture_monitor/PostureMonitoringService.kt`**
   - *Read this to explain:* 2 FPS CameraX pipeline, largest-face selection, orientation-invariant distance normalization, IMU phone-tilt + head-pitch Tech Neck fusion, trimmed-median calibration, hysteresis thresholds, and 2.0s auto-unlock.
2. **`android/app/src/main/kotlin/com/example/posture_monitor/AppBlockerAccessibilityService.kt`**
   - *Read this to explain:* Strict Child Mode app whitelist, `com.android.systemui`/Biometric transient filtering, why parental timers keep working when the posture camera is OFF, and how the 1-second loop coordinates all timers and schedules.
3. **`android/app/src/main/kotlin/com/example/posture_monitor/ScheduleLockOverlayManager.kt`**
   - *Read this to explain:* Why `WindowManager` (`TYPE_APPLICATION_OVERLAY`) works reliably over YouTube Kids on Android 12–15 OEMs (where background `startActivity` is blocked), custom `0–9` PIN keypad without soft keyboard, offline salted SHA-256 verification, and parent overrides.
4. **`android/app/src/main/kotlin/com/example/posture_monitor/MainActivity.kt` & `lib/app_blocker_service.dart`**
   - *Read these to explain:* How Flutter UI controls communicate live with native Android background services over `MethodChannel` and `EventChannel`.
5. **`lib/monitor_screen.dart` & `lib/parent_dashboard_screen.dart`**
   - *Read these to explain:* Live 6-metric telemetry HUD, dual-theme UI architecture (`lib/app_theme.dart`), PIN/Biometric gateway (`lib/storage_service.dart`), 3-tab Parent Control Center, and category-wise daily violation analytics.

---

## 4. 3-Minute Live FYP Demo Script

**Before stepping up to examiners (30-second prep):**
- Verify **Parent Control → Analytics → 4/4 Permissions Active** (Camera, Notifications, Overlay, Accessibility).
- Tap **Reset Today's Usage** so daily counters start clean (`0m`).
- Verify **Settings → Grace Period = `2.5s`** and **Sensitivity = `Balanced`**.

| Time | Demo Step | Exact Action | What Examiners See |
| :--- | :--- | :--- | :--- |
| **0:00 – 0:35** | **1. Calibration & Live Telemetry** | Open **Monitor** screen → sit upright → tap **Calibrate Posture Now** (~5s). | 10-frame trimmed-median progress bar completes; HUD displays live Score, Head Pitch, Neck Roll, Eye Distance (`1.00x Optimal`), Phone Tilt, and `Upright`. |
| **0:35 – 1:15** | **2. Posture Lockout & Auto-Unlock** | Bring phone close to face (or tilt phone down into lap / lie back) and hold for `2.5s`. Then sit upright for `2.0s`. | Full-screen lockout overlay triggers with specific corrective message + vibration + offline voice. Holding good posture for 2s auto-dismisses it cleanly; **Analytics** tab logs the exact violation category. |
| **1:15 – 1:55** | **3. Child Mode Containment** | Tap **Kids Zone** → enter **`1`** in Custom Minutes → tap **Enter Kids Zone** → open **YouTube Kids**. Press Volume keys, then try pressing Home / opening Chrome. | Live `MM:SS` countdown badge ticks at top of Kids Hub. Volume keys do NOT false-kick, while Home/Chrome immediately redirects back to Kids Safe Zone. Note that manual posture dismiss is hidden in Child Mode. |
| **1:55 – 2:35** | **4. Session Time's Up + Built-in PIN Keypad** | Stay inside YouTube Kids or Kids Hub until the 1-minute countdown hits `00:00`. Tap **Parent Unlock** → enter PIN `1234` on built-in `0–9` keypad. | Full-screen **"Session Time's Up!"** overlay blocks YouTube Kids directly. Parent unlocks without Android keyboard and sees `+15m`, `+30m`, `Reset / Unlock`, and `Exit Child Mode / Open Parent Dashboard`. |
| **2:35 – 3:00** | **5. 20-20-20 Eye Break & Theme Polish** | Open **Parent Control → Settings** → tap **Preview 20s Eye Break**, then toggle the **Sun/Moon** theme switch. | 20-second eye-rest countdown overlay + offline voice prompt fires live; dual Dark/Light Medical Teal interface switches smoothly. |

---

## 5. Suggested 3-Member Viva & Presentation Role Split

Divide ownership cleanly among the 3 team members (**Lead**, **Hayat**, and **Yahya**):

### Role 1 — Computer Vision, ML Kit & IMU Sensor Fusion
- **Primary File:** `PostureMonitoringService.kt`
- **Key Viva Talking Points:**
  - Why **CameraX `2 FPS` (`500ms`)** + Screen-OFF camera unbinding achieves low battery drain and zero thermal throttling.
  - How **normalized face ratio (`max(w,h) / min(frameW, frameH)`)** makes distance detection orientation-invariant across Portrait and Landscape YouTube Kids.
  - Why **Camera Head Pitch + IMU Gravity Phone Tilt fusion** solves the "lap viewing / Tech Neck" blind spot that camera-only apps miss.
  - Why **trimmed-median calibration**, **Roll vs. Yaw separation**, and **enter/exit hysteresis deadbands** eliminate false positives and flicker.
  - **100% Privacy:** Frames stay strictly in RAM and are closed immediately (`imageProxy.close()`); zero storage or network transmission.

### Role 2 — Android Systems, Accessibility Lockdown, Timers & Overlays
- **Primary Files:** `AppBlockerAccessibilityService.kt`, `ScheduleLockOverlayManager.kt`, `ScheduleEvaluator.kt`, `ScreenTimeTracker.kt`, `EyeBreakOverlayManager.kt`
- **Key Viva Talking Points:**
  - Why parental controls are **decoupled** from the Posture Camera ON/OFF toggle (`AppBlockerAccessibilityService` runs independently).
  - Why **`WindowManager` (`TYPE_APPLICATION_OVERLAY`)** with a built-in `0–9` keypad is used instead of background `startActivity` (which Android 12–15 OEMs block).
  - How **transient package filtering** (`com.android.systemui`, BiometricPrompt, volume panels, IMEs) prevents false kicks during Child Mode.
  - Why **wall-clock tracking (`SystemClock.elapsedRealtime()`)** replaced ML Kit face-time for daily limits (accurate even in dim light or when the child shifts out of frame).
  - How minute-accurate `ScheduleEvaluator` handles same-hour (`12:05–12:15`) and overnight wrap-around (`22:00–07:00`) ranges.

### Role 3 — Flutter UI, Salted SHA-256 Security, Biometrics & Analytics
- **Primary Files:** `main.dart`, `monitor_screen.dart`, `parent_dashboard_screen.dart`, `settings_screen.dart`, `storage_service.dart`, `kids_hub_screen.dart`, `app_theme.dart`
- **Key Viva Talking Points:**
  - **Zero-trust Parent Gateway:** FIPS 180-4 salted SHA-256 PIN hashing in `FlutterSecureStorage`, 5-attempt / 30-second brute-force lockout shared across Dart & Kotlin, and `biometricOnly: true`.
  - **Child Mode Persistence:** `is_kids_mode_active` persists across Recents swipes and cold restarts—only PIN or Biometric verification can deactivate it.
  - **Live Telemetry & Analytics:** 500ms `EventChannel` streaming to `MonitorScreen`, real-time 5-category violation breakdown + `fl_chart` daily trend (with clean empty state, zero fake data).
  - **Dual-Theme Design System & Offline Child Modules:** Consistent Medical Teal Dark/Light tokens (`app_theme.dart`) + 4 offline educational modules (`lib/kids_modules/`) requiring zero internet.

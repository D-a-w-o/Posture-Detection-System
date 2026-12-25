package com.example.posture_monitor

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.PixelFormat
import android.hardware.SensorManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.Gravity
import android.view.OrientationEventListener
import android.view.Surface
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import androidx.camera.core.CameraSelector
import androidx.camera.core.ExperimentalGetImage
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.face.Face
import com.google.mlkit.vision.face.FaceDetection
import com.google.mlkit.vision.face.FaceDetector
import com.google.mlkit.vision.face.FaceDetectorOptions
import io.flutter.plugin.common.EventChannel
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

private data class SensitivityThresholds(
    val closeEnter: Float,
    val closeExit: Float,
    val farEnter: Float,
    val farExit: Float,
    val rollEnter: Float,
    val rollExit: Float,
    val pitchEnter: Float,
    val pitchExit: Float,
    val yawEnter: Float,
    val yawExit: Float
)

enum class PostureViolationType {
    NONE,
    TOO_CLOSE,
    TOO_FAR,
    SLOUCHING,
    NECK_TILTED,
    LYING_DOWN
}

class PostureMonitoringService : Service(), LifecycleOwner {

    companion object {
        private const val TAG = "PostureMonitoringSvc"
        private const val CHANNEL_ID = "posture_monitoring_service_channel"
        private const val NOTIFICATION_ID = 2002
        private const val RESTART_REQUEST_CODE = 3001

        const val ACTION_PAUSE_CAMERA = "com.example.posture_monitor.PAUSE_CAMERA"
        const val ACTION_RESUME_CAMERA = "com.example.posture_monitor.RESUME_CAMERA"

        @Volatile
        var isServiceRunning = false

        @Volatile
        var instance: PostureMonitoringService? = null

        @Volatile
        var eventSink: EventChannel.EventSink? = null

        fun startService(context: Context) {
            if (!ServiceHelper.canStartCameraForegroundService(context)) return
            try {
                val intent = Intent(context, PostureMonitoringService::class.java)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (e: Throwable) {
                Log.e(TAG, "Failed to start PostureMonitoringService: ${e.message}", e)
            }
        }

        fun stopService(context: Context) {
            ServiceHelper.setMonitoringEnabled(context, false)
            try {
                val intent = Intent(context, PostureMonitoringService::class.java)
                context.stopService(intent)
            } catch (e: Exception) {
                Log.e(TAG, "Error stopping PostureMonitoringService: ${e.message}", e)
            }
        }

        fun pauseCamera(context: Context) {
            try {
                val intent = Intent(context, PostureMonitoringService::class.java).apply {
                    action = ACTION_PAUSE_CAMERA
                }
                context.startService(intent)
            } catch (e: Throwable) {
                Log.e(TAG, "Error pausing camera: ${e.message}", e)
            }
        }

        fun resumeCamera(context: Context) {
            if (!ServiceHelper.canStartCameraForegroundService(context)) return
            try {
                val intent = Intent(context, PostureMonitoringService::class.java).apply {
                    action = ACTION_RESUME_CAMERA
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (e: Throwable) {
                Log.e(TAG, "Error resuming camera: ${e.message}", e)
            }
        }

        fun triggerManualCalibration(context: Context) {
            val svc = instance
            if (svc != null) {
                svc.startManualCalibration()
            } else {
                startService(context)
            }
        }

        fun resetLockoutState() {
            instance?.resetLockoutState()
        }

        fun dismissLockoutOverlayIfShowing() {
            instance?.dismissNativeLockoutOverlay()
        }

        fun showFloatingBubble(context: Context) {
            instance?.showFloatingBubble()
        }

        fun hideFloatingBubble(context: Context) {
            instance?.hideFloatingBubble()
        }

        fun updateSettings(
            context: Context,
            warningDelayMs: Long?,
            vibrationEnabled: Boolean?,
            voiceAlertEnabled: Boolean?,
            fullScreenLockoutEnabled: Boolean?,
            sensitivity: String? = null
        ) {
            try {
                val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                val editor = prefs.edit()
                if (warningDelayMs != null) {
                    editor.putLong("flutter.warning_delay_ms", warningDelayMs)
                }
                if (vibrationEnabled != null) {
                    editor.putBoolean("flutter.vibration_alerts_enabled", vibrationEnabled)
                }
                if (voiceAlertEnabled != null) {
                    editor.putBoolean("flutter.sound_alerts_enabled", voiceAlertEnabled)
                }
                if (fullScreenLockoutEnabled != null) {
                    editor.putBoolean("flutter.black_screen_lock_enabled", fullScreenLockoutEnabled)
                }
                if (!sensitivity.isNullOrEmpty()) {
                    editor.putString("flutter.posture_sensitivity", sensitivity)
                }
                editor.apply()
            } catch (e: Exception) {
                Log.e(TAG, "Error saving updated settings in companion: ${e.message}")
            }
            instance?.applyUpdatedSettings(
                warningDelayMs,
                vibrationEnabled,
                voiceAlertEnabled,
                fullScreenLockoutEnabled,
                sensitivity
            )
        }
    }

    override val lifecycle: LifecycleRegistry = LifecycleRegistry(this)
    private val mainHandler = Handler(Looper.getMainLooper())
    private var windowManager: WindowManager? = null
    private var lockoutOverlayView: View? = null
    private var floatingBubbleView: View? = null
    private var cameraProvider: ProcessCameraProvider? = null
    private var faceDetector: FaceDetector? = null
    private var imageAnalysis: ImageAnalysis? = null
    private var orientationEventListener: OrientationEventListener? = null
    private var screenStateReceiver: android.content.BroadcastReceiver? = null
    private var isScreenInteractive = true
    private var currentDeviceRotation: Int = Surface.ROTATION_0
    private val cameraExecutor = Executors.newSingleThreadExecutor()
    private var cameraPaused = false

    // Frame Ingestion Throttling & Power Optimization
    private var lastFrameProcessedTimeMs = 0L
    private val frameThrottleIntervalMs = 500L // Process 2 frames per second for fast 3-5s response

    // Face Posture Points & Metrics State
    private var hasFace = false
    private var lastFaceLeft = 0f
    private var lastFaceTop = 0f
    private var lastFaceWidth = 0f
    private var lastFaceHeight = 0f
    private var lastHeadYaw = 0f
    private var lastHeadRoll = 0f
    private var lastHeadPitch = 0f

    // Manual Calibration State (Thread-Safe Synchronized Lists)
    private var isCalibrated = false
    private var isManualCalibrating = false
    private var calibrationFrameCount = 0
    private val requiredCalibrationFrames = 10 // 10 frames * 0.5s = 5 seconds total calibration
    private var calibrationMessage = "Sit up straight and tap Calibrate"
    private val calibFaceWidths = java.util.Collections.synchronizedList(mutableListOf<Float>())
    private val calibFaceNorms = java.util.Collections.synchronizedList(mutableListOf<Float>())
    private val calibTilts = java.util.Collections.synchronizedList(mutableListOf<Float>())
    private val calibPitches = java.util.Collections.synchronizedList(mutableListOf<Float>())
    private val calibPhoneTilts = java.util.Collections.synchronizedList(mutableListOf<Float>())

    private var baselineFaceWidth: Float? = null
    private var baselineFaceNorm: Float? = null
    private var baselineTilt: Float? = null
    private var baselinePitch: Float? = null
    private var baselinePhoneTiltDeg: Float = 15f

    private var badPostureFrames = 0
    private var closeDistanceFrames = 0
    private var consecutiveGoodFrames = 0
    private val requiredGoodFramesToUnlock = 4 // 4 frames * 0.5s = 2.0 seconds continuous valid posture to auto-unlock
    private var currentViolationType: PostureViolationType = PostureViolationType.NONE
    private var lockedViolationType: PostureViolationType = PostureViolationType.NONE

    // Hysteresis flags to eliminate boundary flicker between good and violation states
    private var activeTooClose = false
    private var activeTooFar = false
    private var activeNeckTilt = false
    private var activeSlouch = false

    // IMU Gravity / Accelerometer Sensor Fusion for Lying-Down & Tech-Neck Detection
    private var sensorManager: SensorManager? = null
    private var gravitySensor: android.hardware.Sensor? = null
    private var gravitySensorRegistered = false
    private var smoothGravityX = 0f
    private var smoothGravityY = 9.8f
    private var smoothGravityZ = 0f
    private var currentPhoneDownTiltDeg = 0f
    private var isLyingDown = false

    private val gravitySensorListener = object : android.hardware.SensorEventListener {
        override fun onSensorChanged(event: android.hardware.SensorEvent?) {
            if (event == null || event.values.size < 3) return
            smoothGravityX = smoothGravityX * 0.8f + event.values[0] * 0.2f
            smoothGravityY = smoothGravityY * 0.8f + event.values[1] * 0.2f
            smoothGravityZ = smoothGravityZ * 0.8f + event.values[2] * 0.2f

            // Compute phone downward tilt (0 deg = upright vertical at eye level, 90 deg = flat in lap)
            val inPlaneMag = hypot(smoothGravityX.toDouble(), smoothGravityY.toDouble()).coerceAtLeast(0.01)
            val screenUpZ = smoothGravityZ.coerceAtLeast(0f).toDouble()
            currentPhoneDownTiltDeg = Math.toDegrees(atan2(screenUpZ, inPlaneMag)).toFloat()

            // Supine overhead viewing: screen faces downward toward user lying on back (z < -6.2 m/s^2)
            val isSupineOverhead = smoothGravityZ < -6.2f
            // Sideways / flat bed viewing: phone held flat or steeply sideways with high head roll (> 18 deg)
            val isSidewaysBedViewing = (abs(smoothGravityZ) > 7.8f && abs(lastHeadRoll) > 18f) ||
                (abs(smoothGravityX) > 7.5f && abs(smoothGravityY) < 3.0f && abs(lastHeadRoll) > 22f)

            isLyingDown = isSupineOverhead || isSidewaysBedViewing
        }

        override fun onAccuracyChanged(sensor: android.hardware.Sensor?, accuracy: Int) {}
    }

    @Volatile
    private var warningDelayMs = 2500L
    @Volatile
    private var alertTriggerThreshold = 5 // Dynamically calculated: 2500ms / 500ms = 5 consecutive bad frames
    @Volatile
    private var vibrationEnabled = true
    @Volatile
    private var voiceAlertEnabled = true
    @Volatile
    private var fullScreenLockoutEnabled = true
    @Volatile
    private var postureSensitivity: String = "balanced" // "relaxed" | "balanced" | "strict"

    private var tts: android.speech.tts.TextToSpeech? = null
    private var isTtsReady = false
    private var lastTtsSpokenTimeMs = 0L
    private val ttsCooldownMs = 10_000L

    private var smoothFaceWidth: Float = 0f
    private var smoothFaceNorm: Float = 0f
    private var smoothRoll: Float = 0f
    private var smoothYaw: Float = 0f
    private var smoothTilt: Float = 0f
    private var smoothPitch: Float = 0f
    private var isLockedOut = false
    private var lockoutCooldownUntilMs = 0L
    private var postureScore = 100

    // Native Active Screen/Sitting Time Tracking (Only counts when face detected & screen ON)
    private var lastActiveFaceTimestampMs = 0L
    private var accumulatedActiveFaceMs = 0L

    override fun onCreate() {
        super.onCreate()
        instance = this
        lifecycle.handleLifecycleEvent(Lifecycle.Event.ON_CREATE)
        isServiceRunning = true
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        loadPostureSettingsFromPrefs()
        setupTextToSpeech()
        setupMLKitDetector()
        setupOrientationListener()
        setupGravitySensor()
        registerScreenStateReceiver()
        loadSavedCalibration()
        promoteToForeground()
        showFloatingBubble()
        startCameraXAnalysis()
        lifecycle.handleLifecycleEvent(Lifecycle.Event.ON_START)
        lifecycle.handleLifecycleEvent(Lifecycle.Event.ON_RESUME)
    }

    private fun computeRequiredBadFrames(delayMs: Long): Int {
        // Ceiling division guarantees continuous bad posture duration is >= warningDelayMs (e.g., 2500ms / 500ms = 5 frames)
        return ((delayMs + frameThrottleIntervalMs - 1L) / frameThrottleIntervalMs).toInt().coerceAtLeast(1)
    }

    private fun loadPostureSettingsFromPrefs() {
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val savedDelayMs = (prefs.all["flutter.warning_delay_ms"] as? Number)?.toLong()
            val legacyDelaySecs = (prefs.all["flutter.warning_duration_secs"] as? Number)?.toLong()
                ?: (prefs.all["flutter.warning_delay_secs"] as? Number)?.toLong()
            val resolvedDelayMs = when {
                savedDelayMs != null && savedDelayMs > 0L -> savedDelayMs
                legacyDelaySecs != null && legacyDelaySecs > 0L -> legacyDelaySecs * 1000L
                else -> 2500L
            }
            warningDelayMs = resolvedDelayMs.coerceIn(1000L, 60_000L)
            alertTriggerThreshold = computeRequiredBadFrames(warningDelayMs)

            vibrationEnabled = prefs.getBoolean("flutter.vibration_alerts_enabled", true)
            voiceAlertEnabled = prefs.getBoolean("flutter.sound_alerts_enabled", true)
            fullScreenLockoutEnabled = prefs.getBoolean("flutter.black_screen_lock_enabled", true)
            postureSensitivity = prefs.getString("flutter.posture_sensitivity", "balanced") ?: "balanced"
            Log.i(
                TAG,
                "Loaded posture settings: delay=${warningDelayMs}ms ($alertTriggerThreshold frames), sensitivity=$postureSensitivity, vibrate=$vibrationEnabled, voice=$voiceAlertEnabled, lock=$fullScreenLockoutEnabled"
            )
        } catch (e: Exception) {
            Log.e(TAG, "Error loading posture settings from prefs: ${e.message}")
        }
    }

    fun applyUpdatedSettings(
        delayMs: Long?,
        vibrate: Boolean?,
        voice: Boolean?,
        fullScreenLock: Boolean?,
        sensitivity: String? = null
    ) {
        if (delayMs != null) {
            warningDelayMs = delayMs.coerceIn(1000L, 60_000L)
            alertTriggerThreshold = computeRequiredBadFrames(warningDelayMs)
        }
        if (vibrate != null) {
            vibrationEnabled = vibrate
        }
        if (voice != null) {
            voiceAlertEnabled = voice
            if (!voice) {
                try { tts?.stop() } catch (_: Exception) {}
            }
        }
        if (fullScreenLock != null) {
            fullScreenLockoutEnabled = fullScreenLock
            if (!fullScreenLock && !isKidsModeActiveInPrefs() && isLockedOut) {
                dismissNativeLockoutOverlay()
            }
        }
        if (!sensitivity.isNullOrEmpty()) {
            postureSensitivity = sensitivity
            activeTooClose = false
            activeTooFar = false
            activeNeckTilt = false
            activeSlouch = false
        }
        Log.i(
            TAG,
            "Applied live posture settings update: delay=${warningDelayMs}ms ($alertTriggerThreshold frames), sensitivity=$postureSensitivity, vibrate=$vibrationEnabled, voice=$voiceAlertEnabled, lock=$fullScreenLockoutEnabled"
        )
    }

    private fun setupTextToSpeech() {
        try {
            tts = android.speech.tts.TextToSpeech(applicationContext) { status ->
                if (status == android.speech.tts.TextToSpeech.SUCCESS) {
                    try {
                        tts?.language = java.util.Locale.US
                        tts?.setPitch(1.0f)
                        tts?.setSpeechRate(0.95f)
                        isTtsReady = true
                    } catch (e: Exception) {
                        Log.w(TAG, "TTS configuration warning: ${e.message}")
                    }
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error initializing native TextToSpeech: ${e.message}")
        }
    }

    private fun shutdownTextToSpeech() {
        try {
            isTtsReady = false
            tts?.stop()
            tts?.shutdown()
            tts = null
        } catch (e: Exception) {
            Log.e(TAG, "Error shutting down TextToSpeech: ${e.message}")
        }
    }

    private fun isKidsModeActiveInPrefs(): Boolean {
        return try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.getBoolean("flutter.is_kids_mode_active", false)
        } catch (_: Exception) {
            false
        }
    }

    private fun setupGravitySensor() {
        try {
            sensorManager = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
            gravitySensor = sensorManager?.getDefaultSensor(android.hardware.Sensor.TYPE_GRAVITY)
                ?: sensorManager?.getDefaultSensor(android.hardware.Sensor.TYPE_ACCELEROMETER)
            registerGravitySensor()
        } catch (e: Exception) {
            Log.e(TAG, "Error setting up gravity/accelerometer sensor: ${e.message}")
        }
    }

    private fun registerGravitySensor() {
        if (gravitySensorRegistered || cameraPaused || !isScreenInteractive) return
        try {
            val sensor = gravitySensor ?: return
            sensorManager?.registerListener(
                gravitySensorListener,
                sensor,
                SensorManager.SENSOR_DELAY_NORMAL
            )
            gravitySensorRegistered = true
        } catch (e: Exception) {
            Log.e(TAG, "Error registering gravity sensor: ${e.message}")
        }
    }

    private fun unregisterGravitySensor() {
        if (!gravitySensorRegistered) return
        try {
            sensorManager?.unregisterListener(gravitySensorListener)
            gravitySensorRegistered = false
            isLyingDown = false
        } catch (e: Exception) {
            Log.e(TAG, "Error unregistering gravity sensor: ${e.message}")
        }
    }

    private fun registerScreenStateReceiver() {
        try {
            val powerManager = getSystemService(Context.POWER_SERVICE) as? android.os.PowerManager
            isScreenInteractive = powerManager?.isInteractive ?: true

            val filter = android.content.IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_SCREEN_ON)
            }
            screenStateReceiver = object : android.content.BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    when (intent?.action) {
                        Intent.ACTION_SCREEN_OFF -> {
                            Log.i(TAG, "Screen turned OFF — pausing CameraX and IMU sensor to save battery and privacy")
                            isScreenInteractive = false
                            unregisterGravitySensor()
                            releaseCamera()
                        }
                        Intent.ACTION_SCREEN_ON -> {
                            Log.i(TAG, "Screen turned ON — resuming CameraX and IMU sensor if monitoring active")
                            isScreenInteractive = true
                            if (!cameraPaused && ServiceHelper.isMonitoringEnabled(this@PostureMonitoringService)) {
                                registerGravitySensor()
                                startCameraXAnalysis()
                            }
                        }
                    }
                }
            }
            registerReceiver(screenStateReceiver, filter)
        } catch (e: Exception) {
            Log.e(TAG, "Error registering screen state receiver: ${e.message}")
        }
    }

    private fun unregisterScreenStateReceiver() {
        try {
            if (screenStateReceiver != null) {
                unregisterReceiver(screenStateReceiver)
                screenStateReceiver = null
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error unregistering screen state receiver: ${e.message}")
        }
    }

    private fun setupOrientationListener() {
        try {
            orientationEventListener = object : OrientationEventListener(this, SensorManager.SENSOR_DELAY_NORMAL) {
                override fun onOrientationChanged(orientation: Int) {
                    if (orientation == ORIENTATION_UNKNOWN) return
                    val newRotation = when (orientation) {
                        in 45..134 -> Surface.ROTATION_270
                        in 135..224 -> Surface.ROTATION_180
                        in 225..314 -> Surface.ROTATION_90
                        else -> Surface.ROTATION_0
                    }
                    if (newRotation != currentDeviceRotation) {
                        currentDeviceRotation = newRotation
                        try {
                            imageAnalysis?.targetRotation = newRotation
                        } catch (e: Exception) {
                            Log.w(TAG, "Failed to update targetRotation: ${e.message}")
                        }
                        if (lockoutOverlayView != null) {
                            dismissNativeLockoutOverlay()
                            showNativeLockoutOverlay()
                        }
                    }
                }
            }
            if (orientationEventListener?.canDetectOrientation() == true) {
                orientationEventListener?.enable()
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error setting up orientation listener: ${e.message}")
        }
    }

    fun resetLockoutState() {
        mainHandler.post {
            try {
                isLockedOut = false
                badPostureFrames = 0
                closeDistanceFrames = 0
                consecutiveGoodFrames = 0
                currentViolationType = PostureViolationType.NONE
                lockedViolationType = PostureViolationType.NONE
                activeTooClose = false
                activeTooFar = false
                activeNeckTilt = false
                activeSlouch = false
                smoothFaceWidth = 0f
                smoothFaceNorm = 0f
                smoothRoll = 0f
                smoothYaw = 0f
                smoothTilt = 0f
                smoothPitch = 0f
                lockoutCooldownUntilMs = System.currentTimeMillis() + 4000L // 4-second grace period
                updateLockoutStateInPrefs(false)
                dismissNativeLockoutOverlay()
                emitMetricsToFlutter()
                Log.i(TAG, "Lockout state cleanly reset with 4-second grace period")
            } catch (e: Exception) {
                Log.e(TAG, "Error resetting lockout state: ${e.message}", e)
            }
        }
    }

    private fun loadSavedCalibration() {
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val savedIsCalibrated = prefs.getBoolean("flutter.is_calibrated", false)
            val savedWidth = prefs.getFloat("flutter.baseline_face_width", 0f)
            val savedNorm = prefs.getFloat("flutter.baseline_face_norm", 0f)
            val savedTilt = prefs.getFloat("flutter.baseline_tilt", -1f)
            val savedPitch = prefs.getFloat("flutter.baseline_pitch", 0f)
            val savedPhoneTilt = prefs.getFloat("flutter.baseline_phone_tilt_deg", 15f)
            if (savedIsCalibrated && savedWidth > 0f && savedTilt >= 0f) {
                baselineFaceWidth = savedWidth
                baselineFaceNorm = if (savedNorm in 0.08f..0.95f) {
                    savedNorm
                } else {
                    (savedWidth / 480f).coerceIn(0.16f, 0.62f)
                }
                baselineTilt = savedTilt
                baselinePitch = savedPitch
                baselinePhoneTiltDeg = savedPhoneTilt.coerceIn(0f, 65f)
                isCalibrated = true
                calibrationMessage = "Posture Calibrated"
            } else {
                isCalibrated = false
                calibrationMessage = "Sit up straight and tap Calibrate"
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error loading saved calibration: ${e.message}")
        }
    }

    private fun saveCalibrationToPrefs(
        width: Float,
        norm: Float,
        tilt: Float,
        pitch: Float,
        phoneTiltDeg: Float
    ) {
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.edit()
                .putFloat("flutter.baseline_face_width", width)
                .putFloat("flutter.baseline_face_norm", norm)
                .putFloat("flutter.baseline_tilt", tilt)
                .putFloat("flutter.baseline_pitch", pitch)
                .putFloat("flutter.baseline_phone_tilt_deg", phoneTiltDeg)
                .putBoolean("flutter.is_calibrated", true)
                .apply()
        } catch (e: Exception) {
            Log.e(TAG, "Error saving calibration: ${e.message}")
        }
    }

    private fun computeTrimmedMedian(samples: List<Float>, fallback: Float): Float {
        if (samples.isEmpty()) return fallback
        val sorted = samples.sorted()
        return if (sorted.size >= 6) {
            sorted.subList(2, sorted.size - 2).average().toFloat()
        } else {
            sorted[sorted.size / 2]
        }
    }

    fun startManualCalibration() {
        isManualCalibrating = true
        calibrationFrameCount = 0
        synchronized(calibFaceWidths) { calibFaceWidths.clear() }
        synchronized(calibFaceNorms) { calibFaceNorms.clear() }
        synchronized(calibTilts) { calibTilts.clear() }
        synchronized(calibPitches) { calibPitches.clear() }
        synchronized(calibPhoneTilts) { calibPhoneTilts.clear() }
        isCalibrated = false
        activeTooClose = false
        activeTooFar = false
        activeNeckTilt = false
        activeSlouch = false
        calibrationMessage = "Hold phone at eye level and look straight..."
        emitMetricsToFlutter()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        promoteToForeground()

        when (intent?.action) {
            ACTION_PAUSE_CAMERA -> {
                cameraPaused = true
                unregisterGravitySensor()
                releaseCamera()
            }
            ACTION_RESUME_CAMERA -> {
                cameraPaused = false
                registerGravitySensor()
                startCameraXAnalysis()
            }
        }

        return START_STICKY
    }

    private fun getForegroundServiceTypes(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA
        } else {
            0
        }
    }

    private fun promoteToForeground() {
        try {
            createNotificationChannel()
            val notification = createNotification()
            val types = getForegroundServiceTypes()

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && types != 0) {
                startForeground(NOTIFICATION_ID, notification, types)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (e: Throwable) {
            Log.e(TAG, "startForeground failed safely: ${e.message}", e)
            try { stopSelf() } catch (_: Exception) {}
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "PostureShield Protection Channel",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Runs AI posture & eye distance monitoring continuously in status bar"
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
        }
    }

    private fun createNotification(): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val pendingIntent = PendingIntent.getActivity(
            this, 0, launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("🛡️ PostureShield Kids Active")
            .setContentText("Monitoring posture & screen distance for eye protection")
            .setSmallIcon(android.R.drawable.ic_menu_camera)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setContentIntent(pendingIntent)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    private fun setupMLKitDetector() {
        try {
            val options = FaceDetectorOptions.Builder()
                .setPerformanceMode(FaceDetectorOptions.PERFORMANCE_MODE_FAST)
                .setLandmarkMode(FaceDetectorOptions.LANDMARK_MODE_NONE)
                .setClassificationMode(FaceDetectorOptions.CLASSIFICATION_MODE_NONE)
                .build()
            faceDetector = FaceDetection.getClient(options)
        } catch (e: Exception) {
            Log.e(TAG, "Error setting up ML Kit FaceDetector: ${e.message}", e)
        }
    }

    private fun startCameraXAnalysis() {
        if (cameraPaused || !isScreenInteractive) return
        if (!ServiceHelper.hasCameraPermission(this)) return

        try {
            val cameraProviderFuture = ProcessCameraProvider.getInstance(this)
            cameraProviderFuture.addListener({
                try {
                    cameraProvider = cameraProviderFuture.get()

                    val cameraSelector = CameraSelector.Builder()
                        .requireLensFacing(CameraSelector.LENS_FACING_FRONT)
                        .build()

                    imageAnalysis = ImageAnalysis.Builder()
                        .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                        .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_YUV_420_888)
                        .setTargetRotation(currentDeviceRotation)
                        .build()

                    imageAnalysis?.setAnalyzer(cameraExecutor) { imageProxy ->
                        try {
                            processImageProxy(imageProxy)
                        } catch (e: Exception) {
                            try { imageProxy.close() } catch (_: Exception) {}
                        }
                    }

                    cameraProvider?.unbindAll()
                    imageAnalysis?.let { analysis ->
                        cameraProvider?.bindToLifecycle(this, cameraSelector, analysis)
                    }
                } catch (e: Throwable) {
                    Log.e(TAG, "CameraX binding failed: ${e.message}", e)
                }
            }, ContextCompat.getMainExecutor(this))
        } catch (e: Throwable) {
            Log.e(TAG, "Error initializing ProcessCameraProvider: ${e.message}", e)
        }
    }

    private fun releaseCamera() {
        try {
            cameraProvider?.unbindAll()
        } catch (e: Exception) {
            Log.e(TAG, "Error releasing camera: ${e.message}", e)
        }
    }

    @OptIn(ExperimentalGetImage::class)
    private fun processImageProxy(imageProxy: ImageProxy) {
        val currentTime = System.currentTimeMillis()
        if (currentTime - lastFrameProcessedTimeMs < frameThrottleIntervalMs) {
            imageProxy.close()
            return
        }
        lastFrameProcessedTimeMs = currentTime

        val mediaImage = imageProxy.image
        if (mediaImage == null) {
            imageProxy.close()
            return
        }

        try {
            val rotationDegrees = imageProxy.imageInfo.rotationDegrees
            val frameWidth = imageProxy.width
            val frameHeight = imageProxy.height
            val inputImage = InputImage.fromMediaImage(mediaImage, rotationDegrees)

            faceDetector?.process(inputImage)
                ?.addOnSuccessListener { faces ->
                    try {
                        // 1. Primary / Largest Face Tracking: select largest bounding box area
                        val primaryFace = faces.maxByOrNull {
                            it.boundingBox.width() * it.boundingBox.height()
                        }
                        if (primaryFace != null) {
                            handleFaceDetection(primaryFace, frameWidth, frameHeight)
                        } else {
                            hasFace = false
                            lastActiveFaceTimestampMs = 0L
                            if (isManualCalibrating) {
                                calibrationMessage = "Face not detected — hold phone at eye level"
                            }
                            // Pause violation timer when face is absent due to darkness/occlusion
                            emitMetricsToFlutter()
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error handling face detection: ${e.message}", e)
                    }
                }
                ?.addOnFailureListener {
                    hasFace = false
                    emitMetricsToFlutter()
                }
                ?.addOnCompleteListener {
                    try {
                        imageProxy.close()
                    } catch (_: Exception) {
                    }
                }
        } catch (e: Exception) {
            try {
                imageProxy.close()
            } catch (_: Exception) {
            }
        }
    }

    private fun trackActiveFaceSittingTime() {
        if (!isScreenInteractive) {
            lastActiveFaceTimestampMs = 0L
            return
        }
        val now = System.currentTimeMillis()
        if (lastActiveFaceTimestampMs > 0L) {
            val delta = now - lastActiveFaceTimestampMs
            if (delta in 1L..5000L) {
                accumulatedActiveFaceMs += delta
            }
        }
        lastActiveFaceTimestampMs = now

        if (accumulatedActiveFaceMs >= 60_000L) {
            accumulatedActiveFaceMs -= 60_000L
            incrementTodaySittingMinutesInPrefs()
        }
    }

    private fun incrementTodaySittingMinutesInPrefs() {
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val sdf = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US)
            val today = sdf.format(java.util.Date())
            val key = "flutter.sitting_minutes_$today"
            val currentMins = (prefs.all[key] as? Number)?.toLong() ?: 0L
            val updatedMins = currentMins + 1L
            prefs.edit().putLong(key, updatedMins).apply()
            Log.i(TAG, "Active sitting time incremented for $today: $updatedMins mins")
        } catch (e: Exception) {
            Log.e(TAG, "Error incrementing sitting time in prefs: ${e.message}")
        }
    }

    private fun getActiveThresholds(): SensitivityThresholds {
        return when (postureSensitivity) {
            "strict" -> SensitivityThresholds(
                closeEnter = 1.18f, closeExit = 1.12f,
                farEnter = 0.76f, farExit = 0.82f,
                rollEnter = 12f, rollExit = 8f,
                pitchEnter = 12f, pitchExit = 8f,
                yawEnter = 24f, yawExit = 18f
            )
            "relaxed" -> SensitivityThresholds(
                closeEnter = 1.32f, closeExit = 1.24f,
                farEnter = 0.64f, farExit = 0.70f,
                rollEnter = 20f, rollExit = 15f,
                pitchEnter = 20f, pitchExit = 15f,
                yawEnter = 34f, yawExit = 26f
            )
            else -> SensitivityThresholds(
                closeEnter = 1.25f, closeExit = 1.17f,
                farEnter = 0.70f, farExit = 0.76f,
                rollEnter = 15f, rollExit = 11f,
                pitchEnter = 15f, pitchExit = 11f,
                yawEnter = 28f, yawExit = 22f
            )
        }
    }

    private fun handleFaceDetection(face: Face, frameWidth: Int, frameHeight: Int) {
        hasFace = true
        trackActiveFaceSittingTime()

        val rawWidth = face.boundingBox.width().toFloat()
        val rawHeight = face.boundingBox.height().toFloat()
        val faceDimension = max(rawWidth, rawHeight)
        // Orientation-invariant normalized face ratio (identical in Portrait and Landscape)
        val frameMinDim = min(frameWidth, frameHeight).coerceAtLeast(1).toFloat()
        val normalizedFaceSize = (faceDimension / frameMinDim).coerceIn(0.05f, 1.5f)

        val headYaw = face.headEulerAngleY
        val headRoll = face.headEulerAngleZ
        val headPitch = face.headEulerAngleX
        val absRoll = abs(headRoll)
        val absYaw = abs(headYaw)

        // Calculate normalized face coordinates (0.0 to 1.0)
        lastFaceLeft = face.boundingBox.left.toFloat() / max(1, frameWidth)
        lastFaceTop = face.boundingBox.top.toFloat() / max(1, frameHeight)
        lastFaceWidth = faceDimension / max(1, frameWidth)
        lastFaceHeight = rawHeight / max(1, frameHeight)
        lastHeadYaw = headYaw
        lastHeadRoll = headRoll
        lastHeadPitch = headPitch

        smoothFaceWidth = if (smoothFaceWidth == 0f) faceDimension else (smoothFaceWidth * 0.65f + faceDimension * 0.35f)
        smoothFaceNorm = if (smoothFaceNorm == 0f) normalizedFaceSize else (smoothFaceNorm * 0.65f + normalizedFaceSize * 0.35f)
        smoothRoll = if (smoothRoll == 0f) absRoll else (smoothRoll * 0.65f + absRoll * 0.35f)
        smoothYaw = if (smoothYaw == 0f) absYaw else (smoothYaw * 0.65f + absYaw * 0.35f)
        smoothTilt = smoothRoll
        smoothPitch = if (smoothPitch == 0f) headPitch else (smoothPitch * 0.65f + headPitch * 0.35f)

        val isCentered = absYaw < 18f && absRoll < 16f
        val isSaneCalibDistance = normalizedFaceSize in 0.14f..0.72f

        if (isManualCalibrating) {
            if (isCentered && isSaneCalibDistance) {
                synchronized(calibFaceWidths) { calibFaceWidths.add(faceDimension) }
                synchronized(calibFaceNorms) { calibFaceNorms.add(normalizedFaceSize) }
                synchronized(calibTilts) { calibTilts.add(absRoll) }
                synchronized(calibPitches) { calibPitches.add(headPitch) }
                synchronized(calibPhoneTilts) { calibPhoneTilts.add(currentPhoneDownTiltDeg) }
                calibrationFrameCount++
                calibrationMessage = "Calibrating ($calibrationFrameCount/$requiredCalibrationFrames) — hold steady"

                if (calibrationFrameCount >= requiredCalibrationFrames) {
                    val robustWidth = synchronized(calibFaceWidths) { computeTrimmedMedian(calibFaceWidths, faceDimension) }
                    val robustNorm = synchronized(calibFaceNorms) { computeTrimmedMedian(calibFaceNorms, normalizedFaceSize) }
                    val robustTilt = synchronized(calibTilts) { computeTrimmedMedian(calibTilts, absRoll) }
                    val robustPitch = synchronized(calibPitches) { computeTrimmedMedian(calibPitches, headPitch) }
                    val robustPhoneTilt = synchronized(calibPhoneTilts) { computeTrimmedMedian(calibPhoneTilts, currentPhoneDownTiltDeg) }

                    baselineFaceWidth = robustWidth
                    baselineFaceNorm = robustNorm
                    baselineTilt = robustTilt
                    baselinePitch = robustPitch
                    baselinePhoneTiltDeg = robustPhoneTilt
                    isCalibrated = true
                    isManualCalibrating = false
                    calibrationMessage = "Posture Calibrated"
                    saveCalibrationToPrefs(robustWidth, robustNorm, robustTilt, robustPitch, robustPhoneTilt)
                    Log.i(TAG, "Robust calibration saved: norm=$robustNorm, roll=$robustTilt, pitch=$robustPitch, phoneTilt=$robustPhoneTilt")
                }
            } else if (!isSaneCalibDistance) {
                calibrationMessage = if (normalizedFaceSize > 0.72f) {
                    "Move phone slightly farther away to calibrate"
                } else {
                    "Bring phone slightly closer to calibrate"
                }
            } else {
                calibrationMessage = "Hold phone upright and look straight ahead"
            }
            emitMetricsToFlutter()
            return
        }

        // Do NOT auto-overwrite with hardcoded defaults until genuine calibration finishes
        if (!isCalibrated || baselineFaceNorm == null) {
            emitMetricsToFlutter()
            return
        }

        // Lockout Cooldown Guard (4 seconds post-dismissal grace period)
        if (System.currentTimeMillis() < lockoutCooldownUntilMs) {
            badPostureFrames = 0
            closeDistanceFrames = 0
            smoothFaceWidth = faceDimension
            smoothFaceNorm = normalizedFaceSize
            smoothRoll = absRoll
            smoothYaw = absYaw
            smoothTilt = absRoll
            smoothPitch = headPitch
            emitMetricsToFlutter()
            return
        }

        val baseNorm = baselineFaceNorm ?: return
        val baseRoll = baselineTilt ?: 0f
        val basePitch = baselinePitch ?: 0f
        val th = getActiveThresholds()

        val distRatio = (smoothFaceNorm / baseNorm).coerceIn(0.2f, 3.0f)
        activeTooClose = if (activeTooClose) distRatio > th.closeExit else distRatio > th.closeEnter
        activeTooFar = if (activeTooFar) distRatio < th.farExit else distRatio < th.farEnter
        val distanceViolation = activeTooClose || activeTooFar

        // Separate Neck Roll (tighter) from Head Yaw (wider tolerance so quick glances don't false-alert)
        val rollExceeded = if (activeNeckTilt) smoothRoll > (baseRoll + th.rollExit) else smoothRoll > (baseRoll + th.rollEnter)
        val yawExceeded = if (activeNeckTilt) smoothYaw > th.yawExit else smoothYaw > th.yawEnter
        activeNeckTilt = rollExceeded || yawExceeded

        // Camera Head Pitch + IMU Downward Phone Tilt Fusion (catches true "Tech Neck" looking down in lap)
        val pitchDeviation = abs(smoothPitch - basePitch)
        val phoneTiltDelta = (currentPhoneDownTiltDeg - baselinePhoneTiltDeg).coerceAtLeast(0f)
        val fusedTechNeckDeg = max(pitchDeviation, pitchDeviation * 0.6f + phoneTiltDelta * 0.75f)
        activeSlouch = if (activeSlouch) fusedTechNeckDeg > th.pitchExit else fusedTechNeckDeg > th.pitchEnter

        val lyingDownViolation = isLyingDown
        val postureViolation = lyingDownViolation || activeSlouch || activeNeckTilt

        currentViolationType = when {
            activeTooClose -> PostureViolationType.TOO_CLOSE
            activeTooFar -> PostureViolationType.TOO_FAR
            lyingDownViolation -> PostureViolationType.LYING_DOWN
            activeSlouch -> PostureViolationType.SLOUCHING
            activeNeckTilt -> PostureViolationType.NECK_TILTED
            else -> PostureViolationType.NONE
        }

        if (distanceViolation) {
            closeDistanceFrames++
            consecutiveGoodFrames = 0
        } else if (!isLockedOut) {
            closeDistanceFrames = 0
        }

        if (postureViolation) {
            badPostureFrames++
            consecutiveGoodFrames = 0
        } else if (!isLockedOut) {
            badPostureFrames = 0
        }

        postureScore = calculatePostureScore(distRatio, baseRoll, fusedTechNeckDeg, distanceViolation, postureViolation)

        val shouldLock = closeDistanceFrames >= alertTriggerThreshold || badPostureFrames >= alertTriggerThreshold

        if (shouldLock && !isLockedOut) {
            isLockedOut = true
            lockedViolationType = if (currentViolationType != PostureViolationType.NONE) {
                currentViolationType
            } else if (closeDistanceFrames >= alertTriggerThreshold) {
                PostureViolationType.TOO_CLOSE
            } else {
                PostureViolationType.SLOUCHING
            }
            consecutiveGoodFrames = 0
            updateLockoutStateInPrefs(true)
            triggerBackgroundLockout(lockedViolationType)
        } else if (isLockedOut) {
            if (!distanceViolation && !postureViolation) {
                consecutiveGoodFrames++
                if (consecutiveGoodFrames >= requiredGoodFramesToUnlock) {
                    isLockedOut = false
                    lockedViolationType = PostureViolationType.NONE
                    currentViolationType = PostureViolationType.NONE
                    consecutiveGoodFrames = 0
                    badPostureFrames = 0
                    closeDistanceFrames = 0
                    updateLockoutStateInPrefs(false)
                    dismissNativeLockoutOverlay()
                }
            } else {
                consecutiveGoodFrames = 0
            }
        }

        emitMetricsToFlutter()
    }

    private fun calculatePostureScore(
        distRatio: Float,
        baseRoll: Float,
        fusedTechNeckDeg: Float,
        distanceViolation: Boolean,
        postureViolation: Boolean
    ): Int {
        var score = 100.0
        val rollDiff = (smoothRoll - baseRoll).coerceAtLeast(0f)
        if (rollDiff > 5f) score -= (rollDiff - 5f) * 1.6

        if (fusedTechNeckDeg > 6f) score -= (fusedTechNeckDeg - 6f) * 1.6

        val distDev = abs(distRatio - 1.0f)
        if (distDev > 0.10f) score -= (distDev - 0.10f) * 110.0

        if (distanceViolation) score -= 14.0
        if (postureViolation) score -= 14.0

        return score.coerceIn(0.0, 100.0).toInt()
    }

    private fun emitMetricsToFlutter() {
        mainHandler.post {
            try {
                val baseNorm = baselineFaceNorm ?: 0f
                val distRatio = if (baseNorm > 0f && smoothFaceNorm > 0f) {
                    (smoothFaceNorm / baseNorm).toDouble()
                } else {
                    1.0
                }
                eventSink?.success(
                    mapOf(
                        "postureScore" to postureScore,
                        "faceWidth" to smoothFaceWidth.toDouble(),
                        "distanceRatio" to distRatio,
                        "tiltAngle" to smoothTilt.toDouble(),
                        "pitchAngle" to smoothPitch.toDouble(),
                        "phoneTiltDeg" to currentPhoneDownTiltDeg.toDouble(),
                        "sensitivity" to postureSensitivity,
                        "hasFace" to hasFace,
                        "faceLeft" to lastFaceLeft.toDouble(),
                        "faceTop" to lastFaceTop.toDouble(),
                        "faceWidthRel" to lastFaceWidth.toDouble(),
                        "faceHeightRel" to lastFaceHeight.toDouble(),
                        "headYaw" to lastHeadYaw.toDouble(),
                        "headRoll" to lastHeadRoll.toDouble(),
                        "headPitch" to lastHeadPitch.toDouble(),
                        "isCalibrated" to isCalibrated,
                        "isManualCalibrating" to isManualCalibrating,
                        "calibrationProgress" to calibrationFrameCount,
                        "calibrationRequired" to requiredCalibrationFrames,
                        "calibrationMessage" to calibrationMessage,
                        "isLockedOut" to isLockedOut,
                        "violationType" to (if (isLockedOut) lockedViolationType.name else currentViolationType.name),
                        "isLyingDown" to isLyingDown,
                        "distanceWarning" to (closeDistanceFrames >= alertTriggerThreshold || currentViolationType == PostureViolationType.TOO_CLOSE || currentViolationType == PostureViolationType.TOO_FAR),
                        "postureWarning" to (badPostureFrames >= alertTriggerThreshold || currentViolationType == PostureViolationType.SLOUCHING || currentViolationType == PostureViolationType.NECK_TILTED || currentViolationType == PostureViolationType.LYING_DOWN),
                        "serviceRunning" to isServiceRunning
                    )
                )
            } catch (e: Exception) {
                Log.e(TAG, "Error emitting metrics: ${e.message}", e)
            }
        }
    }

    private fun updateLockoutStateInPrefs(locked: Boolean) {
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.edit().putBoolean("flutter.is_locked_out", locked).apply()
        } catch (e: Exception) {
            Log.e(TAG, "Error updating prefs lockout state: ${e.message}", e)
        }
    }

    private fun triggerBackgroundLockout(violationType: PostureViolationType) {
        incrementViolationCategoryCountInPrefs(violationType)
        if (vibrationEnabled) {
            triggerVibrationFeedback()
        }
        if (voiceAlertEnabled) {
            speakPostureWarning(violationType)
        }
        if (fullScreenLockoutEnabled || isKidsModeActiveInPrefs()) {
            showNativeLockoutOverlay()
        }
    }

    private fun incrementViolationCategoryCountInPrefs(violationType: PostureViolationType) {
        val categorySuffix = when (violationType) {
            PostureViolationType.TOO_CLOSE -> "too_close"
            PostureViolationType.TOO_FAR -> "too_far"
            PostureViolationType.SLOUCHING -> "slouch"
            PostureViolationType.NECK_TILTED -> "neck_tilt"
            PostureViolationType.LYING_DOWN -> "lying_down"
            PostureViolationType.NONE -> return
        }
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val sdf = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US)
            val today = sdf.format(java.util.Date())
            val key = "flutter.violation_${categorySuffix}_$today"
            val currentCount = (prefs.all[key] as? Number)?.toLong() ?: 0L
            prefs.edit().putLong(key, currentCount + 1L).apply()
            Log.i(TAG, "Logged posture violation ($violationType) for $today: ${currentCount + 1L}")
        } catch (e: Exception) {
            Log.e(TAG, "Error logging violation category count: ${e.message}")
        }
    }

    private fun triggerVibrationFeedback() {
        try {
            val vibrator: android.os.Vibrator? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? android.os.VibratorManager
                vm?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as? android.os.Vibrator
            }

            if (vibrator?.hasVibrator() == true) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    val effect = android.os.VibrationEffect.createWaveform(
                        longArrayOf(0L, 180L, 100L, 180L),
                        -1
                    )
                    vibrator.vibrate(effect)
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(300L)
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error triggering vibration feedback: ${e.message}")
        }
    }

    private fun getCorrectiveMessageForViolation(
        violationType: PostureViolationType,
        isKidsMode: Boolean
    ): String {
        return when (violationType) {
            PostureViolationType.TOO_CLOSE ->
                if (isKidsMode) "📏 Screen is too close to your eyes! Hold the phone further away."
                else "📏 Screen is too close to your eyes! Hold the phone further away."
            PostureViolationType.TOO_FAR ->
                if (isKidsMode) "🔭 Screen is too far away! Bring the phone to a comfortable distance."
                else "🔭 Screen is too far away! Bring the phone to a comfortable distance."
            PostureViolationType.SLOUCHING ->
                if (isKidsMode) "🧘 Slouching detected! Sit up straight and lift the phone."
                else "🧘 Slouching detected! Sit up straight and lift the phone."
            PostureViolationType.NECK_TILTED ->
                if (isKidsMode) "⚠️ Neck tilted! Straighten your head and neck."
                else "⚠️ Neck tilted! Straighten your head and neck."
            PostureViolationType.LYING_DOWN ->
                if (isKidsMode) "🛏️ Lying down detected! Sit upright to protect your spine."
                else "🛏️ Lying down detected! Sit upright to protect your spine."
            PostureViolationType.NONE ->
                if (isKidsMode) "⚠️ Sit Straight & Hold Phone Away!"
                else "⚠️ Sit Up Straight & Maintain Safe Distance"
        }
    }

    private fun speakPostureWarning(violationType: PostureViolationType) {
        if (!isTtsReady) return
        val now = System.currentTimeMillis()
        if (now - lastTtsSpokenTimeMs < ttsCooldownMs) return
        lastTtsSpokenTimeMs = now

        try {
            val speechText = when (violationType) {
                PostureViolationType.TOO_CLOSE ->
                    "Screen is too close to your eyes. Hold the phone further away."
                PostureViolationType.TOO_FAR ->
                    "Screen is too far away. Bring the phone to a comfortable distance."
                PostureViolationType.SLOUCHING ->
                    "Slouching detected. Sit up straight and lift the phone."
                PostureViolationType.NECK_TILTED ->
                    "Neck tilted. Straighten your head and neck."
                PostureViolationType.LYING_DOWN ->
                    "Lying down detected. Sit upright to protect your spine."
                PostureViolationType.NONE ->
                    "Please sit up straight and hold the phone at a safe distance."
            }
            tts?.speak(
                speechText,
                android.speech.tts.TextToSpeech.QUEUE_FLUSH,
                null,
                "posture_alert_$now"
            )
        } catch (e: Exception) {
            Log.e(TAG, "Error speaking posture warning via TTS: ${e.message}")
        }
    }

    private fun showNativeLockoutOverlay() {
        if (lockoutOverlayView != null) return
        if (ScheduleLockOverlayManager.isShowing || EyeBreakOverlayManager.isShowing) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) return

        mainHandler.post {
            try {
                if (lockoutOverlayView != null || ScheduleLockOverlayManager.isShowing || EyeBreakOverlayManager.isShowing) return@post

                val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                val isKidsMode = prefs.getBoolean("flutter.is_kids_mode_active", false)
                val activeViolation = if (lockedViolationType != PostureViolationType.NONE) {
                    lockedViolationType
                } else {
                    currentViolationType
                }
                val correctivePromptText = getCorrectiveMessageForViolation(activeViolation, isKidsMode)

                val isLandscape = resources.configuration.orientation == android.content.res.Configuration.ORIENTATION_LANDSCAPE

                val mainLayout = LinearLayout(this).apply {
                    setBackgroundColor(android.graphics.Color.parseColor("#1E1B4B"))
                    if (isLandscape) {
                        orientation = LinearLayout.HORIZONTAL
                        gravity = Gravity.CENTER
                        setPadding(48, 32, 48, 32)

                        val emojiView = TextView(this@PostureMonitoringService).apply {
                            text = if (isKidsMode) "🦁" else "🧘"
                            textSize = 72f
                            gravity = Gravity.CENTER
                        }
                        addView(emojiView, LinearLayout.LayoutParams(
                            LinearLayout.LayoutParams.WRAP_CONTENT,
                            LinearLayout.LayoutParams.WRAP_CONTENT
                        ).apply {
                            rightMargin = 40
                        })

                        val rightColumn = LinearLayout(this@PostureMonitoringService).apply {
                            orientation = LinearLayout.VERTICAL
                            gravity = Gravity.CENTER_VERTICAL

                            addView(TextView(this@PostureMonitoringService).apply {
                                text = correctivePromptText
                                textSize = 20f
                                setTextColor(android.graphics.Color.WHITE)
                                typeface = android.graphics.Typeface.DEFAULT_BOLD
                                gravity = Gravity.START
                                setPadding(0, 0, 0, 16)
                            })
                            addView(Button(this@PostureMonitoringService).apply {
                                text = if (isKidsMode) "I am Sitting Straight Now" else "I Have Corrected My Posture"
                                setBackgroundColor(android.graphics.Color.parseColor("#10B981"))
                                setTextColor(android.graphics.Color.WHITE)
                                textSize = 15f
                                visibility = if (isKidsMode) View.GONE else View.VISIBLE
                                setOnClickListener { resetLockoutState() }
                            })
                        }
                        addView(rightColumn, LinearLayout.LayoutParams(
                            0,
                            LinearLayout.LayoutParams.WRAP_CONTENT,
                            1.0f
                        ))
                    } else {
                        orientation = LinearLayout.VERTICAL
                        gravity = Gravity.CENTER
                        setPadding(48, 48, 48, 48)

                        addView(TextView(this@PostureMonitoringService).apply {
                            text = if (isKidsMode) "🦁" else "🧘"
                            textSize = 72f
                            gravity = Gravity.CENTER
                        })
                        addView(TextView(this@PostureMonitoringService).apply {
                            text = correctivePromptText
                            textSize = 22f
                            setTextColor(android.graphics.Color.WHITE)
                            typeface = android.graphics.Typeface.DEFAULT_BOLD
                            gravity = Gravity.CENTER
                            setPadding(0, 24, 0, 16)
                        })
                        addView(Button(this@PostureMonitoringService).apply {
                            text = if (isKidsMode) "I am Sitting Straight Now" else "I Have Corrected My Posture"
                            setBackgroundColor(android.graphics.Color.parseColor("#10B981"))
                            setTextColor(android.graphics.Color.WHITE)
                            textSize = 16f
                            visibility = if (isKidsMode) View.GONE else View.VISIBLE
                            setOnClickListener { resetLockoutState() }
                        })
                    }
                }

                val scrollView = android.widget.ScrollView(this).apply {
                    isFillViewport = true
                    setBackgroundColor(android.graphics.Color.parseColor("#EE0F172A"))
                }
                scrollView.addView(mainLayout)

                val params = WindowManager.LayoutParams(
                    WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.MATCH_PARENT,
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                        WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                    else
                        WindowManager.LayoutParams.TYPE_PHONE,
                    WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                        WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                        WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                        WindowManager.LayoutParams.FLAG_FULLSCREEN or
                        WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
                    PixelFormat.TRANSLUCENT
                )

                windowManager?.addView(scrollView, params)
                lockoutOverlayView = scrollView
            } catch (e: Exception) {
                Log.e(TAG, "Error adding native lockout overlay: ${e.message}", e)
            }
        }
    }

    private fun dismissNativeLockoutOverlay() {
        mainHandler.post {
            try {
                if (lockoutOverlayView != null && windowManager != null) {
                    windowManager?.removeView(lockoutOverlayView)
                    lockoutOverlayView = null
                    isLockedOut = false
                    badPostureFrames = 0
                    closeDistanceFrames = 0
                    updateLockoutStateInPrefs(false)
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error removing native lockout overlay: ${e.message}", e)
            }
        }
    }

    fun showFloatingBubble() {
        if (floatingBubbleView != null) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) return

        mainHandler.post {
            try {
                if (floatingBubbleView != null) return@post

                val params = WindowManager.LayoutParams(
                    WindowManager.LayoutParams.WRAP_CONTENT,
                    WindowManager.LayoutParams.WRAP_CONTENT,
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                        WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                    else
                        WindowManager.LayoutParams.TYPE_PHONE,
                    WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                    PixelFormat.TRANSLUCENT
                ).apply {
                    gravity = Gravity.TOP or Gravity.END
                    x = 20
                    y = 350
                }

                val container = LinearLayout(this).apply {
                    orientation = LinearLayout.HORIZONTAL
                    gravity = Gravity.CENTER
                    setPadding(20, 14, 20, 14)
                    background = android.graphics.drawable.GradientDrawable().apply {
                        setColor(android.graphics.Color.parseColor("#E60F172A"))
                        setStroke(4, android.graphics.Color.parseColor("#10B981"))
                        cornerRadius = 50f
                    }
                }

                container.addView(TextView(this).apply {
                    text = "🛡️"
                    textSize = 18f
                })

                container.addView(TextView(this).apply {
                    text = " Active"
                    textSize = 12f
                    setTextColor(android.graphics.Color.parseColor("#10B981"))
                    typeface = android.graphics.Typeface.DEFAULT_BOLD
                    setPadding(8, 0, 0, 0)
                })

                var initialX = 0
                var initialY = 0
                var initialTouchX = 0f
                var initialTouchY = 0f

                container.setOnTouchListener { _, event ->
                    when (event.action) {
                        android.view.MotionEvent.ACTION_DOWN -> {
                            initialX = params.x
                            initialY = params.y
                            initialTouchX = event.rawX
                            initialTouchY = event.rawY
                            true
                        }
                        android.view.MotionEvent.ACTION_MOVE -> {
                            params.x = initialX + (event.rawX - initialTouchX).toInt()
                            params.y = initialY + (event.rawY - initialTouchY).toInt()
                            try { windowManager?.updateViewLayout(container, params) } catch (_: Exception) {}
                            true
                        }
                        android.view.MotionEvent.ACTION_UP -> {
                            val diffX = abs(event.rawX - initialTouchX)
                            val diffY = abs(event.rawY - initialTouchY)
                            if (diffX < 10 && diffY < 10) {
                                try {
                                    val launchIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
                                        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                                    }
                                    if (launchIntent != null) startActivity(launchIntent)
                                } catch (e: Exception) {
                                    Log.e(TAG, "Error launching main activity from bubble tap: ${e.message}")
                                }
                            }
                            true
                        }
                        else -> false
                    }
                }

                windowManager?.addView(container, params)
                floatingBubbleView = container
            } catch (e: Exception) {
                Log.e(TAG, "Error showing floating bubble overlay: ${e.message}", e)
            }
        }
    }

    fun hideFloatingBubble() {
        mainHandler.post {
            try {
                if (floatingBubbleView != null && windowManager != null) {
                    windowManager?.removeView(floatingBubbleView)
                    floatingBubbleView = null
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error hiding floating bubble overlay: ${e.message}", e)
            }
        }
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        if (ServiceHelper.isMonitoringEnabled(this)) {
            scheduleRestart(1000)
        }
    }

    private fun scheduleRestart(delayMs: Long) {
        if (!ServiceHelper.isMonitoringEnabled(this)) {
            Log.i(TAG, "Skipping PostureMonitoringService restart: Monitoring is disabled in settings")
            return
        }
        try {
            val restartIntent = Intent(applicationContext, ServiceRestartReceiver::class.java)
            val pendingIntent = PendingIntent.getBroadcast(
                applicationContext,
                RESTART_REQUEST_CODE,
                restartIntent,
                PendingIntent.FLAG_ONE_SHOT or PendingIntent.FLAG_IMMUTABLE
            )
            val alarmService = applicationContext.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            alarmService.set(
                AlarmManager.RTC_WAKEUP,
                System.currentTimeMillis() + delayMs,
                pendingIntent
            )
        } catch (e: Exception) {
            Log.e(TAG, "Error scheduling restart: ${e.message}", e)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        instance = null
        try {
            lifecycle.handleLifecycleEvent(Lifecycle.Event.ON_STOP)
            lifecycle.handleLifecycleEvent(Lifecycle.Event.ON_DESTROY)
            isServiceRunning = false

            unregisterScreenStateReceiver()
            unregisterGravitySensor()
            orientationEventListener?.disable()
            orientationEventListener = null
            shutdownTextToSpeech()
            hideFloatingBubble()
            releaseCamera()
            faceDetector?.close()
            cameraExecutor.shutdown()
            dismissNativeLockoutOverlay()

            if (ServiceHelper.isMonitoringEnabled(this)) {
                scheduleRestart(2000)
            } else {
                Log.i(TAG, "PostureMonitoringService stopped permanently — monitoring disabled by user")
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error in onDestroy: ${e.message}", e)
        }
        super.onDestroy()
    }
}

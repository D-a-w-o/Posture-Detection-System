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
import kotlin.math.max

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

        fun showFloatingBubble(context: Context) {
            instance?.showFloatingBubble()
        }

        fun hideFloatingBubble(context: Context) {
            instance?.hideFloatingBubble()
        }
    }

    override val lifecycle: LifecycleRegistry = LifecycleRegistry(this)
    private val mainHandler = Handler(Looper.getMainLooper())
    private var windowManager: WindowManager? = null
    private var lockoutOverlayView: View? = null
    private var floatingBubbleView: View? = null
    private var wakeLock: android.os.PowerManager.WakeLock? = null
    private var cameraProvider: ProcessCameraProvider? = null
    private var faceDetector: FaceDetector? = null
    private var imageAnalysis: ImageAnalysis? = null
    private var orientationEventListener: OrientationEventListener? = null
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

    // Manual Calibration State (Thread-Safe Synchronized Lists)
    private var isCalibrated = false
    private var isManualCalibrating = false
    private var calibrationFrameCount = 0
    private val requiredCalibrationFrames = 10 // 10 frames * 0.5s = 5 seconds total calibration
    private val calibFaceWidths = java.util.Collections.synchronizedList(mutableListOf<Float>())
    private val calibTilts = java.util.Collections.synchronizedList(mutableListOf<Float>())

    private var baselineFaceWidth: Float? = null
    private var baselineTilt: Float? = null

    private var badPostureFrames = 0
    private var closeDistanceFrames = 0
    private val alertTriggerThreshold = 6 // 6 frames * 0.5s = 3 to 5 seconds threshold
    private var smoothFaceWidth: Float = 0f
    private var smoothTilt: Float = 0f
    private var isLockedOut = false
    private var lockoutCooldownUntilMs = 0L
    private var postureScore = 100

    override fun onCreate() {
        super.onCreate()
        instance = this
        lifecycle.handleLifecycleEvent(Lifecycle.Event.ON_CREATE)
        isServiceRunning = true
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        acquireWakeLock()
        setupMLKitDetector()
        setupOrientationListener()
        loadSavedCalibration()
        promoteToForeground()
        showFloatingBubble()
        startCameraXAnalysis()
        lifecycle.handleLifecycleEvent(Lifecycle.Event.ON_START)
        lifecycle.handleLifecycleEvent(Lifecycle.Event.ON_RESUME)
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

    private fun acquireWakeLock() {
        try {
            if (wakeLock == null) {
                val powerManager = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
                wakeLock = powerManager.newWakeLock(
                    android.os.PowerManager.PARTIAL_WAKE_LOCK,
                    "PostureShield:PostureMonitoringWakeLock"
                ).apply {
                    setReferenceCounted(false)
                    acquire(24 * 60 * 60 * 1000L) // 24 hours fallback
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error acquiring PARTIAL_WAKE_LOCK: ${e.message}", e)
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
            wakeLock = null
        } catch (e: Exception) {
            Log.e(TAG, "Error releasing PARTIAL_WAKE_LOCK: ${e.message}", e)
        }
    }

    fun resetLockoutState() {
        mainHandler.post {
            try {
                isLockedOut = false
                badPostureFrames = 0
                closeDistanceFrames = 0
                smoothFaceWidth = 0f
                smoothTilt = 0f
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
            val savedWidth = prefs.getFloat("flutter.baseline_face_width", 0f)
            val savedTilt = prefs.getFloat("flutter.baseline_tilt", -1f)
            if (savedWidth > 0f && savedTilt >= 0f) {
                baselineFaceWidth = savedWidth
                baselineTilt = savedTilt
                isCalibrated = true
            } else {
                isCalibrated = false
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error loading saved calibration: ${e.message}")
        }
    }

    private fun saveCalibrationToPrefs(width: Float, tilt: Float) {
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.edit()
                .putFloat("flutter.baseline_face_width", width)
                .putFloat("flutter.baseline_tilt", tilt)
                .putBoolean("flutter.is_calibrated", true)
                .apply()
        } catch (e: Exception) {
            Log.e(TAG, "Error saving calibration: ${e.message}")
        }
    }

    fun startManualCalibration() {
        isManualCalibrating = true
        calibrationFrameCount = 0
        synchronized(calibFaceWidths) { calibFaceWidths.clear() }
        synchronized(calibTilts) { calibTilts.clear() }
        isCalibrated = false
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        promoteToForeground()

        when (intent?.action) {
            ACTION_PAUSE_CAMERA -> {
                cameraPaused = true
                releaseCamera()
            }
            ACTION_RESUME_CAMERA -> {
                cameraPaused = false
                startCameraXAnalysis()
            }
        }

        return START_STICKY
    }

    private fun getForegroundServiceTypes(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA or ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA or ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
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
        if (cameraPaused) return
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
                        if (faces.isNotEmpty()) {
                            handleFaceDetection(faces.first(), frameWidth, frameHeight)
                        } else {
                            hasFace = false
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

    private fun handleFaceDetection(face: Face, frameWidth: Int, frameHeight: Int) {
        hasFace = true
        val rawWidth = face.boundingBox.width().toFloat()
        val rawHeight = face.boundingBox.height().toFloat()
        val faceDimension = max(rawWidth, rawHeight)
        val headYaw = face.headEulerAngleY
        val headRoll = face.headEulerAngleZ
        val currentMaxTilt = max(abs(headRoll), abs(headYaw))

        // Calculate normalized face coordinates (0.0 to 1.0)
        lastFaceLeft = face.boundingBox.left.toFloat() / max(1, frameWidth)
        lastFaceTop = face.boundingBox.top.toFloat() / max(1, frameHeight)
        lastFaceWidth = faceDimension / max(1, frameWidth)
        lastFaceHeight = rawHeight / max(1, frameHeight)
        lastHeadYaw = headYaw
        lastHeadRoll = headRoll

        smoothFaceWidth = if (smoothFaceWidth == 0f) faceDimension else (smoothFaceWidth * 0.7f + faceDimension * 0.3f)
        smoothTilt = if (smoothTilt == 0f) currentMaxTilt else (smoothTilt * 0.7f + currentMaxTilt * 0.3f)

        val isCentered = abs(headYaw) < 15f && abs(headRoll) < 15f

        if (isManualCalibrating) {
            if (isCentered) {
                calibFaceWidths.add(faceDimension)
                calibTilts.add(currentMaxTilt)
                calibrationFrameCount++

                if (calibrationFrameCount >= requiredCalibrationFrames) {
                    baselineFaceWidth = calibFaceWidths.average().toFloat()
                    baselineTilt = calibTilts.average().toFloat()
                    isCalibrated = true
                    isManualCalibrating = false
                    saveCalibrationToPrefs(baselineFaceWidth!!, baselineTilt!!)
                }
            }
            emitMetricsToFlutter()
            return
        }

        if (!isCalibrated || baselineFaceWidth == null) {
            baselineFaceWidth = 200f
            baselineTilt = 0f
            isCalibrated = true
            saveCalibrationToPrefs(200f, 0f)
        }

        // Lockout Cooldown Guard (4 seconds post-dismissal grace period)
        if (System.currentTimeMillis() < lockoutCooldownUntilMs) {
            badPostureFrames = 0
            closeDistanceFrames = 0
            smoothFaceWidth = faceDimension
            smoothTilt = currentMaxTilt
            emitMetricsToFlutter()
            return
        }

        val baseWidth = baselineFaceWidth ?: return
        val baseTilt = baselineTilt ?: 0f

        val distanceViolation = smoothFaceWidth > (baseWidth * 1.25f)
        val postureViolation = smoothTilt > (baseTilt + 15f)

        if (distanceViolation) {
            closeDistanceFrames++
        } else {
            closeDistanceFrames = max(0, closeDistanceFrames - 1)
        }

        if (postureViolation) {
            badPostureFrames++
        } else {
            badPostureFrames = max(0, badPostureFrames - 1)
        }

        postureScore = calculatePostureScore(baseWidth, baseTilt, distanceViolation, postureViolation)

        val shouldLock = closeDistanceFrames >= alertTriggerThreshold || badPostureFrames >= alertTriggerThreshold

        if (shouldLock && !isLockedOut) {
            isLockedOut = true
            updateLockoutStateInPrefs(true)
            triggerBackgroundLockout()
        } else if (!distanceViolation && !postureViolation && isLockedOut) {
            isLockedOut = false
            updateLockoutStateInPrefs(false)
            dismissNativeLockoutOverlay()
        }

        emitMetricsToFlutter()
    }

    private fun calculatePostureScore(
        baseWidth: Float,
        baseTilt: Float,
        distanceViolation: Boolean,
        postureViolation: Boolean
    ): Int {
        var score = 100.0
        val tiltDiff = (smoothTilt - baseTilt).coerceAtLeast(0f)
        if (tiltDiff > 5) score -= (tiltDiff - 5) * 2

        val widthDiff = smoothFaceWidth - baseWidth
        if (widthDiff > 8) score -= (widthDiff - 8) * 2

        if (distanceViolation) score -= 15
        if (postureViolation) score -= 15

        return score.coerceIn(0.0, 100.0).toInt()
    }

    private fun emitMetricsToFlutter() {
        mainHandler.post {
            try {
                eventSink?.success(
                    mapOf(
                        "postureScore" to postureScore,
                        "faceWidth" to smoothFaceWidth.toDouble(),
                        "tiltAngle" to smoothTilt.toDouble(),
                        "hasFace" to hasFace,
                        "faceLeft" to lastFaceLeft.toDouble(),
                        "faceTop" to lastFaceTop.toDouble(),
                        "faceWidthRel" to lastFaceWidth.toDouble(),
                        "faceHeightRel" to lastFaceHeight.toDouble(),
                        "headYaw" to lastHeadYaw.toDouble(),
                        "headRoll" to lastHeadRoll.toDouble(),
                        "isCalibrated" to isCalibrated,
                        "isManualCalibrating" to isManualCalibrating,
                        "calibrationProgress" to calibrationFrameCount,
                        "calibrationRequired" to requiredCalibrationFrames,
                        "isLockedOut" to isLockedOut,
                        "distanceWarning" to (closeDistanceFrames >= alertTriggerThreshold),
                        "postureWarning" to (badPostureFrames >= alertTriggerThreshold),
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

    private fun triggerBackgroundLockout() {
        showNativeLockoutOverlay()
    }

    private fun showNativeLockoutOverlay() {
        if (lockoutOverlayView != null) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) return

        mainHandler.post {
            try {
                if (lockoutOverlayView != null) return@post

                val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                val isKidsMode = prefs.getBoolean("flutter.is_kids_mode_active", false)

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
                                text = if (isKidsMode) "⚠️ Sit Straight & Hold Phone Away!" else "⚠️ Sit Up Straight & Maintain Safe Distance"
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
                            text = if (isKidsMode) "⚠️ Sit Straight & Hold Phone Away!" else "⚠️ Sit Up Straight & Maintain Safe Distance"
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
            alarmService.setExactAndAllowWhileIdle(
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

            releaseWakeLock()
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

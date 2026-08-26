import 'dart:async';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'monitor_screen.dart';
import 'onboarding_screen.dart';
import 'voice_service.dart';
import 'app_blocker_service.dart';

List<CameraDescription> cameras = [];
bool seenOnboarding = false;

// Overlay Window Entrypoint for System Alert Overlay
@pragma('vm:entry-point')
void overlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: LockoutOverlayWidget(),
    ),
  );
}

class LockoutOverlayWidget extends StatefulWidget {
  const LockoutOverlayWidget({super.key});

  @override
  State<LockoutOverlayWidget> createState() => _LockoutOverlayWidgetState();
}

class _LockoutOverlayWidgetState extends State<LockoutOverlayWidget> {
  String _message = 'Sit Straight & Hold Screen Away!';
  StreamSubscription? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = FlutterOverlayWindow.overlayListener.listen((data) {
      if (data is Map) {
        if (data['action'] == 'close') {
          FlutterOverlayWindow.closeOverlay();
        } else if (data['message'] != null) {
          setState(() {
            _message = data['message'].toString();
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A).withValues(alpha: 0.96),
      body: SafeArea(
        child: Center(
          child: Container(
            padding: const EdgeInsets.all(24),
            margin: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.amberAccent, width: 3),
              boxShadow: [
                BoxShadow(
                  color: Colors.amberAccent.withValues(alpha: 0.3),
                  blurRadius: 24,
                  spreadRadius: 6,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('🦁', style: TextStyle(fontSize: 72)),
                const SizedBox(height: 16),
                Text(
                  _message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.amberAccent,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'PostureShield Kids AI Alert Active',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.tealAccent,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: const Icon(Icons.check_circle, color: Colors.black),
                  label: const Text(
                    'I am Sitting Straight Now',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  onPressed: () async {
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setBool('is_locked_out', false);
                    await AppBlockerService.resetLockoutState();
                    await FlutterOverlayWindow.closeOverlay();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    cameras = await availableCameras();
  } catch (e) {
    debugPrint("Error loading cameras: $e");
  }
  await VoiceService.init();

  final prefs = await SharedPreferences.getInstance();
  seenOnboarding = prefs.getBool('onboarding_seen') ?? false;

  runApp(const PostureShieldApp());
}

class PostureShieldApp extends StatelessWidget {
  const PostureShieldApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PostureShield Kids',
      theme: ThemeData(
        primarySwatch: Colors.teal,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF0F172A),
      ),
      home: seenOnboarding ? const MonitorScreen() : const OnboardingScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

typedef PostureMonitorApp = PostureShieldApp;
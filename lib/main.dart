import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';
import 'monitor_screen.dart';
import 'onboarding_screen.dart';
import 'kids_hub_screen.dart';
import 'voice_service.dart';
import 'storage_service.dart';

bool seenOnboarding = false;
bool initialKidsModeActive = false;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await VoiceService.init();
  await ThemeController.load();
  // Ensure salted SHA-256 PIN hash & salt are initialized/synced for offline native overlay
  await StorageService.getParentPin();

  final prefs = await SharedPreferences.getInstance();
  seenOnboarding = prefs.getBool('onboarding_seen') ?? false;
  initialKidsModeActive = prefs.getBool('is_kids_mode_active') ?? false;

  runApp(const PostureShieldApp());
}

class PostureShieldApp extends StatelessWidget {
  const PostureShieldApp({super.key});

  @override
  Widget build(BuildContext context) {
    final Widget homeScreen = !seenOnboarding
        ? const OnboardingScreen()
        : (initialKidsModeActive ? const KidsHubScreen() : const MonitorScreen());

    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.mode,
      builder: (context, themeMode, _) {
        return MaterialApp(
          title: 'PostureShield Kids',
          theme: AppTheme.buildTheme(AppPalette.light),
          darkTheme: AppTheme.buildTheme(AppPalette.dark),
          themeMode: themeMode,
          home: homeScreen,
          debugShowCheckedModeBanner: false,
        );
      },
    );
  }
}

typedef PostureMonitorApp = PostureShieldApp;

import 'dart:async';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'biometric_service.dart';
import 'storage_service.dart';
import 'app_blocker_service.dart';
import 'monitor_screen.dart';
import 'parent_dashboard_screen.dart';
import 'kids_modules/story_reader_screen.dart';
import 'kids_modules/drawing_canvas_screen.dart';
import 'kids_modules/math_puzzle_screen.dart';
import 'kids_modules/nursery_songs_screen.dart';

class KidsHubScreen extends StatefulWidget {
  const KidsHubScreen({super.key});

  @override
  State<KidsHubScreen> createState() => _KidsHubScreenState();
}

class _KidsHubScreenState extends State<KidsHubScreen> with WidgetsBindingObserver {
  final TextEditingController _pinController = TextEditingController();
  Timer? _scheduleCheckTimer;
  Map<String, String>? _activeBlock;
  int _sessionEndEpochMs = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    StorageService.setKidsModeActive(true);
    AppBlockerService.setParentAuthenticatedSession(false);
    _checkScheduleAndEnforce(triggerOverlay: true);
    _scheduleCheckTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _checkScheduleAndEnforce(triggerOverlay: true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _handleResumeCheck();
    }
  }

  Future<void> _handleResumeCheck() async {
    final bool openParent = await AppBlockerService.consumeOpenParentDashboardPending();
    if (openParent && mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const ParentDashboardScreen(isPreAuthenticated: true),
        ),
      );
      return;
    }
    await _checkScheduleAndEnforce(triggerOverlay: true);
  }

  Future<bool> _checkScheduleAndEnforce({required bool triggerOverlay}) async {
    final bool kidsStillActive = await StorageService.isKidsModeActive();
    if (!kidsStillActive) return false;

    final int liveUsedSecs = await AppBlockerService.tickScreenTimeFallback();
    final int sessionEndMs = await AppBlockerService.getChildSessionEndEpochMs();
    final Map<String, String>? block = await StorageService.getActiveScheduleBlock(
      overrideUsedSeconds: liveUsedSecs,
    );
    if (mounted) {
      setState(() {
        _activeBlock = block;
        _sessionEndEpochMs = sessionEndMs;
      });
    }

    if (block != null) {
      if (triggerOverlay) {
        final bool hasOverlay = await AppBlockerService.checkOverlayPermission();
        if (hasOverlay) {
          await AppBlockerService.showScheduleLockOverlay(
            reason: block['reason'] ?? 'OUTSIDE_ALLOWED_HOURS',
            windowLabel: block['windowLabel'] ?? '',
          );
        }
      }
      return true;
    }
    return false;
  }

  Future<void> _guardChildModuleLaunch(VoidCallback onAllowed) async {
    final bool blocked = await _checkScheduleAndEnforce(triggerOverlay: true);
    if (blocked) {
      if (!mounted) return;
      final String label = _activeBlock?['windowLabel'] ?? 'Restricted by Parental Schedule';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Screen Locked ($label). Ask a parent to unlock.'),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
      return;
    }
    onAllowed();
  }

  void _exitToMonitorScreen() {
    if (!mounted) return;
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const MonitorScreen()),
      );
    }
  }

  Future<void> _handleBiometricExit() async {
    final bool success = await BiometricService.authenticateParent();
    if (success && mounted) {
      await StorageService.setKidsModeActive(false);
      await AppBlockerService.setChildSessionTimer(0);
      _exitToMonitorScreen();
    } else if (mounted) {
      _showExitPinDialog();
    }
  }

  void _showExitPinDialog() {
    _pinController.clear();
    final p = AppPalette.of(context);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: p.bgSurfaceElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: p.borderSubtle),
          ),
          title: Row(
            children: [
              IosIconBadge(icon: Icons.shield_rounded, color: p.accentPrimary, size: 36, iconSize: 18),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Parent Authorization',
                  style: TextStyle(color: p.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Enter your 4-digit Parent PIN to exit Kids Safe Zone:',
                style: TextStyle(color: p.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _pinController,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 22,
                  letterSpacing: 8,
                  fontWeight: FontWeight.w800,
                  fontFeatures: AppTheme.tabularFigures,
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: p.bgSubtle,
                  hintText: '••••',
                  hintStyle: TextStyle(color: p.textMuted, letterSpacing: 4, fontSize: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusInput),
                    borderSide: BorderSide(color: p.borderSubtle),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusInput),
                    borderSide: BorderSide(color: p.borderSubtle),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusInput),
                    borderSide: BorderSide(color: p.accentPrimary, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: p.accentPrimary),
                    foregroundColor: p.accentPrimary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  onPressed: () {
                    Navigator.pop(dialogContext);
                    _handleBiometricExit();
                  },
                  icon: const Icon(Icons.fingerprint_rounded, size: 20),
                  label: const Text('Use Biometric Auth', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('Cancel', style: TextStyle(color: p.textMuted, fontWeight: FontWeight.w700)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: p.accentPrimary,
                foregroundColor: p.accentOnPrimary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                final dialogNavigator = Navigator.of(dialogContext);
                final messenger = ScaffoldMessenger.of(context);

                final int cooldown = await StorageService.getLockoutRemainingSeconds();
                if (cooldown > 0) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('Too many wrong attempts. Wait $cooldown seconds.'),
                      backgroundColor: const Color(0xFFEF4444),
                    ),
                  );
                  return;
                }

                final bool valid = await StorageService.verifyPin(_pinController.text);
                if (valid && mounted) {
                  await StorageService.setKidsModeActive(false);
                  await AppBlockerService.setChildSessionTimer(0);
                  dialogNavigator.pop();
                  _exitToMonitorScreen();
                } else if (mounted) {
                  final int remaining = await StorageService.getLockoutRemainingSeconds();
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        remaining > 0
                            ? 'Too many failed attempts. Locked for $remaining seconds.'
                            : 'Incorrect Parent PIN. Access Denied.',
                      ),
                      backgroundColor: const Color(0xFFEF4444),
                    ),
                  );
                }
              },
              child: const Text('Verify & Exit', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    // Do NOT deactivate Kids Mode on widget disposal; only Parent PIN or Biometric auth can deactivate it
    WidgetsBinding.instance.removeObserver(this);
    _scheduleCheckTimer?.cancel();
    _pinController.dispose();
    super.dispose();
  }

  String _blockTitle() {
    switch (_activeBlock?['reason']) {
      case 'SESSION_TIME_UP':
        return "Session Time's Up";
      case 'BEDTIME':
        return 'Bedtime Lock Active';
      case 'DAILY_TIME_LIMIT':
      case 'TIME_LIMIT':
        return 'Daily Limit Reached';
      default:
        return 'Outside Allowed Hours';
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final int remainingSecs = StorageService.getRemainingSessionSeconds(_sessionEndEpochMs);
    final bool hasSessionTimer = _sessionEndEpochMs > 0;
    final bool isTimerExpired = hasSessionTimer && remainingSecs <= 0;
    final bool isTimerLow = hasSessionTimer && remainingSecs > 0 && remainingSecs <= 60;
    final bool isLocked = _activeBlock != null;

    final Color heroStatusColor = isLocked || isTimerExpired
        ? p.danger
        : (isTimerLow ? p.warning : p.success);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBiometricExit();
      },
      child: Scaffold(
        backgroundColor: p.bgCanvas,
        appBar: IosGlassAppBar(
          automaticallyImplyLeading: false,
          title: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.shield_rounded, color: p.accentPrimary, size: 18),
              ),
              const SizedBox(width: 10),
              Text(
                'Kids Safe Zone',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          actions: [
            const ThemeToggleButton(),
            IconButton(
              icon: Icon(Icons.fingerprint_rounded, size: 22, color: p.accentPrimary),
              tooltip: 'Biometric Exit',
              onPressed: _handleBiometricExit,
            ),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Center(
                child: IosPressable(
                  onTap: _showExitPinDialog,
                  child: IosSoftPill(
                    text: 'Exit',
                    icon: Icons.lock_outline_rounded,
                    color: p.warning,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Hero Child Safe Zone Status & Live Session Countdown Card
                IosHeroCard(
                  glowColor: heroStatusColor,
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          IosSoftPill(
                            text: isLocked ? 'LOCKED' : 'SAFE ZONE ACTIVE',
                            icon: isLocked ? Icons.lock_clock_rounded : Icons.verified_user_rounded,
                            color: heroStatusColor,
                          ),
                          const Spacer(),
                          IosSoftPill(
                            text: 'AI POSTURE ON',
                            color: p.accentPrimary,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (hasSessionTimer) ...[
                        Text(
                          isTimerExpired ? 'SESSION COUNTDOWN ENDED' : 'SESSION TIME REMAINING',
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              StorageService.formatCountdownMmSs(remainingSecs < 0 ? 0 : remainingSecs),
                              style: TextStyle(
                                color: isTimerExpired ? p.danger : p.textPrimary,
                                fontSize: 36,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.8,
                                fontFeatures: AppTheme.tabularFigures,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                isLocked
                                    ? (_activeBlock!['windowLabel'] ?? 'Ask a parent to unlock')
                                    : (isTimerLow
                                        ? 'Less than 1 minute left'
                                        : 'Auto-locks when timer finishes'),
                                style: TextStyle(
                                  color: isTimerExpired ? p.danger : p.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        Text(
                          isLocked ? _blockTitle() : 'Child Mode Protected',
                          style: TextStyle(
                            color: isLocked ? p.danger : p.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isLocked
                              ? (_activeBlock!['windowLabel'] ?? 'Ask a parent to unlock')
                              : 'Eye distance, spine posture & app containment are active.',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                // Featured Approved Video Card (YouTube Kids)
                const IosSectionLabel('Approved Video'),
                IosPressable(
                  onTap: () {
                    _guardChildModuleLaunch(() {
                      AppBlockerService.launchApp('com.google.android.apps.youtube.kids');
                    });
                  },
                  child: IosCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const IosIconBadge(
                          icon: Icons.play_circle_filled_rounded,
                          color: Color(0xFFEF4444),
                          size: 48,
                          iconSize: 26,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'YouTube Kids',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Safe streaming with continuous posture & timer shield',
                                style: TextStyle(color: p.textMuted, fontSize: 12),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: p.accentPrimary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Open',
                            style: TextStyle(
                              color: p.accentOnPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),

                // Offline Learning & Play 2x2 Grid
                const IosSectionLabel('Offline Learning & Play'),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 1.06,
                  children: [
                    _buildModuleTile(
                      title: 'Rhymes & Stories',
                      subtitle: 'Interactive Reader',
                      icon: Icons.menu_book_rounded,
                      color: const Color(0xFF8B5CF6),
                      onTap: () {
                        _guardChildModuleLaunch(() {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const StoryReaderScreen()),
                          );
                        });
                      },
                    ),
                    _buildModuleTile(
                      title: 'Drawing Canvas',
                      subtitle: 'Creative Studio',
                      icon: Icons.palette_rounded,
                      color: const Color(0xFFEC4899),
                      onTap: () {
                        _guardChildModuleLaunch(() {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const DrawingCanvasScreen()),
                          );
                        });
                      },
                    ),
                    _buildModuleTile(
                      title: 'Math Puzzles',
                      subtitle: 'Brain Games',
                      icon: Icons.extension_rounded,
                      color: p.accentPrimary,
                      onTap: () {
                        _guardChildModuleLaunch(() {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const MathPuzzleScreen()),
                          );
                        });
                      },
                    ),
                    _buildModuleTile(
                      title: 'Nursery Songs',
                      subtitle: 'Offline Audio',
                      icon: Icons.music_note_rounded,
                      color: const Color(0xFFF59E0B),
                      onTap: () {
                        _guardChildModuleLaunch(() {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const NurserySongsScreen()),
                          );
                        });
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModuleTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final p = AppPalette.of(context);
    return IosPressable(
      onTap: onTap,
      child: IosCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IosIconBadge(icon: icon, color: color, size: 44, iconSize: 22),
                Icon(Icons.arrow_forward_ios_rounded, size: 14, color: p.textMuted),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(color: p.textMuted, fontSize: 11.5, fontWeight: FontWeight.w500),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

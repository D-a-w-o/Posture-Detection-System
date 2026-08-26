import 'package:flutter/material.dart';
import 'biometric_service.dart';
import 'storage_service.dart';
import 'app_blocker_service.dart';
import 'kids_modules/story_reader_screen.dart';
import 'kids_modules/drawing_canvas_screen.dart';
import 'kids_modules/math_puzzle_screen.dart';
import 'kids_modules/nursery_songs_screen.dart';

class KidsHubScreen extends StatefulWidget {
  const KidsHubScreen({super.key});

  @override
  State<KidsHubScreen> createState() => _KidsHubScreenState();
}

class _KidsHubScreenState extends State<KidsHubScreen> {
  final TextEditingController _pinController = TextEditingController();

  @override
  void initState() {
    super.initState();
    StorageService.setKidsModeActive(true);
  }

  Future<void> _handleBiometricExit() async {
    final bool success = await BiometricService.authenticateParent();
    if (success && mounted) {
      await StorageService.setKidsModeActive(false);
      if (mounted) Navigator.pop(context);
    } else if (mounted) {
      _showExitPinDialog();
    }
  }

  void _showExitPinDialog() {
    _pinController.clear();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.shield, color: Colors.amberAccent),
              SizedBox(width: 10),
              Text('Parent Authorization', style: TextStyle(color: Colors.white, fontSize: 18)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Enter 4-digit Parent PIN to exit Kids Zone:',
                  style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 16),
              TextField(
                controller: _pinController,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 24, letterSpacing: 8),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFF0F172A),
                  hintText: '••••',
                  hintStyle: const TextStyle(color: Colors.white24, letterSpacing: 0, fontSize: 14),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.tealAccent),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  Navigator.pop(context);
                  _handleBiometricExit();
                },
                icon: const Icon(Icons.fingerprint, color: Colors.tealAccent),
                label: const Text('Use Biometric Auth', style: TextStyle(color: Colors.tealAccent)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                final navigator = Navigator.of(context);
                final messenger = ScaffoldMessenger.of(context);
                final bool valid = await StorageService.verifyPin(_pinController.text);
                if (valid && mounted) {
                  await StorageService.setKidsModeActive(false);
                  navigator.pop();
                  navigator.pop();
                } else if (mounted) {
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('Incorrect Parent PIN! Access Denied.'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              child: const Text('Verify & Exit', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    StorageService.setKidsModeActive(false);
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBiometricExit();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        appBar: AppBar(
          title: const Text('🎈 Kids Safe Zone',
              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
          backgroundColor: const Color(0xFF1E293B),
          foregroundColor: Colors.white,
          elevation: 0,
          automaticallyImplyLeading: false,
          actions: [
            IconButton(
              icon: const Icon(Icons.fingerprint, size: 26, color: Colors.tealAccent),
              tooltip: 'Biometric Exit',
              onPressed: _handleBiometricExit,
            ),
            IconButton(
              icon: const Icon(Icons.lock_outline, size: 26, color: Colors.amberAccent),
              tooltip: 'PIN Exit',
              onPressed: _showExitPinDialog,
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(18.0),
            child: Column(
              children: [
                // Header Banner
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.5), width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.amberAccent.withValues(alpha: 0.1),
                        blurRadius: 16,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.shield, color: Colors.amberAccent, size: 40),
                      SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Child Safe Zone Active 🛡️',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.amberAccent,
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'Posture & Screen Distance Protection Active',
                              style: TextStyle(fontSize: 12, color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Interactive Kids Module Grid
                Expanded(
                  child: GridView.count(
                    crossAxisCount: 2,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    childAspectRatio: 0.85,
                    children: [
                      _buildHubCard(
                        context,
                        title: 'YouTube Kids 📺',
                        subtitle: 'Safe Streaming',
                        color: Colors.redAccent,
                        icon: Icons.play_circle_fill_rounded,
                        onTap: () {
                          AppBlockerService.launchApp('com.google.android.apps.youtube.kids');
                        },
                      ),
                      _buildHubCard(
                        context,
                        title: 'Rhymes & Stories',
                        subtitle: 'Interactive Reader',
                        color: Colors.purpleAccent,
                        icon: Icons.menu_book_rounded,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const StoryReaderScreen()),
                          );
                        },
                      ),
                      _buildHubCard(
                        context,
                        title: 'Drawing Canvas',
                        subtitle: 'Creative Studio',
                        color: Colors.pinkAccent,
                        icon: Icons.palette_rounded,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const DrawingCanvasScreen()),
                          );
                        },
                      ),
                      _buildHubCard(
                        context,
                        title: 'Math Puzzles',
                        subtitle: 'Brain Games',
                        color: Colors.tealAccent,
                        icon: Icons.extension_rounded,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const MathPuzzleScreen()),
                          );
                        },
                      ),
                      _buildHubCard(
                        context,
                        title: 'Nursery Songs',
                        subtitle: 'Audio Player',
                        color: Colors.amberAccent,
                        icon: Icons.music_note_rounded,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const NurserySongsScreen()),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHubCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required Color color,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.12),
            blurRadius: 14,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 12.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 28, color: color),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Colors.white54),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:async';
import 'package:flutter/material.dart';
import '../voice_service.dart';

class SongTrack {
  final String title;
  final String artist;
  final String emoji;
  final String spokenText;
  final Color themeColor;

  const SongTrack({
    required this.title,
    required this.artist,
    required this.emoji,
    required this.spokenText,
    required this.themeColor,
  });
}

class NurserySongsScreen extends StatefulWidget {
  const NurserySongsScreen({super.key});

  @override
  State<NurserySongsScreen> createState() => _NurserySongsScreenState();
}

class _NurserySongsScreenState extends State<NurserySongsScreen> {
  bool _isPlaying = false;
  int _currentSongIndex = 0;
  Timer? _progressTimer;
  int _elapsedSeconds = 0;
  static const int _totalSeconds = 12;

  final List<SongTrack> _playlist = const [
    SongTrack(
      title: 'Sit Tall Like a Mighty Tree',
      artist: 'PostureShield Offline Audio',
      emoji: '🌳',
      spokenText:
          'Keep your back straight and your shoulders relaxed like a tall forest tree. Hold your screen at a safe distance to protect your bright eyes!',
      themeColor: Colors.amber,
    ),
    SongTrack(
      title: 'Count & Stretch Together',
      artist: 'Healthy Habits Audio',
      emoji: '🦁',
      spokenText:
          'One, two, three, align your neck and sit upright with Leo! Four, five, six, blink your eyes and take a deep breath!',
      themeColor: Colors.orange,
    ),
    SongTrack(
      title: 'Bright Eyes & Smart Learning',
      artist: 'Offline Kids Studio',
      emoji: '🦉',
      spokenText:
          'Bella the Wise Owl says look far across the room to rest your eyes. Good posture keeps your spine strong every single day!',
      themeColor: Colors.purple,
    ),
    SongTrack(
      title: 'Steady Spine Champion',
      artist: 'PostureShield Kids',
      emoji: '🐢',
      spokenText:
          'Sammy the Turtle sits balanced and tall while solving puzzles. Keep your chin level and enjoy learning safely!',
      themeColor: Colors.teal,
    ),
  ];

  Future<void> _playSong(int index) async {
    _progressTimer?.cancel();
    await VoiceService.stop();

    final song = _playlist[index];
    setState(() {
      _currentSongIndex = index;
      _isPlaying = true;
      _elapsedSeconds = 0;
    });

    await VoiceService.speakNow(song.spokenText);

    _progressTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_elapsedSeconds < _totalSeconds) {
          _elapsedSeconds++;
        } else {
          _isPlaying = false;
          timer.cancel();
        }
      });
    });
  }

  Future<void> _togglePlayPause() async {
    if (_isPlaying) {
      _progressTimer?.cancel();
      await VoiceService.stop();
      if (mounted) {
        setState(() => _isPlaying = false);
      }
    } else {
      await _playSong(_currentSongIndex);
    }
  }

  Future<void> _nextSong() async {
    final int next = (_currentSongIndex + 1) % _playlist.length;
    await _playSong(next);
  }

  Future<void> _prevSong() async {
    final int prev = (_currentSongIndex - 1 + _playlist.length) % _playlist.length;
    await _playSong(prev);
  }

  String _formatSeconds(int secs) {
    final String s = (secs % 60).toString().padLeft(2, '0');
    return '00:$s';
  }

  @override
  void dispose() {
    _progressTimer?.cancel();
    VoiceService.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentSong = _playlist[_currentSongIndex];

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const Text(
          '🎵 Offline Audio Rhymes',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        backgroundColor: const Color(0xFF1E293B),
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.all(20.0),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: currentSong.themeColor, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: currentSong.themeColor.withValues(alpha: 0.25),
                      blurRadius: 20,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      currentSong.emoji,
                      style: const TextStyle(fontSize: 72),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      currentSong.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      currentSong.artist,
                      style: const TextStyle(fontSize: 13, color: Colors.white54),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      currentSong.spokenText,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Column(
                children: [
                  Slider(
                    activeColor: currentSong.themeColor,
                    inactiveColor: Colors.white24,
                    min: 0,
                    max: _totalSeconds.toDouble(),
                    value: _elapsedSeconds.toDouble().clamp(0.0, _totalSeconds.toDouble()),
                    onChanged: (_) {},
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _formatSeconds(_elapsedSeconds),
                          style: const TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                        Text(
                          _formatSeconds(_totalSeconds),
                          style: const TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    iconSize: 40,
                    icon: const Icon(Icons.skip_previous, color: Colors.white),
                    onPressed: _prevSong,
                  ),
                  const SizedBox(width: 20),
                  GestureDetector(
                    onTap: _togglePlayPause,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: currentSong.themeColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: currentSong.themeColor.withValues(alpha: 0.5),
                            blurRadius: 15,
                          ),
                        ],
                      ),
                      child: Icon(
                        _isPlaying ? Icons.pause : Icons.play_arrow,
                        size: 42,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  IconButton(
                    iconSize: 40,
                    icon: const Icon(Icons.skip_next, color: Colors.white),
                    onPressed: _nextSong,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

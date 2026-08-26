import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';

class SongTrack {
  final String title;
  final String artist;
  final String emoji;
  final String url;
  final Color themeColor;

  SongTrack({
    required this.title,
    required this.artist,
    required this.emoji,
    required this.url,
    required this.themeColor,
  });
}

class NurserySongsScreen extends StatefulWidget {
  const NurserySongsScreen({super.key});

  @override
  State<NurserySongsScreen> createState() => _NurserySongsScreenState();
}

class _NurserySongsScreenState extends State<NurserySongsScreen> {
  final AudioPlayer _audioPlayer = AudioPlayer();

  bool _isPlaying = false;
  int _currentSongIndex = 0;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  double _volume = 0.8;

  final List<SongTrack> _playlist = [
    SongTrack(
      title: 'Twinkle Twinkle Little Star',
      artist: 'Nursery Melodies',
      emoji: '⭐',
      url: 'https://cdn.freesound.org/previews/512/512471_10686940-lq.mp3',
      themeColor: Colors.amber,
    ),
    SongTrack(
      title: 'Old MacDonald Had a Farm',
      artist: 'Fun Kids Rhymes',
      emoji: '🐥',
      url: 'https://cdn.freesound.org/previews/612/612095_11861866-lq.mp3',
      themeColor: Colors.orange,
    ),
    SongTrack(
      title: 'Alphabet Song & ABCs',
      artist: 'Learning Beats',
      emoji: '🔤',
      url: 'https://cdn.freesound.org/previews/415/415804_5121236-lq.mp3',
      themeColor: Colors.purple,
    ),
    SongTrack(
      title: 'Wheels on the Bus',
      artist: 'Happy Toddlers',
      emoji: '🚌',
      url: 'https://cdn.freesound.org/previews/538/538148_10686940-lq.mp3',
      themeColor: Colors.teal,
    ),
  ];

  @override
  void initState() {
    super.initState();

    _audioPlayer.onPlayerStateChanged.listen((state) {
      if (mounted) {
        setState(() {
          _isPlaying = state == PlayerState.playing;
        });
      }
    });

    _audioPlayer.onDurationChanged.listen((newDuration) {
      if (mounted) {
        setState(() {
          _duration = newDuration;
        });
      }
    });

    _audioPlayer.onPositionChanged.listen((newPosition) {
      if (mounted) {
        setState(() {
          _position = newPosition;
        });
      }
    });
  }

  Future<void> _playSong(int index) async {
    try {
      final song = _playlist[index];
      setState(() {
        _currentSongIndex = index;
      });
      await _audioPlayer.stop();
      await _audioPlayer.play(UrlSource(song.url));
      await _audioPlayer.setVolume(_volume);
    } catch (e) {
      debugPrint("Audio playback error: $e");
    }
  }

  Future<void> _togglePlayPause() async {
    if (_isPlaying) {
      await _audioPlayer.pause();
    } else {
      final song = _playlist[_currentSongIndex];
      await _audioPlayer.play(UrlSource(song.url));
    }
  }

  Future<void> _nextSong() async {
    int next = (_currentSongIndex + 1) % _playlist.length;
    await _playSong(next);
  }

  Future<void> _prevSong() async {
    int prev = (_currentSongIndex - 1 + _playlist.length) % _playlist.length;
    await _playSong(prev);
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentSong = _playlist[_currentSongIndex];

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const Text('🎵 Nursery Songs Player',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: const Color(0xFF1E293B),
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.all(20.0),
          child: Column(
            children: [
              // Now Playing Artwork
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
                      style: const TextStyle(fontSize: 80),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      currentSong.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      currentSong.artist,
                      style: const TextStyle(fontSize: 13, color: Colors.white54),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Progress Bar & Durations
              Column(
                children: [
                  Slider(
                    activeColor: currentSong.themeColor,
                    inactiveColor: Colors.white24,
                    min: 0,
                    max: _duration.inSeconds.toDouble() > 0 ? _duration.inSeconds.toDouble() : 1.0,
                    value: _position.inSeconds.toDouble().clamp(
                          0.0,
                          _duration.inSeconds.toDouble() > 0 ? _duration.inSeconds.toDouble() : 1.0,
                        ),
                    onChanged: (val) async {
                      final position = Duration(seconds: val.toInt());
                      await _audioPlayer.seek(position);
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_formatDuration(_position), style: const TextStyle(color: Colors.white54, fontSize: 12)),
                        Text(_formatDuration(_duration), style: const TextStyle(color: Colors.white54, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),

              // Playback Controls (Prev, Play/Pause, Next)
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
              const SizedBox(height: 12),

              // Volume Slider
              Row(
                children: [
                  const Icon(Icons.volume_down, color: Colors.white54, size: 20),
                  Expanded(
                    child: Slider(
                      value: _volume,
                      min: 0.0,
                      max: 1.0,
                      activeColor: currentSong.themeColor,
                      inactiveColor: Colors.white12,
                      onChanged: (val) {
                        setState(() => _volume = val);
                        _audioPlayer.setVolume(val);
                      },
                    ),
                  ),
                  const Icon(Icons.volume_up, color: Colors.white54, size: 20),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

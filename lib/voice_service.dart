import 'package:flutter_tts/flutter_tts.dart';

class VoiceService {
  static final FlutterTts _tts = FlutterTts();
  static DateTime? _lastSpokenTime;
  static const Duration _cooldown = Duration(seconds: 8);

  static Future<void> init() async {
    try {
      await _tts.setLanguage("en-US");
      await _tts.setPitch(1.0);
      await _tts.setSpeechRate(0.45);
    } catch (e) {
      // Fallback if TTS not supported on some emulators
    }
  }

  static Future<void> speakAlert(String text) async {
    final now = DateTime.now();
    if (_lastSpokenTime == null || now.difference(_lastSpokenTime!) > _cooldown) {
      _lastSpokenTime = now;
      try {
        await _tts.stop();
        await _tts.speak(text);
      } catch (e) {
        // Fallback
      }
    }
  }

  static Future<void> speakNow(String text) async {
    _lastSpokenTime = DateTime.now();
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {
      // Fallback
    }
  }

  static Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {
      // Ignored
    }
  }
}
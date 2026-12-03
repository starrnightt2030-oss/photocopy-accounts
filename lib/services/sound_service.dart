import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

enum AppSound { save, cash, alert, unlock }

/// Short sound cues for saving, receiving money and alerts.
class SoundService {
  final AudioPlayer _player = AudioPlayer();
  bool enabled = true;

  Future<void> play(AppSound s) async {
    if (!enabled) return;
    try {
      await _player.stop();
      await _player.play(AssetSource('sounds/${s.name}.wav'), volume: 0.7);
    } catch (_) {
      // A missing audio device must never break a save.
    }
    if (s == AppSound.alert) HapticFeedback.mediumImpact();
  }
}

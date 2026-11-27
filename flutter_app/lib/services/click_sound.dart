import 'package:audioplayers/audioplayers.dart';

/// Reuses the original menu sound. Audio availability never gates navigation.
class ClickSound {
  static AudioPlayer? _player;
  static Future<void> initialize() async {
    try {
      final player = AudioPlayer();
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setSource(AssetSource('ui/button.wav'));
      _player = player;
    } catch (_) {
      // Some devices or browser autoplay policies may reject sound playback.
    }
  }

  static Future<void> play() async {
    try {
      await _player?.seek(Duration.zero);
      await _player?.resume();
    } catch (_) {
      // The original UI also treats the click as optional feedback.
    }
  }
}

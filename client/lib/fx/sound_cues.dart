import 'dart:async';

import '../platform/browser.dart';
import '../theme/core_tokens.dart';
import '../theme/tokens.dart';

const cueAudioId = 'kookbox-cues';

String cueAssetKey(String sound) => 'assets/sounds/$sound.wav';

/// Plays theme sound cues on one audio element, dropping cues that arrive too
/// close together or while the browser refuses playback.
class SoundCuePlayer {
  SoundCuePlayer(
    this._browser, {
    this.cooldownMs = 1200,
    this.debug = false,
    String id = cueAudioId,
  }) : _out = _browser.createAudio(id: id) {
    if (debug) {
      _events = _out.events.listen((e) => _log('audio ${e.name}'));
    }
  }

  final Browser _browser;
  final AudioOutput _out;
  final double cooldownMs;
  final bool debug;
  StreamSubscription<AudioEvent>? _events;
  bool muted = false;
  double? _lastMs;
  void Function()? _unlock;
  bool _disposed = false;

  bool get blocked => _unlock != null;

  void play(SoundSlot slot, ThemeTokens tokens) {
    final sound = tokens[Tk.sound(slot)];
    if (muted || blocked || sound is! String || sound == soundOff) return;
    final now = _browser.monotonicMs;
    final last = _lastMs;
    if (slot != SoundSlot.event && last != null && now - last < cooldownMs) {
      return;
    }
    _lastMs = now;
    _log('${slot.name} $sound');
    unawaited(_start(sound, tokens[Tk.soundVolume] as double? ?? 1));
  }

  /// Plays [sound] regardless of mute and cooldown; call from a user gesture.
  void preview(String sound, double volume) {
    if (sound == soundOff) return _out.stop();
    unawaited(_start(sound, volume));
  }

  Future<void> _start(String sound, double volume) async {
    _out
      ..stop()
      ..volume = volume;
    try {
      await _out.play(_browser.assetUrl(cueAssetKey(sound)));
    } on PlaybackBlocked {
      _log('blocked');
      _block();
    } catch (e) {
      _log('failed $e');
    }
  }

  void _block() {
    if (_disposed || _unlock != null) return;
    _unlock = _browser.onActivation(() {
      _unlock?.call();
      _unlock = null;
    });
  }

  void _log(String message) {
    // ignore: avoid_print
    if (debug) print('cue $message');
  }

  void dispose() {
    _disposed = true;
    _unlock?.call();
    _unlock = null;
    unawaited(_events?.cancel());
    _out.dispose();
  }
}

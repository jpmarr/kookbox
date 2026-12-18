import 'dart:async';

import '../platform/browser.dart';
import '../theme/core_tokens.dart';
import '../theme/tokens.dart';

const cueAudioId = 'kookbox-cues';

String cueAssetKey(String sound) => 'assets/sounds/$sound.wav';

class SoundCuePlayer {
  SoundCuePlayer(
    this._browser, {
    this.cooldownMs = 1200,
    this.debug = false,
    bool primeOnGesture = false,
    String id = cueAudioId,
  }) : _out = _browser.createAudio(id: id) {
    if (debug) {
      _events = _out.events.listen((e) => _log('audio ${e.name}'));
    }
    if (primeOnGesture) _armPrime();
  }

  final Browser _browser;
  final AudioOutput _out;
  final double cooldownMs;
  final bool debug;
  StreamSubscription<AudioEvent>? _events;
  bool _muted = false;
  bool _blocked = false;
  double? _lastMs;
  void Function()? _unlock;
  bool _disposed = false;

  bool get blocked => _blocked;

  bool get muted => _muted;
  set muted(bool value) {
    _muted = value;
    if (value) _out.stop();
  }

  void play(SoundSlot slot, ThemeTokens tokens) {
    final sound = tokens[Tk.sound(slot)];
    final volume = tokens[Tk.soundVolume] as double? ?? 1;
    if (_muted || _blocked || volume <= 0) return;
    if (sound is! String || sound == soundOff) return;
    final now = _browser.monotonicMs;
    final last = _lastMs;
    if (slot != SoundSlot.event && last != null && now - last < cooldownMs) {
      return;
    }
    _lastMs = now;
    _log('${slot.name} $sound');
    unawaited(_start(sound, volume));
  }

  /// Plays [sound] regardless of mute and cooldown; call from a user gesture.
  void preview(String sound, double volume) {
    if (sound == soundOff || volume <= 0) return _out.stop();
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
      _blocked = true;
      _armPrime();
    } catch (e) {
      _log('failed $e');
    }
  }

  /// Browsers that unlock media per element need this one played inside a gesture.
  void _armPrime() {
    if (_disposed || _unlock != null) return;
    _unlock = _browser.onActivation(() {
      _out.prime(_browser.assetUrl(cueAssetKey(cueSounds.first)));
      _blocked = false;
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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/fx/sound_cues.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:kookbox_client/theme/tokens.dart';

import '../support/fakes.dart';

void main() {
  final skins = ProviderContainer().read(skinRegistryProvider);

  ThemeTokens tokens(Map<String, Object> patch, {String skin = 'neo-gel'}) =>
      skins[skin]!.schema.defaults.apply(TokenPatch(patch));

  late FakeBrowser browser;
  late SoundCuePlayer player;
  FakeAudio out() => browser.otherAudio[cueAudioId]!;

  setUp(() {
    browser = FakeBrowser();
    player = SoundCuePlayer(browser);
  });

  test('every skin declares the cue slots, all off by default', () {
    for (final skin in skins.values) {
      for (final slot in SoundSlot.values) {
        expect(skin.schema.specs[Tk.sound(slot)]!.choices, [
          soundOff,
          ...cueSounds,
        ]);
        expect(skin.schema.defaults[Tk.sound(slot)], soundOff);
      }
      expect(skin.schema.defaults[Tk.soundVolume], .6);
      final contrast = skin.schema.defaults.apply(skin.highContrast);
      expect(
        contrast.apply(
          TokenPatch({Tk.sound(SoundSlot.event): 'chime'}),
        )[Tk.sound(SoundSlot.event)],
        'chime',
        reason: '${skin.id} high contrast keeps sounds',
      );
    }
  });

  test('plays the slot sound at the theme volume', () async {
    player.play(
      SoundSlot.request,
      tokens({Tk.sound(SoundSlot.request): 'pop', Tk.soundVolume: .3}),
    );
    await pumpEventQueue();
    expect(out().played, ['assets/assets/sounds/pop.wav']);
    expect(out().volumes, [.3]);
  });

  test('off, muted and unset slots stay silent', () async {
    player.play(SoundSlot.request, tokens({}));
    player.muted = true;
    player.play(SoundSlot.track, tokens({Tk.sound(SoundSlot.track): 'pop'}));
    await pumpEventQueue();
    expect(out().played, isEmpty);
  });

  test('a cue inside the cooldown is dropped unless it is the event', () async {
    final t = tokens({
      Tk.sound(SoundSlot.request): 'pop',
      Tk.sound(SoundSlot.event): 'sleigh-bell',
    });
    player.play(SoundSlot.request, t);
    browser.monotonicMs = 500;
    player.play(SoundSlot.request, t);
    player.play(SoundSlot.event, t);
    browser.monotonicMs = 1800;
    player.play(SoundSlot.request, t);
    await pumpEventQueue();
    expect(out().played, [
      'assets/assets/sounds/pop.wav',
      'assets/assets/sounds/sleigh-bell.wav',
      'assets/assets/sounds/pop.wav',
    ]);
  });

  test(
    'a blocked cue waits for the next gesture before trying again',
    () async {
      final t = tokens({Tk.sound(SoundSlot.request): 'pop'});
      out().refuse = PlaybackBlocked();
      player.play(SoundSlot.request, t);
      await pumpEventQueue();
      expect(player.blocked, isTrue);
      expect(browser.gestures, hasLength(1));

      browser.monotonicMs = 5000;
      player.play(SoundSlot.request, t);
      await pumpEventQueue();
      expect(out().played, hasLength(1));

      out().refuse = null;
      browser.gesture();
      expect(player.blocked, isFalse);
      expect(browser.gestures, isEmpty);
      player.play(SoundSlot.request, t);
      await pumpEventQueue();
      expect(out().played, hasLength(2));
    },
  );

  test(
    'a blocked cue primes the element inside the unlocking gesture',
    () async {
      out().refuse = PlaybackBlocked();
      player.play(
        SoundSlot.request,
        tokens({Tk.sound(SoundSlot.request): 'pop'}),
      );
      await pumpEventQueue();
      browser.gesture();
      expect(out().primed, ['assets/assets/sounds/chime.wav']);
    },
  );

  test(
    'a display player primes on the first gesture without blocking cues',
    () async {
      final display = SoundCuePlayer(browser, primeOnGesture: true, id: 'd');
      final t = tokens({Tk.sound(SoundSlot.request): 'pop'});
      display.play(SoundSlot.request, t);
      await pumpEventQueue();
      expect(browser.otherAudio['d']!.played, hasLength(1));
      browser.gesture();
      expect(browser.otherAudio['d']!.primed, hasLength(1));
      expect(browser.gestures, isEmpty);
    },
  );

  test('muting stops a cue already playing', () {
    final stops = out().stops;
    player.muted = true;
    expect(out().stops, stops + 1);
  });

  test('a zero volume plays nothing', () async {
    player.play(
      SoundSlot.request,
      tokens({Tk.sound(SoundSlot.request): 'pop', Tk.soundVolume: 0.0}),
    );
    player.preview('pop', 0);
    await pumpEventQueue();
    expect(out().played, isEmpty);
  });

  test('other playback errors are swallowed', () async {
    out().refuse = StateError('aborted');
    player.play(
      SoundSlot.request,
      tokens({Tk.sound(SoundSlot.request): 'pop'}),
    );
    await pumpEventQueue();
    expect(player.blocked, isFalse);
  });

  test('preview ignores mute and cooldown; off stops', () async {
    player
      ..muted = true
      ..preview('ding', .5)
      ..preview('chime', .5)
      ..preview(soundOff, .5);
    await pumpEventQueue();
    expect(out().played, [
      'assets/assets/sounds/ding.wav',
      'assets/assets/sounds/chime.wav',
    ]);
    expect(out().stops, 4);
  });

  test('dispose releases the audio and any gesture listener', () async {
    out().refuse = PlaybackBlocked();
    player.play(
      SoundSlot.request,
      tokens({Tk.sound(SoundSlot.request): 'pop'}),
    );
    await pumpEventQueue();
    player.dispose();
    expect(browser.gestures, isEmpty);
    expect(out().disposed, isTrue);
  });
}

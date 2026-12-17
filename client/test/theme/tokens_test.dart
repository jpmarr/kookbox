import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/minimal/minimal_skin.dart';
import 'package:kookbox_client/skin/neo_gel/neo_gel_skin.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:kookbox_client/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

final _schema = TokenSchema(
  const [
    TokenSpec.color('c'),
    TokenSpec.number('n', min: 0, max: 10),
    TokenSpec.choice('k', ['a', 'b']),
    TokenSpec.flag('f'),
  ],
  {'c': const Color(0xFF000000), 'n': 2.0, 'k': 'a', 'f': false},
);

void main() {
  test('both skins meet the core contract', () {
    const NeoGelSkin().verify();
    const MinimalSkin().verify();
  });

  test('a schema rejects duplicates, bad defaults and undeclared defaults', () {
    expect(
      () => TokenSchema(
        const [TokenSpec.flag('f'), TokenSpec.flag('f')],
        {'f': true},
      ),
      throwsArgumentError,
    );
    expect(
      () => TokenSchema(const [TokenSpec.color('c')], {'c': 3.0}),
      throwsArgumentError,
    );
    expect(
      () => TokenSchema(
        const [TokenSpec.number('n', min: 0, max: 1)],
        {'n': 5.0},
      ),
      throwsArgumentError,
    );
    expect(
      () => TokenSchema(const [TokenSpec.flag('f')], {'f': true, 'x': true}),
      throwsArgumentError,
    );
    expect(
      () => TokenSchema(const [TokenSpec.flag('f')], {}),
      throwsArgumentError,
    );
  });

  test('requireAll catches a missing or mistyped core token', () {
    expect(() => _schema.requireAll(coreTokenSpecs), throwsArgumentError);
    expect(
      () => _schema.requireAll(const [TokenSpec.flag('c')]),
      throwsArgumentError,
    );
  });

  test('validation keeps good values and reports each bad one', () {
    final v = _schema.validate({'c': '#FF8800', 'n': 4, 'k': 'b', 'f': true});
    expect(v.errors, isEmpty);
    expect(v.patch.values, {
      'c': const Color(0xFFFF8800),
      'n': 4.0,
      'k': 'b',
      'f': true,
    });

    final bad = _schema.validate({
      'c': 'orange',
      'n': 11,
      'k': 'z',
      'f': 'yes',
      'x': 1,
    });
    expect(bad.patch.isEmpty, isTrue);
    expect(bad.errors.map((e) => e.key), ['c', 'n', 'k', 'f', 'x']);
    expect(bad.errors.last.message, 'unknown token');
  });

  test('eight-digit colours carry alpha', () {
    final v = _schema.validate({'c': '#80FF0000'});
    expect(v.patch.values['c'], const Color(0x80FF0000));
    expect(formatHexColor(const Color(0x80FF0000)), '#80FF0000');
  });

  test('malformed JSON is an error, not a crash', () {
    expect(_schema.decode('{').errors.single.key, isNull);
    expect(_schema.decode('[1]').errors.single.message, contains('object'));
    expect(_schema.decode('{"n": 3}').patch.values, {'n': 3.0});
  });

  test('lerp interpolates colours and numbers and switches the rest', () {
    final a = _schema.defaults;
    final b = a.apply(
      _schema.validate({'c': '#FFFFFF', 'n': 4, 'k': 'b', 'f': true}).patch,
    );
    final mid = ThemeTokens.lerp(a, b, .25);
    expect(mid.number('n'), 2.5);
    expect(mid.color('c'), Color.lerp(a.color('c'), b.color('c'), .25));
    expect(mid.choice('k'), 'a');
    expect(mid.flag('f'), isFalse);
    expect(ThemeTokens.lerp(a, b, .5).choice('k'), 'b');
    final snapped = ThemeTokens.lerp(a, b, .25, snapPalette: true);
    expect(snapped.color('c'), b.color('c'));
    expect(snapped.number('n'), 2.5);
  });

  test('a patch cannot add keys the schema lacks', () {
    final t = _schema.defaults.apply(const TokenPatch({'zz': true}));
    expect(t.keys, isNot(contains('zz')));
  });

  test('NaN and infinity are not numbers', () {
    expect(_schema.validate({'n': double.nan}).errors, hasLength(1));
    expect(_schema.validate({'n': double.infinity}).errors, hasLength(1));
  });

  test('high contrast holds against any room palette', () {
    for (final skin in const [NeoGelSkin(), MinimalSkin()]) {
      for (final (surface, ink) in const [
        (Color(0xFF000000), Color(0xFFFFFFFF)),
        (Color(0xFFFFFFFF), Color(0xFF000000)),
      ]) {
        final t = skin.schema.defaults
            .apply(TokenPatch({Tk.surface: surface, Tk.onSurface: ink}))
            .apply(skin.highContrast);
        final a = t.color(Tk.surface).computeLuminance();
        final b = t.color(Tk.onSurface).computeLuminance();
        final ratio = (a > b ? a + .05 : b + .05) / (a > b ? b + .05 : a + .05);
        expect(ratio, greaterThan(7), reason: skin.id);
      }
    }
  });
}

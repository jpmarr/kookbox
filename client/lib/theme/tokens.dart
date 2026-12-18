import 'dart:convert';
import 'dart:ui' show Color, lerpDouble;

import 'package:flutter/foundation.dart';

enum TokenType { color, number, choice, flag }

@immutable
class TokenSpec {
  const TokenSpec.color(this.key)
    : type = TokenType.color,
      min = null,
      max = null,
      choices = const [];

  const TokenSpec.number(
    this.key, {
    required double this.min,
    required double this.max,
  }) : type = TokenType.number,
       choices = const [];

  const TokenSpec.choice(this.key, this.choices)
    : type = TokenType.choice,
      min = null,
      max = null;

  const TokenSpec.flag(this.key)
    : type = TokenType.flag,
      min = null,
      max = null,
      choices = const [];

  final String key;
  final TokenType type;
  final double? min, max;
  final List<String> choices;

  /// Null when [value] is a valid typed value for this spec.
  String? check(Object? value) => switch (type) {
    TokenType.color => value is Color ? null : 'expected a colour',
    TokenType.number =>
      value is! double || !value.isFinite
          ? 'expected a number'
          : value < min! || value > max!
          ? 'must be between $min and $max'
          : null,
    TokenType.choice =>
      value is String && choices.contains(value)
          ? null
          : 'must be one of ${choices.join(', ')}',
    TokenType.flag => value is bool ? null : 'expected true or false',
  };

  (Object?, String?) decode(Object? json) {
    final Object? value = switch (type) {
      TokenType.color => json is String ? parseHexColor(json) : null,
      TokenType.number => json is num ? json.toDouble() : null,
      _ => json,
    };
    if (value == null) {
      return (
        null,
        type == TokenType.color ? 'expected #RRGGBB or #AARRGGBB' : check(json),
      );
    }
    final error = check(value);
    return error == null ? (value, null) : (null, error);
  }
}

Color? parseHexColor(String s) {
  final m = RegExp(r'^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').firstMatch(s);
  if (m == null) return null;
  final hex = m.group(1)!;
  return Color(int.parse(hex.length == 6 ? 'ff$hex' : hex, radix: 16));
}

String formatHexColor(Color c) =>
    '#${c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

@immutable
class TokenError {
  const TokenError(this.key, this.message);

  final String? key;
  final String message;

  @override
  String toString() => key == null ? message : '$key: $message';

  @override
  bool operator ==(Object other) =>
      other is TokenError && other.key == key && other.message == message;

  @override
  int get hashCode => Object.hash(key, message);
}

@immutable
class TokenPatch {
  const TokenPatch([this.values = const {}]);

  final Map<String, Object> values;

  bool get isEmpty => values.isEmpty;
}

class TokenValidation {
  const TokenValidation(this.patch, this.errors);

  final TokenPatch patch;
  final List<TokenError> errors;
}

class TokenSchema {
  TokenSchema(Iterable<TokenSpec> specs, Map<String, Object> defaults)
    : specs = _index(specs),
      defaults = ThemeTokens._(Map.unmodifiable(defaults)) {
    for (final spec in this.specs.values) {
      if (!defaults.containsKey(spec.key)) {
        throw ArgumentError('no default for ${spec.key}');
      }
      final error = spec.check(defaults[spec.key]);
      if (error != null) {
        throw ArgumentError('default for ${spec.key}: $error');
      }
    }
    for (final key in defaults.keys) {
      if (!this.specs.containsKey(key)) {
        throw ArgumentError('default for undeclared token $key');
      }
    }
  }

  static Map<String, TokenSpec> _index(Iterable<TokenSpec> specs) {
    final out = <String, TokenSpec>{};
    for (final s in specs) {
      if (out.containsKey(s.key)) {
        throw ArgumentError('duplicate token ${s.key}');
      }
      out[s.key] = s;
    }
    return Map.unmodifiable(out);
  }

  final Map<String, TokenSpec> specs;
  final ThemeTokens defaults;

  void requireAll(Iterable<TokenSpec> required) {
    for (final r in required) {
      final s = specs[r.key];
      if (s == null) throw ArgumentError('missing core token ${r.key}');
      if (s.type != r.type) {
        throw ArgumentError('${r.key} must be a ${r.type.name}');
      }
    }
  }

  TokenValidation validate(Map<String, Object?> json) {
    final values = <String, Object>{};
    final errors = <TokenError>[];
    for (final MapEntry(:key, :value) in json.entries) {
      final spec = specs[key];
      if (spec == null) {
        errors.add(TokenError(key, 'unknown token'));
        continue;
      }
      final (typed, error) = spec.decode(value);
      if (error != null) {
        errors.add(TokenError(key, error));
      } else {
        values[key] = typed!;
      }
    }
    return TokenValidation(TokenPatch(Map.unmodifiable(values)), errors);
  }

  TokenValidation decode(String source) {
    final Object? json;
    try {
      json = jsonDecode(source);
    } on FormatException catch (e) {
      return TokenValidation(const TokenPatch(), [
        TokenError(null, 'not valid JSON: ${e.message}'),
      ]);
    }
    if (json is! Map<String, Object?>) {
      return const TokenValidation(TokenPatch(), [
        TokenError(null, 'expected a JSON object'),
      ]);
    }
    return validate(json);
  }
}

@immutable
class ThemeTokens {
  const ThemeTokens._(this._values);

  final Map<String, Object> _values;

  Iterable<String> get keys => _values.keys;

  Object? operator [](String key) => _values[key];

  Color color(String key) => _values[key]! as Color;
  double number(String key) => _values[key]! as double;
  String choice(String key) => _values[key]! as String;
  bool flag(String key) => _values[key]! as bool;

  ThemeTokens apply(TokenPatch patch) {
    if (patch.isEmpty) return this;
    final out = Map.of(_values);
    for (final MapEntry(:key, :value) in patch.values.entries) {
      if (out.containsKey(key)) out[key] = value;
    }
    return ThemeTokens._(Map.unmodifiable(out));
  }

  /// Keys only in [b] snap to [b]; with [snapPalette], colours and choices do too.
  static ThemeTokens lerp(
    ThemeTokens a,
    ThemeTokens b,
    double t, {
    bool snapPalette = false,
  }) {
    if (t <= 0 && identical(a, b)) return a;
    final out = <String, Object>{};
    for (final MapEntry(:key, :value) in b._values.entries) {
      final from = a._values[key];
      out[key] = switch ((from, value)) {
        (Color f, Color v) => snapPalette ? v : Color.lerp(f, v, t)!,
        (double f, double v) => lerpDouble(f, v, t)!,
        (null, _) => value,
        _ => snapPalette || t >= .5 ? value : from ?? value,
      };
    }
    return ThemeTokens._(Map.unmodifiable(out));
  }

  @override
  bool operator ==(Object other) =>
      other is ThemeTokens && mapEquals(other._values, _values);

  @override
  int get hashCode => Object.hashAllUnordered(
    _values.entries.map((e) => Object.hash(e.key, e.value)),
  );
}

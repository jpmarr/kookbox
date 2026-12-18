import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/theme/tokens.dart';

Object? _value(Object v) => v is Color ? formatHexColor(v) : v;

String exportSchema(Skin skin) {
  final specs = [
    for (final s in skin.schema.specs.values)
      {
        'key': s.key,
        'type': s.type.name,
        if (s.min != null) 'min': s.min,
        if (s.max != null) 'max': s.max,
        if (s.choices.isNotEmpty) 'choices': s.choices,
      },
  ];
  final defaults = {
    for (final k in skin.schema.defaults.keys)
      k: _value(skin.schema.defaults[k]!),
  };
  final fx = [for (final f in skin.supportedFx) f.name]..sort();
  return '${const JsonEncoder.withIndent('  ').convert({
    'id': skin.id,
    'specs': specs,
    'defaults': defaults,
    'fx': fx,
    'contrast': [for (final p in skin.contrastPairs) p.toJson()],
  })}\n';
}

void main() {
  final skins = ProviderContainer().read(skinRegistryProvider);
  final dir = Directory('../internal/theme/skins');
  final update = Platform.environment['UPDATE_SKIN_SCHEMAS'] == '1';

  for (final skin in skins.values) {
    test('the server copy of the ${skin.id} schema is current', () {
      final file = File('${dir.path}/${skin.id}.json');
      final want = exportSchema(skin);
      if (update) {
        dir.createSync(recursive: true);
        file.writeAsStringSync(want);
      }
      expect(
        file.existsSync() ? file.readAsStringSync() : '',
        want,
        reason: 'run make skin-schemas',
      );
    });
  }

  test('no stale server schema files', () {
    final names = dir.existsSync()
        ? [
            for (final f in dir.listSync().whereType<File>())
              if (f.path.endsWith('.json')) f.uri.pathSegments.last,
          ]
        : <String>[];
    expect(names.toSet(), {for (final id in skins.keys) '$id.json'});
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _rules = <String, RegExp>{
  'colour literal': RegExp(r'\bColor\(0x|\bColor\.from(ARGB|RGBO)\('),
  'Material colour': RegExp(r'\bColors\.(?!transparent\b)\w+'),
  'curve literal': RegExp(r'\bCurves\.\w+'),
  'animation duration literal': RegExp(
    r'\b(duration|reverseDuration)\s*:\s*(const\s+)?Duration\(',
  ),
};

const _scanned = ['lib/features', 'lib/ui', 'lib/fx'];
const _exempt = [
  'lib/features/motion_demo/',
  'lib/features/skins_demo/',
  'lib/features/fx_demo/',
];
final _optOut = RegExp(r'//\s*style-guard:\s*\S');

List<String> violations(String path, String source) => [
  for (final (i, line) in source.split('\n').indexed)
    if (!_optOut.hasMatch(line) && !line.trimLeft().startsWith('//'))
      for (final MapEntry(key: rule, value: re) in _rules.entries)
        if (re.hasMatch(line)) '$path:${i + 1}: $rule: ${line.trim()}',
];

void main() {
  test('the guard flags literals and honours a reasoned opt-out', () {
    expect(violations('f', 'color: Color(0xFF00FF00),'), hasLength(1));
    expect(violations('f', 'Color.fromARGB(1, 2, 3, 4)'), hasLength(1));
    expect(
      violations('f', 'style: TextStyle(color: Colors.redAccent)'),
      hasLength(1),
    );
    expect(violations('f', 'curve: Curves.easeIn,'), hasLength(1));
    expect(
      violations('f', 'duration: const Duration(milliseconds: 300),'),
      hasLength(1),
    );
    expect(
      violations('f', 'reverseDuration: Duration(seconds: 1)'),
      hasLength(1),
    );

    expect(violations('f', 'backgroundColor: Colors.transparent,'), isEmpty);
    expect(
      violations('f', 'Timer(const Duration(seconds: 5), tick);'),
      isEmpty,
    );
    expect(violations('f', 'final poll = Duration(seconds: 2);'), isEmpty);
    expect(violations('f', 'color: colors.onSurface,'), isEmpty);
    expect(violations('f', '// e.g. Colors.red'), isEmpty);
    expect(
      violations('f', 'curve: Curves.linear, // style-guard: test fixture'),
      isEmpty,
    );
    expect(
      violations('f', 'curve: Curves.linear, // style-guard:'),
      hasLength(1),
    );
  });

  test('feature widgets have no colour or motion literals', () {
    final found = <String>[];
    for (final dir in _scanned) {
      for (final f in Directory(dir).listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (_exempt.any(f.path.startsWith)) continue;
        found.addAll(violations(f.path, f.readAsStringSync()));
      }
    }
    expect(found, isEmpty, reason: found.join('\n'));
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/tag_edit.dart';

void main() {
  test('slugify keeps tags to lowercase words joined by dashes', () {
    expect(slugify('  Road Trip! '), 'road-trip');
    expect(slugify('80s/90s'), '80s-90s');
    expect(slugify('!!!'), '');
    expect(slugify('a' * 50), 'a' * 40);
    expect(slugify('${'a' * 39} b'), 'a' * 39);
  });

  test('a tag some tracks carry cycles through all, none and untouched', () {
    final e = TagEdit(4, {'party': 2}, ['party']);
    expect(e['party'], TagState.some);
    e.toggle('party');
    expect(e['party'], TagState.all);
    expect(e.add, ['party']);
    e.toggle('party');
    expect(e['party'], TagState.none);
    expect(e.remove, ['party']);
    e.toggle('party');
    expect(e['party'], TagState.some);
    expect(e.changed, isFalse);
  });

  test('other tags toggle between all and none', () {
    final e = TagEdit(2, {'disco': 2}, ['xmas', 'disco']);
    expect(e.names, ['disco', 'xmas']);
    e.toggle('xmas');
    e.toggle('disco');
    expect(e.add, ['xmas']);
    expect(e.remove, ['disco']);
    e.toggle('xmas');
    e.toggle('disco');
    expect(e.changed, isFalse);
  });

  test('a created tag goes on every track', () {
    final e = TagEdit(3, const {}, const []);
    expect(e.create(''), isFalse);
    expect(e.create('road-trip'), isTrue);
    expect(e.add, ['road-trip']);
    e.toggle('road-trip');
    expect(e.changed, isFalse);
  });
}

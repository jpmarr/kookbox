/// How many of a selection's tracks carry a tag.
enum TagState { none, some, all }

final _slugJunk = RegExp(r'[^a-z0-9]+');
final _slugEdges = RegExp(r'^-+|-+$');

/// Turns typed text into a tag name: lowercase letters, digits and dashes, at most 40.
String slugify(String input) {
  final s = input
      .toLowerCase()
      .replaceAll(_slugJunk, '-')
      .replaceAll(_slugEdges, '');
  return s.length <= 40 ? s : s.substring(0, 40).replaceAll(_slugEdges, '');
}

/// Edits the tags of a selection of [tracks] tracks. A tag some of them carry cycles through all, none and back
/// to untouched; others toggle between all and none.
class TagEdit {
  TagEdit(this.tracks, Map<String, int> counts, Iterable<String> known) {
    for (final name in {...known, ...counts.keys}) {
      final n = counts[name] ?? 0;
      _initial[name] = n == 0
          ? TagState.none
          : n >= tracks
          ? TagState.all
          : TagState.some;
    }
    _current.addAll(_initial);
  }

  final int tracks;
  final _initial = <String, TagState>{};
  final _current = <String, TagState>{};

  List<String> get names => _current.keys.toList()..sort();

  TagState operator [](String name) => _current[name] ?? TagState.none;

  void toggle(String name) {
    final now = this[name];
    _current[name] = switch ((_initial[name] ?? TagState.none, now)) {
      (TagState.some, TagState.some) => TagState.all,
      (TagState.some, TagState.all) => TagState.none,
      (TagState.some, TagState.none) => TagState.some,
      (_, TagState.all) => TagState.none,
      _ => TagState.all,
    };
  }

  /// Adds a new tag to every track; false when [name] isn't a valid tag.
  bool create(String name) {
    if (name.isEmpty) return false;
    _initial.putIfAbsent(name, () => TagState.none);
    _current[name] = TagState.all;
    return true;
  }

  List<String> get add => [
    for (final n in names)
      if (this[n] == TagState.all && _initial[n] != TagState.all) n,
  ];

  List<String> get remove => [
    for (final n in names)
      if (this[n] == TagState.none && _initial[n] != TagState.none) n,
  ];

  bool get changed => add.isNotEmpty || remove.isNotEmpty;
}

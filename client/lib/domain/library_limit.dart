import '../protocol/protocol.dart';

String? libraryLimitText(LibraryLimit? l) {
  if (l == null) return null;
  final tags = [
    if (l.onlyTags.isNotEmpty) 'tagged ${l.onlyTags.join(' or ')}',
    if (l.neverTags.isNotEmpty) 'not tagged ${l.neverTags.join(' or ')}',
  ].join(' and ');
  final parts = [
    if (tags.isNotEmpty)
      l.librarySearchOnly
          ? 'only tracks $tags'
          : 'the library shows only tracks $tags',
    if (l.librarySearchOnly) 'library only',
  ];
  return parts.isEmpty ? null : '${l.eventName}: ${parts.join(' · ')}';
}

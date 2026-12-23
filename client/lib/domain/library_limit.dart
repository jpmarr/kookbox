import '../protocol/protocol.dart';

/// Says how an event limits what may be requested; null when it doesn't.
String? libraryLimitText(LibraryLimit? l) {
  if (l == null) return null;
  final tags = [
    if (l.onlyTags.isNotEmpty) 'tagged ${l.onlyTags.join(' or ')}',
    if (l.neverTags.isNotEmpty) 'not tagged ${l.neverTags.join(' or ')}',
  ].join(' and ');
  final parts = [
    if (tags.isNotEmpty) 'only tracks $tags',
    if (l.librarySearchOnly) 'library only',
  ];
  return parts.isEmpty ? null : '${l.eventName}: ${parts.join(' · ')}';
}

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/library_limit.dart';
import 'package:kookbox_client/protocol/protocol.dart';

void main() {
  test('says how an event limits requests', () {
    expect(libraryLimitText(null), isNull);
    expect(libraryLimitText(ResolvedTheme().libraryLimit), isNull);
    expect(
      libraryLimitText(
        LibraryLimit(
          eventName: 'Christmas',
          onlyTags: ['christmas', 'winter'],
          neverTags: ['loud'],
          librarySearchOnly: true,
        ),
      ),
      'Christmas: only tracks tagged christmas or winter and not tagged loud '
      '· library only',
    );
    expect(
      libraryLimitText(
        LibraryLimit(eventName: 'Christmas', onlyTags: ['christmas']),
      ),
      'Christmas: the library shows only tracks tagged christmas',
    );
    expect(
      libraryLimitText(
        LibraryLimit(eventName: 'Quiz', librarySearchOnly: true),
      ),
      'Quiz: library only',
    );
  });
}

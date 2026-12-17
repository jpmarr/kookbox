import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/poll.dart';
import 'package:kookbox_client/protocol/protocol.dart';

Poll poll({
  List<String> keep = const [],
  List<String> skip = const ['u:sam'],
  PollOutcome outcome = PollOutcome.POLL_OUTCOME_UNSPECIFIED,
  int endsAt = 120000,
}) => Poll(
  startedByUserId: skip.isEmpty ? 'u:sam' : skip.first,
  keepUserIds: keep,
  skipUserIds: skip,
  outcome: outcome,
  endsAtUnixMs: Int64(endsAt),
  durationMs: 30000,
);

QueueEntry polled(Poll? p, {bool locked = false}) {
  final e = QueueEntry(id: 'a', locked: locked);
  if (p != null) e.poll = p;
  return e;
}

void main() {
  group('predict mirrors rules.Resolve', () {
    for (final (keep, skip, want) in [
      (0, 1, PollPhase.votedOff),
      (1, 1, PollPhase.tied),
      (1, 2, PollPhase.votedOff),
      (2, 1, PollPhase.kept),
      (0, 0, PollPhase.tied),
      (3, 3, PollPhase.tied),
    ]) {
      test('$keep keep, $skip skip', () => expect(predict(keep, skip), want));
    }
  });

  test('a new poll on the same entry has a new identity', () {
    final first = poll(endsAt: 1000);
    final again = poll(endsAt: 99000);
    expect(pollIdentity(first), isNot(pollIdentity(again)));
    expect(pollIdentity(first), pollIdentity(first.deepCopy()));
  });

  test('votes close at the deadline before the result arrives', () {
    expect(pollOpen(poll(), 119999), isTrue);
    expect(pollOpen(poll(), 120000), isFalse);
  });

  group('voteOptions', () {
    VoteOptions opts(
      QueueEntry e, {
      String? self = 'u:me',
      bool canStart = true,
      int now = 100000,
      bool skipping = false,
      bool spectator = false,
      PermissionWindow? quota,
      VoteChoice? pending,
    }) => voteOptions(
      e,
      self: self,
      canStart: canStart,
      serverNowMs: now,
      skipping: skipping,
      spectator: spectator,
      quota: quota,
      pending: pending,
    );

    test('no poll: start needs the permission and quota', () {
      expect(opts(polled(null)).start, isTrue);
      expect(opts(polled(null), canStart: false).any, isFalse);
      final spent = PermissionWindow(
        permission: 'vote',
        allowed: true,
        limited: true,
        remaining: 0,
      );
      expect(opts(polled(null), quota: spent).any, isFalse);
      expect(
        opts(polled(null), quota: PermissionWindow(allowed: false)).any,
        isFalse,
      );
    });

    test('joining a running poll is free', () {
      final o = opts(polled(poll()), canStart: false);
      expect((o.keep, o.skip, o.start), (true, true, false));
    });

    test('nothing to cast', () {
      expect(opts(polled(null, locked: true)).any, isFalse);
      expect(opts(polled(poll(keep: ['u:me']))).any, isFalse);
      expect(opts(polled(poll()), now: 120000).any, isFalse);
      expect(
        opts(polled(poll(outcome: PollOutcome.POLL_OUTCOME_KEPT))).any,
        isFalse,
      );
      expect(opts(polled(poll()), skipping: true).any, isFalse);
      expect(opts(polled(poll()), spectator: true).any, isFalse);
      expect(opts(polled(poll()), self: null).any, isFalse);
      expect(
        opts(polled(poll()), pending: VoteChoice.VOTE_CHOICE_KEEP).any,
        isFalse,
      );
    });
  });

  group('pollForecast', () {
    for (final (name, p, want) in [
      (
        'going',
        poll(skip: ['a', 'b'], keep: ['c']),
        'Going: 2 skip, 1 keep. 1 more keep vote saves it',
      ),
      (
        'staying',
        poll(skip: ['a'], keep: ['b', 'c']),
        'Staying: 2 keep, 1 skip. 2 more skip votes would vote it off',
      ),
      (
        'tied runs as staying',
        poll(skip: ['a'], keep: ['b']),
        'Staying: 1 keep, 1 skip. 1 more skip vote would vote it off',
      ),
      (
        'voted off',
        poll(
          keep: ['a'],
          skip: ['b', 'c'],
          outcome: PollOutcome.POLL_OUTCOME_VOTED_OFF,
        ),
        'Voted off, 2 to 1',
      ),
      (
        'tied',
        poll(
          keep: ['a', 'b'],
          skip: ['c', 'd'],
          outcome: PollOutcome.POLL_OUTCOME_TIED,
        ),
        'Tied 2 all: it stays',
      ),
      (
        'kept',
        poll(
          keep: ['a', 'b', 'c'],
          skip: ['d'],
          outcome: PollOutcome.POLL_OUTCOME_KEPT,
        ),
        'Kept, 3 to 1',
      ),
    ]) {
      test(name, () => expect(pollForecast(p), want));
    }
  });

  group('pollTooltip', () {
    String name(String id) => id == 'u:me' ? 'you' : id.substring(2);

    test('running', () {
      expect(
        pollTooltip(
          poll(skip: ['u:sam', 'u:me'], keep: ['u:ana']),
          name: name,
          serverNowMs: 101500,
        ),
        'Skip vote started by sam · 19s left · '
        'Going: 2 skip, 1 keep. 1 more keep vote saves it',
      );
    });

    test('failed', () {
      expect(
        pollTooltip(
          poll(
            skip: ['u:sam'],
            keep: ['u:ana'],
            outcome: PollOutcome.POLL_OUTCOME_TIED,
          ),
          name: name,
        ),
        "sam's skip vote failed: tied 1 all: it stays",
      );
    });
  });
}

import 'dart:math';

import '../net/room_connection.dart';
import '../protocol/protocol.dart';
import '../state/room_state.dart';
import 'notices.dart';

enum StripIcon { offline, banned, timer, open, closed, speaker }

enum StripTone { normal, warning, danger }

enum StripAction { retry, reload }

class StripLine {
  const StripLine(
    this.icon,
    this.runs, {
    this.tone = StripTone.normal,
    this.action,
  });

  final StripIcon icon;
  final List<TextRun> runs;
  final StripTone tone;
  final StripAction? action;

  @override
  bool operator ==(Object other) =>
      other is StripLine &&
      other.icon == icon &&
      other.tone == tone &&
      other.action == action &&
      _sameRuns(other.runs, runs);

  @override
  int get hashCode => Object.hash(icon, tone, action, Object.hashAll(runs));

  @override
  String toString() => runs.join();
}

bool _sameRuns(List<TextRun> a, List<TextRun> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

typedef StripState = ({StripLine? line, int? wakeInMs});

const connectingQuietMs = 1000;
const unlimitedNoticeMs = 12 * 3600 * 1000;
const countdownLimitMs = 3600 * 1000;

const _checking = StripLine(StripIcon.timer, [TextRun('Checking…')]);

class StripInput {
  const StripInput({
    required this.status,
    required this.room,
    required this.localNowMs,
    required this.serverNowMs,
    required this.statusSinceMs,
    required this.wallClock,
    this.retryAtLocalMs,
    this.self,
    this.personal = true,
    this.listening = false,
  });

  final LinkStatus status;
  final RoomState room;
  final int localNowMs;
  final int serverNowMs;

  /// Local time the link entered [status].
  final int statusSinceMs;
  final int? retryAtLocalMs;
  final String? self;

  /// Whether to include this user's own ban and quota.
  final bool personal;
  final bool listening;

  /// Formats a server instant as a wall-clock time, with the day when it isn't today.
  final String Function(int serverMs) wallClock;
}

StripState stripState(StripInput i) {
  final link = _link(i);
  if (link != null || i.status != LinkStatus.live) {
    return link ?? (line: null, wakeInMs: null);
  }
  final ban = i.personal ? _ban(i) : null;
  if (ban == null) {
    return (line: _held(i.room.held) ?? _offStream(i), wakeInMs: null);
  }
  if (!ban.hasUntilUnixMs()) {
    return (
      line: const StripLine(StripIcon.banned, [
        TextRun("You're banned"),
      ], tone: StripTone.danger),
      wakeInMs: null,
    );
  }
  final until = ban.untilUnixMs.toInt();
  return (
    line: StripLine(StripIcon.banned, [
      const TextRun("You're banned until "),
      TextRun(i.wallClock(until), strong: true),
    ], tone: StripTone.danger),
    wakeInMs: until - i.serverNowMs,
  );
}

StripLine? _held(String reason) => reason.isEmpty
    ? null
    : StripLine(StripIcon.offline, [
        TextRun(reason[0].toUpperCase() + reason.substring(1)),
      ], tone: StripTone.warning);

StripLine? _offStream(StripInput i) => i.listening && playingOffStream(i.room)
    ? const StripLine(StripIcon.speaker, [
        TextRun("This track is playing on the room's speakers only"),
      ])
    : null;

BanInfo? _ban(StripInput i) {
  final self = i.self;
  return self == null ? null : activeBan(i.room, self, i.serverNowMs);
}

typedef QuotaState = ({StripLine? line, String? badge, int? wakeInMs});

QuotaState quotaState(StripInput i) {
  const none = (line: null, badge: null, wakeInMs: null);
  if (i.status != LinkStatus.live || !i.personal) return none;
  final ban = _ban(i);
  if (ban != null) {
    return ban.hasUntilUnixMs()
        ? (
            line: null,
            badge: null,
            wakeInMs: ban.untilUnixMs.toInt() - i.serverNowMs,
          )
        : none;
  }
  final w = i.room.policy['request_track'];
  if (w == null) return none;
  final s = _quota(w, i);
  final line = s.line;
  final badge = line == null || line == _checking ? null : _badge(w, i);
  final wake = s.wakeInMs;
  if (badge == null || !badge.endsWith('h') || wake == null) {
    return (line: line, badge: badge, wakeInMs: wake);
  }
  final left = w.retryAtUnixMs.toInt() - i.serverNowMs;
  return (
    line: line,
    badge: badge,
    wakeInMs: min(wake, (left - 1) % 3600000 + 1),
  );
}

String? _badge(PermissionWindow w, StripInput i) {
  if (w.allowed) return w.limited ? '${w.remaining}' : null;
  if (!w.hasRetryAtUnixMs()) return '✕';
  final s = max(1, ((w.retryAtUnixMs.toInt() - i.serverNowMs) / 1000).ceil());
  if (s < 60) return '${s}s';
  if (s < 3600) return '${(s / 60).ceil()}m';
  return '${(s / 3600).ceil()}h';
}

StripState? _link(StripInput i) {
  final age = i.localNowMs - i.statusSinceMs;
  StripState quietly(String text) => age < connectingQuietMs
      ? (line: null, wakeInMs: connectingQuietMs - age)
      : (
          line: StripLine(StripIcon.offline, [
            TextRun(text),
          ], action: StripAction.retry),
          wakeInMs: null,
        );
  StripState fixed(String text, {StripAction? action}) => (
    line: StripLine(
      StripIcon.offline,
      [TextRun(text)],
      tone: StripTone.warning,
      action: action,
    ),
    wakeInMs: null,
  );
  switch (i.status) {
    case LinkStatus.live:
      return null;
    case LinkStatus.connecting:
      return quietly('Connecting…');
    case LinkStatus.reconnecting:
      final retry = i.retryAtLocalMs;
      final left = retry == null ? 0 : retry - i.localNowMs;
      if (left <= 0) return quietly('Reconnecting…');
      return (
        line: StripLine(
          StripIcon.offline,
          [const TextRun('Connection lost · retrying in '), _count(left)],
          tone: StripTone.warning,
          action: StripAction.retry,
        ),
        wakeInMs: _tick(left),
      );
    case LinkStatus.unauthorized:
      return fixed('Signed out');
    case LinkStatus.notMember:
      return fixed("You aren't a member of this room");
    case LinkStatus.roomNotFound:
      return fixed('No such room');
    case LinkStatus.reloadRequired:
      return fixed('A new version is available', action: StripAction.reload);
  }
}

StripState _quota(PermissionWindow w, StripInput i) {
  final now = i.serverNowMs;
  final resets = w.hasResetsAtUnixMs() ? w.resetsAtUnixMs.toInt() : null;
  final change = w.hasNextChangeAtUnixMs()
      ? w.nextChangeAtUnixMs.toInt()
      : null;
  final retry = w.hasRetryAtUnixMs() ? w.retryAtUnixMs.toInt() : null;

  if (!w.allowed) {
    if (retry == null) {
      return (
        line: const StripLine(StripIcon.closed, [
          TextRun('Requests are closed'),
        ], tone: StripTone.warning),
        wakeInMs: null,
      );
    }
    final left = retry - now;
    if (left <= 0) return (line: _checking, wakeInMs: null);
    return (
      line: StripLine(StripIcon.timer, [
        ..._when('You can request', left, retry, i),
      ], tone: StripTone.warning),
      wakeInMs: _wake(left),
    );
  }

  if (change != null && change <= now) return (line: _checking, wakeInMs: null);

  if (!w.limited) {
    if (change == null) return (line: null, wakeInMs: null);
    final left = change - now;
    if (left > unlimitedNoticeMs) {
      return (line: null, wakeInMs: left - unlimitedNoticeMs);
    }
    return (
      line: StripLine(StripIcon.open, [
        const TextRun('Unlimited requests until '),
        TextRun(i.wallClock(change), strong: true),
      ]),
      wakeInMs: left,
    );
  }

  final runs = [
    TextRun('${w.remaining}', strong: true),
    TextRun(' of ${w.limit} requests left'),
  ];
  final next = resets != null && (change == null || resets < change)
      ? resets
      : null;
  if (next == null) {
    return (
      line: StripLine(StripIcon.timer, runs),
      wakeInMs: change == null ? null : change - now,
    );
  }
  final left = next - now;
  if (left <= 0) return (line: _checking, wakeInMs: null);
  return (
    line: StripLine(StripIcon.timer, [
      ...runs,
      ..._when(' · another', left, next, i),
    ]),
    wakeInMs: min(_wake(left), change == null ? left : change - now),
  );
}

List<TextRun> _when(String lead, int left, int at, StripInput i) =>
    left < countdownLimitMs
    ? [TextRun('$lead in '), _count(left)]
    : [TextRun('$lead at '), TextRun(i.wallClock(at), strong: true)];

TextRun _count(int ms) => TextRun(formatSeconds(ms), strong: true);

String formatSeconds(int ms) {
  final s = max(0, (ms / 1000).ceil());
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

int _tick(int left) {
  final r = left % 1000;
  return r == 0 ? 1000 : r;
}

int _wake(int left) =>
    left < countdownLimitMs ? _tick(left) : left - countdownLimitMs + 1;

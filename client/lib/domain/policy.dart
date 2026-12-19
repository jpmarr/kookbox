import '../protocol/protocol.dart' as pb;

const dayMinutes = 24 * 60;
const weekMinutes = 7 * dayMinutes;
const maxRules = 32;
const maxQuotaCount = 1000;

/// Day bits, one per weekday with Sunday = 0, as the server's rules package.
const allDays = 0x7f;
const weekend = 1 << 6 | 1;
const workdays = allDays & ~weekend;

const quotaPermissions = ['request_track', 'request_album', 'vote', 'skip'];

const _dayNames = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const _longDayNames = [
  'sunday',
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
];

/// Monday first, for display.
const weekOrder = [1, 2, 3, 4, 5, 6, 0];

String dayName(int d) => _dayNames[d];

int _bitCount(int v) {
  var n = 0;
  for (; v != 0; v &= v - 1) {
    n++;
  }
  return n;
}

class TimeRule {
  const TimeRule({
    this.days = allDays,
    this.from = 0,
    this.to = dayMinutes,
    this.deny = false,
    this.count,
    this.windowMinutes,
  });

  final int days;

  /// Minutes since local midnight; [to] at or before [from] runs past midnight.
  final int from, to;
  final bool deny;
  final int? count, windowMinutes;

  bool get limited => !deny && count != null;
  bool get overnight => to <= from;
  bool get wholeDay => from == 0 && to == dayMinutes;
  int get width {
    final w = (to - from + dayMinutes) % dayMinutes;
    return w > 0 ? w : dayMinutes;
  }

  bool hasDay(int d) => days & (1 << d) != 0;

  TimeRule copyWith({
    int? days,
    int? from,
    int? to,
    bool? deny,
    int? Function()? count,
    int? Function()? windowMinutes,
  }) => TimeRule(
    days: days ?? this.days,
    from: from ?? this.from,
    to: to ?? this.to,
    deny: deny ?? this.deny,
    count: count != null ? count() : this.count,
    windowMinutes: windowMinutes != null ? windowMinutes() : this.windowMinutes,
  );

  /// The server's defaults: no days is every day, and an end of 00:00 is midnight.
  TimeRule normalize() {
    var t = to;
    if (t == 0) t = dayMinutes;
    return TimeRule(
      days: days == 0 ? allDays : days,
      from: from,
      to: t,
      deny: deny,
      count: deny ? null : count,
      windowMinutes: deny ? null : windowMinutes,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TimeRule &&
      other.days == days &&
      other.from == from &&
      other.to == to &&
      other.deny == deny &&
      other.count == count &&
      other.windowMinutes == windowMinutes;

  @override
  int get hashCode => Object.hash(days, from, to, deny, count, windowMinutes);

  @override
  String toString() => formatLegacy([this]);
}

bool sameRules(List<TimeRule> a, List<TimeRule> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

List<TimeRule> rulesFromProto(pb.PolicySpec spec) => [
  for (final pr in spec.rules)
    TimeRule(
      days: pr.days.fold(0, (w, d) => w | 1 << (d.value % 7)),
      from: pr.hasFromMinute() ? pr.fromMinute : 0,
      to: pr.hasToMinute() ? pr.toMinute : dayMinutes,
      deny: pr.deny,
      count: pr.hasQuotaCount() ? pr.quotaCount : null,
      windowMinutes: pr.hasQuotaWindowMinutes() ? pr.quotaWindowMinutes : null,
    ).normalize(),
];

pb.PolicySpec rulesToProto(List<TimeRule> rules) => pb.PolicySpec(
  rules: [
    for (final r in rules.map((r) => r.normalize()))
      pb.PolicyRule(
        days: r.days == allDays
            ? null
            : [
                for (final d in weekOrder)
                  if (r.hasDay(d)) pb.Weekday.valueOf(d == 0 ? 7 : d)!,
              ],
        fromMinute: r.wholeDay ? null : r.from,
        toMinute: r.wholeDay ? null : r.to,
        deny: r.deny ? true : null,
        quotaCount: r.limited ? r.count : null,
        quotaWindowMinutes: r.limited ? r.windowMinutes : null,
      ),
  ],
);

/// The first problem with [rules], or null.
String? validateRules(List<TimeRule> rules) {
  if (rules.isEmpty) return 'Add at least one rule';
  if (rules.length > maxRules) return 'At most $maxRules rules';
  for (var i = 0; i < rules.length; i++) {
    final r = rules[i];
    final problem = r.days & allDays == 0
        ? 'pick at least one day'
        : r.from < 0 || r.from >= dayMinutes
        ? 'the start must be from 00:00 to 23:59'
        : r.to < 0 || r.to > dayMinutes
        ? 'the end must be from 00:00 to 24:00'
        : r.deny || r.count == null
        ? null
        : r.count! < 1 || r.count! > maxQuotaCount
        ? 'allow from 1 to $maxQuotaCount uses'
        : r.windowMinutes == null ||
              r.windowMinutes! < 1 ||
              r.windowMinutes! > dayMinutes
        ? 'the window must be from 1 to $dayMinutes minutes'
        : null;
    if (problem != null) return 'Rule ${i + 1}: $problem';
  }
  return null;
}

String formatMinute(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

int? parseMinute(String s) {
  final parts = s.trim().split(':');
  if (parts.length != 2 || parts[1].length != 2) return null;
  if (parts[0].isEmpty || parts[0].length > 2) return null;
  final h = int.tryParse(parts[0]), m = int.tryParse(parts[1]);
  if (h == null || m == null || h < 0 || m < 0 || m > 59) return null;
  if (h > 24 || (h == 24 && m != 0)) return null;
  return h * 60 + m;
}

String daysLabel(int days) => switch (days) {
  allDays => 'Every day',
  workdays => 'Mon–Fri',
  weekend => 'Sat–Sun',
  _ => [
    for (final d in weekOrder)
      if (days & (1 << d) != 0) _dayNames[d],
  ].join(', '),
};

String perLabel(int count, int windowMinutes) =>
    '$count / ${switch (windowMinutes) {
      60 => 'hour',
      dayMinutes => 'day',
      _ when windowMinutes % 60 == 0 => '${windowMinutes ~/ 60} h',
      _ => '$windowMinutes min',
    }}';

String effectLabel(TimeRule r) => r.deny
    ? 'Deny'
    : r.limited
    ? 'Allow, ${r.count} per ${r.windowMinutes} min'
    : 'Allow';

class LegacyFormatException implements Exception {
  LegacyFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

int? _parseDay(String s) {
  final t = s.trim().toLowerCase();
  for (var d = 0; d < 7; d++) {
    if (t == _dayNames[d].toLowerCase() || t == _longDayNames[d]) return d;
  }
  return null;
}

/// Parses the legacy syntax `days;hh:mm-hh:mm;allow|disallow[,count,windowMinutes]` joined by `|`.
/// As in legacy (and the server), an end time includes its whole minute.
List<TimeRule> parseLegacy(String s) {
  if (s.trim().isEmpty) throw LegacyFormatException('Empty policy');
  final rules = <TimeRule>[];
  final specs = s.split('|');
  for (var i = 0; i < specs.length; i++) {
    try {
      rules.add(_parseLegacyRule(specs[i]).normalize());
    } on LegacyFormatException catch (e) {
      throw LegacyFormatException('Rule ${i + 1}: ${e.message}');
    }
  }
  final problem = validateRules(rules);
  if (problem != null) throw LegacyFormatException(problem);
  return rules;
}

TimeRule _parseLegacyRule(String spec) {
  final parts = spec.split(';');
  if (parts.length != 3) throw LegacyFormatException('want days;times;effect');
  final days = _parseLegacyDays(parts[0]);
  final (from, to) = _parseLegacyTimes(parts[1]);
  final fields = parts[2].trim().split(',');
  final bool deny;
  switch (fields[0].trim().toLowerCase()) {
    case 'allow' || 'allowed':
      deny = false;
    case 'disallow' || 'deny':
      deny = true;
    default:
      throw LegacyFormatException('unknown effect "${fields[0]}"');
  }
  int? count, window;
  if (fields.length == 3) {
    count = int.tryParse(fields[1].trim());
    window = int.tryParse(fields[2].trim());
    if (count == null || window == null) {
      throw LegacyFormatException('bad quota "${parts[2]}"');
    }
    if (deny) throw LegacyFormatException('only allow can have a quota');
    if (count < 1 || count > maxQuotaCount) {
      throw LegacyFormatException('allow from 1 to $maxQuotaCount uses');
    }
    if (window < 1 || window > dayMinutes) {
      throw LegacyFormatException('the window must be 1 to $dayMinutes min');
    }
  } else if (fields.length != 1) {
    throw LegacyFormatException('want effect or effect,count,windowMinutes');
  }
  return TimeRule(
    days: days,
    from: from,
    to: to,
    deny: deny,
    count: count,
    windowMinutes: window,
  );
}

int _parseLegacyDays(String s) {
  final t = s.trim();
  switch (t.toLowerCase()) {
    case '':
      return allDays;
    case 'weekday' || 'weekdays':
      return workdays;
    case 'weekend' || 'weekends':
      return weekend;
  }
  final dash = t.indexOf('-');
  if (dash >= 0) {
    final a = _parseDay(t.substring(0, dash));
    final b = _parseDay(t.substring(dash + 1));
    if (a == null || b == null) {
      throw LegacyFormatException('bad day range "$t"');
    }
    var w = 0;
    for (var d = a; ; d = (d + 1) % 7) {
      w |= 1 << d;
      if (d == b) return w;
    }
  }
  var w = 0;
  for (final f in t.split(',')) {
    final d = _parseDay(f);
    if (d == null) throw LegacyFormatException('unknown day "$f"');
    w |= 1 << d;
  }
  return w;
}

(int, int) _parseLegacyTimes(String s) {
  final t = s.trim();
  if (t.isEmpty) return (0, dayMinutes);
  final dash = t.indexOf('-');
  final from = dash < 0 ? null : parseMinute(t.substring(0, dash));
  var to = dash < 0 ? null : parseMinute(t.substring(dash + 1));
  if (from == null || to == null || from == dayMinutes) {
    throw LegacyFormatException('bad times "$t"');
  }
  if (to < dayMinutes) to++;
  return (from, to);
}

String formatLegacy(List<TimeRule> rules) => rules
    .map((r) => r.normalize())
    .map((r) => '${_legacyDays(r.days)};${_legacyTimes(r)};${_legacyEffect(r)}')
    .join('|');

String _legacyDays(int days) => switch (days) {
  allDays => '',
  workdays => 'Mon-Fri',
  _ => [
    for (var d = 0; d < 7; d++)
      if (days & (1 << d) != 0) _dayNames[d],
  ].join(','),
};

String _legacyTimes(TimeRule r) => r.wholeDay
    ? ''
    : '${formatMinute(r.from)}-${formatMinute((r.to + dayMinutes - 1) % dayMinutes)}';

String _legacyEffect(TimeRule r) =>
    '${r.deny ? 'disallow' : 'allow'}${r.limited ? ',${r.count},${r.windowMinutes}' : ''}';

int _category(int days) {
  final n = _bitCount(days);
  if (n == 1) return 0;
  if (days == allDays) return 3;
  if (days == workdays || days == weekend) return 2;
  return 1;
}

bool _moreSpecific(TimeRule a, TimeRule b) {
  final ca = _category(a.days), cb = _category(b.days);
  if (ca != cb) return ca < cb;
  final na = _bitCount(a.days), nb = _bitCount(b.days);
  if (na != nb) return na < nb;
  return a.width < b.width;
}

bool _beats(List<TimeRule> rules, int a, int b) =>
    _moreSpecific(rules[a], rules[b]) ||
    (!_moreSpecific(rules[b], rules[a]) && a < b);

bool _covers(TimeRule r, int day, int minute) {
  if (!r.overnight) {
    return r.hasDay(day) && minute >= r.from && minute < r.to;
  }
  return (r.hasDay(day) && minute >= r.from) ||
      (r.hasDay((day + 6) % 7) && minute < r.to);
}

/// The rule deciding [minute] on [day], or -1 when none does (denied).
int winnerAt(List<TimeRule> rules, int day, int minute) {
  var best = -1;
  for (var i = 0; i < rules.length; i++) {
    if (_covers(rules[i], day, minute) &&
        (best < 0 || _beats(rules, i, best))) {
      best = i;
    }
  }
  return best;
}

enum SpanKind { allowed, limited, denied }

class Span {
  const Span(this.from, this.to, this.kind, [this.count, this.windowMinutes]);
  final int from, to;
  final SpanKind kind;
  final int? count, windowMinutes;

  String get label => switch (kind) {
    SpanKind.allowed => 'unlimited',
    SpanKind.denied => 'closed',
    SpanKind.limited => perLabel(count!, windowMinutes!),
  };

  bool sameAs(Span o) =>
      o.kind == kind && o.count == count && o.windowMinutes == windowMinutes;
}

Span _spanFor(TimeRule? r, int minute) => r == null || r.deny
    ? Span(minute, minute + 1, SpanKind.denied)
    : r.limited
    ? Span(minute, minute + 1, SpanKind.limited, r.count, r.windowMinutes)
    : Span(minute, minute + 1, SpanKind.allowed);

/// One day's wall-clock timeline: adjacent minutes with the same outcome merge.
List<Span> daySpans(List<TimeRule> rules, int day) {
  final norm = [for (final r in rules) r.normalize()];
  final out = <Span>[];
  for (var m = 0; m < dayMinutes; m++) {
    final w = winnerAt(norm, day, m);
    final s = _spanFor(w < 0 ? null : norm[w], m);
    if (out.isNotEmpty && out.last.sameAs(s)) {
      final last = out.removeLast();
      out.add(
        Span(last.from, m + 1, last.kind, last.count, last.windowMinutes),
      );
    } else {
      out.add(s);
    }
  }
  return out;
}

/// Seven days of spans, indexed by weekday with Sunday = 0.
List<List<Span>> weekSpans(List<TimeRule> rules) => [
  for (var d = 0; d < 7; d++) daySpans(rules, d),
];

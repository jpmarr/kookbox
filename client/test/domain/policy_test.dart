import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/policy.dart';
import 'package:kookbox_client/protocol/protocol.dart' as pb;

const office = [
  TimeRule(days: workdays, from: 480, to: 1050, count: 2, windowMinutes: 60),
  TimeRule(),
  TimeRule(days: workdays, to: 480, deny: true),
];

void main() {
  test('proto round trip', () {
    const rules = office;
    final spec = rulesToProto(rules);
    expect(spec.rules[1].hasFromMinute(), isFalse);
    expect(spec.rules[1].days, isEmpty);
    expect(spec.rules[0].days.first, pb.Weekday.WEEKDAY_MONDAY);
    expect(rulesFromProto(spec), rules);
    final sunday = rulesToProto([const TimeRule(days: 1, deny: true)]);
    expect(sunday.rules.single.days, [pb.Weekday.WEEKDAY_SUNDAY]);
    expect(rulesFromProto(sunday).single.days, 1);
  });

  test('validate', () {
    expect(validateRules(const []), isNotNull);
    expect(validateRules(const [TimeRule()]), isNull);
    expect(validateRules(const [TimeRule(days: 0)]), contains('day'));
    expect(
      validateRules(const [TimeRule(count: 0, windowMinutes: 60)]),
      contains('Rule 1'),
    );
    expect(
      validateRules(const [TimeRule(count: 2, windowMinutes: 1441)]),
      isNotNull,
    );
  });

  group('timeline', () {
    test('the mockup week', () {
      final week = weekSpans(office);
      final mon = week[1];
      expect(mon.map((s) => (s.from, s.to, s.kind)), [
        (0, 480, SpanKind.denied),
        (480, 1050, SpanKind.limited),
        (1050, dayMinutes, SpanKind.allowed),
      ]);
      expect(mon[1].label, '2 / hour');
      expect(week[6].single.kind, SpanKind.allowed);
    });

    test('an overnight rule spills into the next day', () {
      final week = weekSpans(const [
        TimeRule(days: 1 << 5, from: 22 * 60, to: 120, deny: true),
        TimeRule(),
      ]);
      expect(week[5].last.from, 22 * 60);
      expect(week[5].last.kind, SpanKind.denied);
      expect(week[6].first.to, 120);
      expect(week[6].first.kind, SpanKind.denied);
      expect(week[4].single.kind, SpanKind.allowed);
    });

    test('equal ends run all day; uncovered time is denied', () {
      final week = weekSpans(const [
        TimeRule(days: 1 << 1, from: 600, to: 600),
      ]);
      expect(week[1].map((s) => s.kind), [SpanKind.denied, SpanKind.allowed]);
      expect(week[2].map((s) => s.kind), [SpanKind.allowed, SpanKind.denied]);
      expect(week[3].single.kind, SpanKind.denied);
    });

    test('specificity: a single day beats a range, then the earlier rule', () {
      const rules = [
        TimeRule(days: 1 << 1 | 1 << 2 | 1 << 3),
        TimeRule(days: 1 << 1, deny: true),
      ];
      expect(winnerAt(rules, 1, 600), 1);
      const tie = [TimeRule(), TimeRule(deny: true)];
      expect(winnerAt(tie, 1, 600), 0);
      const narrow = [TimeRule(), TimeRule(from: 600, to: 660, deny: true)];
      expect(winnerAt(narrow, 1, 630), 1);
    });
  });

  test('labels', () {
    expect(daysLabel(allDays), 'Every day');
    expect(daysLabel(workdays), 'Mon–Fri');
    expect(daysLabel(1 | 1 << 3), 'Wed, Sun');
    expect(perLabel(2, 60), '2 / hour');
    expect(perLabel(3, 30), '3 / 30 min');
    expect(perLabel(5, dayMinutes), '5 / day');
  });
}

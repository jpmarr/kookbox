import 'package:clock/clock.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/policy.dart';
import '../../domain/roster.dart';
import '../../protocol/protocol.dart' as pb;
import '../../state/providers.dart';
import '../../skin/skin_scope.dart';
import '../../theme/core_tokens.dart';
import 'admin_ui.dart';
import 'policy_section.dart';

const policyLimited = Color(0xFFFFC94D); // style-guard: no core warning token

Color spanColor(BuildContext context, SpanKind k) => switch (k) {
  SpanKind.allowed => adminGood,
  SpanKind.limited => policyLimited,
  SpanKind.denied => context.tokens.color(Tk.danger),
};

class RulesEditor extends StatelessWidget {
  const RulesEditor({
    super.key,
    required this.rules,
    required this.onChanged,
    required this.onValidity,
    this.inheritedFrom,
    this.missingRoomDefault = false,
    this.onCopyInherited,
    this.onRevertToInherited,
  });

  final List<TimeRule> rules;
  final ValueChanged<List<TimeRule>> onChanged;
  final void Function(String field, bool ok) onValidity;

  final String? inheritedFrom;
  final bool missingRoomDefault;
  final VoidCallback? onCopyInherited;
  final VoidCallback? onRevertToInherited;

  void _set(int i, TimeRule r) => onChanged([...rules]..[i] = r);

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    final inherited = inheritedFrom != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Rules · most specific wins',
          trailing: Wrap(
            spacing: 4,
            children: [
              if (onRevertToInherited != null)
                TextButton(
                  key: const Key('policy-inherit'),
                  onPressed: onRevertToInherited,
                  child: const Text('Use inherited'),
                ),
              if (inherited && onCopyInherited != null)
                TextButton(
                  key: const Key('policy-copy-inherited'),
                  onPressed: onCopyInherited,
                  child: const Text('Copy these rules'),
                ),
              TextButton.icon(
                key: const Key('policy-add-rule'),
                onPressed: () =>
                    onChanged([if (!inherited) ...rules, const TimeRule()]),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add rule'),
              ),
            ],
          ),
        ),
        if (inherited)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              'No rules of its own: follows $inheritedFrom. Own rules replace '
              "those entirely, and times they don't cover are closed.",
              key: const Key('policy-inherited'),
              style: small,
            ),
          ),
        if (missingRoomDefault)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              'No room default: people without role or own rules are '
              'closed out.',
              key: const Key('policy-no-default'),
              style: small,
            ),
          ),
        for (var i = 0; i < rules.length; i++)
          Opacity(
            opacity: inherited ? .5 : 1,
            child: IgnorePointer(
              ignoring: inherited,
              child: _RuleRow(
                key: ValueKey(('rule', i, rules.length)),
                index: i,
                rule: rules[i],
                onChanged: (r) => _set(i, r),
                onValidity: (field, ok) => onValidity('$i-$field', ok),
                onDelete: () => onChanged([...rules]..removeAt(i)),
              ),
            ),
          ),
        if (rules.isEmpty && !missingRoomDefault)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text('No rules', style: small),
          ),
      ],
    );
  }
}

class _RuleRow extends StatefulWidget {
  const _RuleRow({
    super.key,
    required this.index,
    required this.rule,
    required this.onChanged,
    required this.onValidity,
    required this.onDelete,
  });

  final int index;
  final TimeRule rule;
  final ValueChanged<TimeRule> onChanged;
  final void Function(String field, bool ok) onValidity;
  final VoidCallback onDelete;

  @override
  State<_RuleRow> createState() => _RuleRowState();
}

enum _Effect { allow, limit, deny }

class _RuleRowState extends State<_RuleRow> {
  late final _from = TextEditingController(
    text: formatMinute(widget.rule.from),
  );
  late final _to = TextEditingController(text: formatMinute(widget.rule.to));
  late final _count = TextEditingController(text: '${widget.rule.count ?? 2}');
  late final _window = TextEditingController(
    text: '${widget.rule.windowMinutes ?? 60}',
  );

  @override
  void dispose() {
    for (final c in [_from, _to, _count, _window]) {
      c.dispose();
    }
    super.dispose();
  }

  _Effect get _effect => widget.rule.deny
      ? _Effect.deny
      : widget.rule.limited
      ? _Effect.limit
      : _Effect.allow;

  void _setEffect(_Effect e) {
    if (e != _Effect.limit) {
      widget.onValidity('count', true);
      widget.onValidity('window', true);
    }
    _applyEffect(e);
  }

  void _applyEffect(_Effect e) => widget.onChanged(
    widget.rule.copyWith(
      deny: e == _Effect.deny,
      count: () => e == _Effect.limit ? int.tryParse(_count.text) ?? 2 : null,
      windowMinutes: () =>
          e == _Effect.limit ? int.tryParse(_window.text) ?? 60 : null,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final r = widget.rule;
    final i = widget.index;
    final ink = context.tokens.color(Tk.onSurface);
    Widget field(
      String id,
      TextEditingController c,
      double width,
      bool Function(String) valid,
      ValueChanged<String> apply,
    ) => SizedBox(
      width: width,
      child: TextField(
        key: Key('policy-rule-$i-$id'),
        controller: c,
        textAlign: TextAlign.center,
        style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
        decoration: InputDecoration(
          isDense: true,
          errorText: valid(c.text) ? null : '',
          errorStyle: const TextStyle(fontSize: 0, height: 0),
        ),
        onChanged: (v) {
          setState(() {});
          final ok = valid(v);
          widget.onValidity(id, ok);
          if (ok) apply(v);
        },
      ),
    );

    final days = Wrap(
      spacing: 2,
      children: [
        for (final d in weekOrder)
          _DayToggle(
            key: Key('policy-rule-$i-day-$d'),
            label: dayName(d).substring(0, 2),
            on: r.hasDay(d),
            onTap: () {
              final next = r.days ^ (1 << d);
              if (next & allDays != 0) {
                widget.onChanged(r.copyWith(days: next));
              }
            },
          ),
      ],
    );

    final times = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        field(
          'from',
          _from,
          64,
          (v) => (parseMinute(v) ?? dayMinutes) < dayMinutes,
          (v) => widget.onChanged(r.copyWith(from: parseMinute(v))),
        ),
        const Text(' – '),
        field(
          'to',
          _to,
          64,
          (v) => parseMinute(v) != null,
          (v) => widget.onChanged(r.copyWith(to: parseMinute(v))),
        ),
      ],
    );

    bool inRange(String v, int max) => switch (int.tryParse(v)) {
      final n? => n >= 1 && n <= max,
      null => false,
    };

    final effect = Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownButton<_Effect>(
          key: Key('policy-rule-$i-effect'),
          value: _effect,
          isDense: true,
          onChanged: (e) => e == null ? null : _setEffect(e),
          items: const [
            DropdownMenuItem(value: _Effect.allow, child: Text('Allow')),
            DropdownMenuItem(value: _Effect.limit, child: Text('Allow N per')),
            DropdownMenuItem(value: _Effect.deny, child: Text('Deny')),
          ],
        ),
        if (_effect == _Effect.limit)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              field(
                'count',
                _count,
                48,
                (v) => inRange(v, maxQuotaCount),
                (v) => widget.onChanged(r.copyWith(count: () => int.parse(v))),
              ),
              const Text(' per '),
              field(
                'window',
                _window,
                56,
                (v) => inRange(v, dayMinutes),
                (v) => widget.onChanged(
                  r.copyWith(windowMinutes: () => int.parse(v)),
                ),
              ),
              const Text(' min'),
            ],
          ),
      ],
    );

    return Container(
      key: Key('policy-rule-$i'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: ink.withValues(alpha: .08))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 16,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [days, times, effect],
            ),
          ),
          IconButton(
            key: Key('policy-rule-$i-delete'),
            tooltip: 'Delete rule',
            icon: const Icon(Icons.delete_outline),
            onPressed: widget.onDelete,
          ),
        ],
      ),
    );
  }
}

class _DayToggle extends StatelessWidget {
  const _DayToggle({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
  });

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ink = t.color(Tk.onSurface);
    final accent = t.color(Tk.accent);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 30,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? accent.withValues(alpha: .22) : null,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: on ? accent : ink.withValues(alpha: .18)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: on ? FontWeight.w800 : FontWeight.w500,
            color: ink.withValues(alpha: on ? 1 : .55),
          ),
        ),
      ),
    );
  }
}

class WeekTimeline extends StatelessWidget {
  const WeekTimeline({
    super.key,
    required this.rules,
    required this.now,
    this.dimmed = false,
  });

  final List<TimeRule> rules;

  /// The room's wall clock, as a UTC-labelled civil time.
  final DateTime now;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final week = weekSpans(rules);
    final today = now.weekday % 7;
    final nowFrac = (now.hour * 60 + now.minute) / dayMinutes;
    final ink = context.tokens.color(Tk.onSurface);
    final small = TextStyle(fontSize: 11, color: ink.withValues(alpha: .6));

    Widget legend(SpanKind k, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, color: spanColor(context, k)),
        const SizedBox(width: 4),
        Text(label, style: small),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Week at a glance',
          trailing: Wrap(
            spacing: 10,
            children: [
              legend(SpanKind.allowed, 'allowed'),
              legend(SpanKind.limited, 'limited'),
              legend(SpanKind.denied, 'closed'),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 40),
          child: Row(
            children: [
              for (final h in [0, 3, 6, 9, 12, 15, 18, 21])
                Expanded(
                  child: Text(h.toString().padLeft(2, '0'), style: small),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Opacity(
          opacity: dimmed ? .5 : 1,
          child: Column(
            children: [
              for (final d in weekOrder)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 40,
                        child: Text(dayName(d), style: small),
                      ),
                      Expanded(
                        child: _DayBar(
                          key: Key('policy-day-$d'),
                          spans: week[d],
                          now: d == today ? nowFrac : null,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DayBar extends StatelessWidget {
  const _DayBar({super.key, required this.spans, this.now});

  final List<Span> spans;
  final double? now;

  @override
  Widget build(BuildContext context) {
    final ink = context.tokens.color(Tk.onSurface);
    return SizedBox(
      height: 22,
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          clipBehavior: Clip.none,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: Row(
                children: [
                  for (final s in spans)
                    Expanded(
                      flex: s.to - s.from,
                      child: Container(
                        color: spanColor(context, s.kind).withValues(
                          alpha: s.kind == SpanKind.denied ? .55 : .9,
                        ),
                        alignment: Alignment.center,
                        child:
                            s.kind != SpanKind.denied &&
                                box.maxWidth * (s.to - s.from) / dayMinutes > 70
                            ? Text(
                                s.label,
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF1A1A1A), // style-guard: label on a fixed light bar colour
                                ),
                              )
                            : null,
                      ),
                    ),
                ],
              ),
            ),
            if (now case final f?)
              Positioned(
                key: const Key('policy-now'),
                left: box.maxWidth * f - 1,
                top: -3,
                bottom: -3,
                child: Container(width: 2, color: ink),
              ),
          ],
        ),
      ),
    );
  }
}

class LegacyBox extends StatefulWidget {
  const LegacyBox({super.key, required this.rules, required this.onApply});

  final List<TimeRule> rules;
  final ValueChanged<List<TimeRule>> onApply;

  @override
  State<LegacyBox> createState() => _LegacyBoxState();
}

class _LegacyBoxState extends State<LegacyBox> {
  late final _text = TextEditingController(text: formatLegacy(widget.rules));
  String? _error;

  @override
  void didUpdateWidget(LegacyBox old) {
    super.didUpdateWidget(old);
    if (!sameRules(old.rules, widget.rules)) {
      _text.text = formatLegacy(widget.rules);
      _error = null;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _apply() {
    try {
      widget.onApply(parseLegacy(_text.text));
    } on LegacyFormatException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionTitle(
        'Legacy string',
        trailing: Wrap(
          spacing: 4,
          children: [
            TextButton(
              key: const Key('policy-legacy-copy'),
              onPressed: () => copyText(context, _text.text),
              child: const Text('Copy'),
            ),
            FilledButton.tonal(
              key: const Key('policy-legacy-apply'),
              onPressed: _apply,
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
      TextField(
        key: const Key('policy-legacy'),
        controller: _text,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
        decoration: InputDecoration(
          isDense: true,
          hintText:
              'Paste a legacy string, e.g. Mon-Fri;08:00-17:30;allow,2,60',
          errorText: _error,
        ),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _apply(),
      ),
    ],
  );
}

class PolicyPreviewPanel extends ConsumerWidget {
  const PolicyPreviewPanel({
    super.key,
    required this.roomId,
    required this.people,
    required this.selected,
    required this.nameOf,
    required this.unsaved,
    required this.onPick,
  });

  final String roomId;
  final List<Person> people;
  final String selected;
  final String Function(String) nameOf;
  final bool unsaved;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (roomId, selected);
    final async = ref.watch(policiesProvider(key));
    final offset = ref.watch(
      roomProvider(roomId).select((v) => v.serverOffsetMs ?? 0),
    );
    final small = Theme.of(context).textTheme.bodySmall;
    final ids = {selected, for (final p in people) p.userId};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'What applies now',
          trailing: IconButton(
            key: const Key('policy-preview-refresh'),
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh, size: 18),
            onPressed: () => ref.invalidate(policiesProvider(key)),
          ),
        ),
        DropdownButton<String>(
          key: const Key('policy-preview-person'),
          isExpanded: true,
          value: selected,
          onChanged: (v) => v == null ? null : onPick(v),
          items: [
            for (final id in ids)
              DropdownMenuItem(value: id, child: Text(nameOf(id))),
          ],
        ),
        if (unsaved)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Shows the saved rules', style: small),
          ),
        const SizedBox(height: 8),
        switch (async) {
          AsyncData(:final value) when value.hasPreview() => _lines(
            context,
            value.preview,
            clock.now().add(Duration(milliseconds: offset)),
          ),
          AsyncError(:final error) => Text(whyFailed(error)),
          _ => const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: CircularProgressIndicator()),
          ),
        },
      ],
    );
  }

  Widget _lines(BuildContext context, pb.PolicyPreview p, DateTime now) {
    final small = Theme.of(context).textTheme.bodySmall;
    final windows = p.window.windows;
    return Column(
      key: const Key('policy-preview'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < windows.length; i++) ...[
          _PreviewLine(
            window: windows[i],
            source: i < p.sources.length ? p.sources[i] : '',
            role: p.role,
            now: now,
          ),
        ],
        if (p.role.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Role: ${roleLabels[p.role] ?? p.role}', style: small),
          ),
      ],
    );
  }
}

String relativeTime(DateTime at, DateTime now) {
  final d = at.difference(now);
  if (d.isNegative) return 'now';
  if (d.inMinutes < 1) return 'in under a minute';
  if (d.inMinutes < 60) return 'in ${d.inMinutes} min';
  if (d.inHours < 24) {
    final m = d.inMinutes % 60;
    return 'in ${d.inHours} h${m == 0 ? '' : ' $m min'}';
  }
  return 'in ${d.inDays} day${d.inDays == 1 ? '' : 's'}';
}

class _PreviewLine extends StatelessWidget {
  const _PreviewLine({
    required this.window,
    required this.source,
    required this.role,
    required this.now,
  });

  final pb.PermissionWindow window;
  final String source;
  final String role;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final w = window;
    final small = Theme.of(context).textTheme.bodySmall;
    DateTime at(Int64 ms) => DateTime.fromMillisecondsSinceEpoch(ms.toInt());
    final (String status, ChipTone tone) = source.isEmpty
        ? ('No permission', ChipTone.bad)
        : w.limited
        ? (
            '${w.remaining} of ${perLabel(w.limit, w.windowMinutes)} left',
            w.remaining > 0 ? ChipTone.neutral : ChipTone.bad,
          )
        : w.allowed
        ? ('Allowed', ChipTone.good)
        : ('Closed', ChipTone.bad);
    final notes = [
      if (source.isNotEmpty)
        switch (source) {
          'user' => 'own rules',
          'role' => '${roleLabels[role] ?? role} role',
          _ => 'room default',
        },
      if (source.isNotEmpty && !w.allowed && w.hasRetryAtUnixMs())
        'next use ${relativeTime(at(w.retryAtUnixMs), now)}',
      if (source.isNotEmpty && w.hasNextChangeAtUnixMs())
        'rules change ${relativeTime(at(w.nextChangeAtUnixMs), now)}',
    ];
    return Padding(
      key: Key('policy-preview-${w.permission}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(quotaLabels[w.permission] ?? w.permission),
                if (notes.isNotEmpty) Text(notes.join(' · '), style: small),
              ],
            ),
          ),
          StatusChip(status, tone: tone),
        ],
      ),
    );
  }
}

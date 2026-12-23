import 'dart:convert';

import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/event_schedule.dart';
import '../../net/room_connection.dart';
import '../../protocol/protocol.dart' as pb;
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../state/providers.dart';
import '../../theme/contrast.dart';
import '../../theme/core_tokens.dart';
import '../../theme/resolver.dart';
import 'admin_ui.dart';
import 'contrast_panel.dart';
import 'events_tab.dart';
import 'tag_filter_lists.dart';
import 'tags_tab.dart';
import 'theme_preview.dart';
import 'theme_tab.dart' show encodeOverrides;
import 'token_controls.dart';

enum _Kind { once, yearly }

const _daysIn = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];

/// Contrast failures that [after] adds or worsens over [before], as the server judges a write.
List<ContrastResult> newFailures(
  List<ContrastResult> before,
  List<ContrastResult> after,
) {
  final was = {for (final r in before) r.pair.label: r};
  return [
    for (final r in after)
      if (!r.passes &&
          (was[r.pair.label] == null ||
              was[r.pair.label]!.passes ||
              r.ratio < was[r.pair.label]!.ratio))
        r,
  ];
}

/// The worst ratio per pair across [event] alone and with each overlapping event, the failures saving would add,
/// and the first event those failures come from.
({
  Map<String, ContrastResult> worst,
  Map<String, ContrastResult> failing,
  String? clash,
})
eventContrast(
  RoomThemeBase base,
  pb.RoomEvent event,
  List<pb.RoomEvent> overlapping,
) {
  final pairs = base.skin.contrastPairs;
  final baseline = checkContrast(
    pairs,
    resolveTheme(base.skin, room: base.room).tokens,
  );
  final worst = <String, ContrastResult>{};
  final failing = <String, ContrastResult>{};
  String? clash;
  for (final (who, with_) in [
    (null, const <pb.RoomEvent>[]),
    for (final o in overlapping) (o.name.isEmpty ? o.id : o.name, [o]),
  ]) {
    final results = checkContrast(
      pairs,
      previewTheme(base, event, with_).tokens,
    );
    for (final r in results) {
      if (worst[r.pair.label] case final w? when w.ratio <= r.ratio) continue;
      worst[r.pair.label] = r;
    }
    if (!event.enabled) continue;
    for (final f in newFailures(baseline, results)) {
      if (failing[f.pair.label] case final w? when w.ratio <= f.ratio) continue;
      failing[f.pair.label] = f;
      if (who != null) clash ??= who;
    }
  }
  return (worst: worst, failing: failing, clash: clash);
}

class EventFormPage extends ConsumerStatefulWidget {
  const EventFormPage({
    super.key,
    required this.roomId,
    required this.list,
    this.initial,
    this.dirty,
  });

  final ValueNotifier<bool>? dirty;

  final String roomId;
  final pb.ListRoomEventsResult list;

  /// The event being edited; null to create one.
  final pb.RoomEvent? initial;

  @override
  ConsumerState<EventFormPage> createState() => _EventFormPageState();
}

class _EventFormPageState extends ConsumerState<EventFormPage> {
  late final RoomThemeBase _base;
  late final TextEditingController _name, _id, _tags;
  late bool _idEdited, _enabled;
  late int _priority, _share;
  late _Kind _kind;
  late DateTime _from, _until;
  late pb.MonthDay _yearFrom, _yearTo;
  late Set<String> _fx;
  late List<String> _only, _never;
  late bool _limitLibrary, _searchOnly;
  late Map<String, Object?> _patch;
  final _dropped = <String>[];
  late final List<int> _savedBytes;
  bool _stack = false, _saving = false;
  final _unparsed = <String>{};
  late final DateTime _now = roomNow(widget.list);
  pb.EventSpan? _instants;
  (DateTime, DateTime)? _instantsAt;
  String? _serverError;

  bool get _isNew => widget.initial == null;

  @override
  void initState() {
    super.initState();
    _base = RoomThemeBase.of(ref, widget.roomId);
    final e = widget.initial ?? pb.RoomEvent(enabled: true, priority: 10);
    _name = TextEditingController(text: e.name);
    _id = TextEditingController(text: e.id);
    _idEdited = !_isNew;
    _tags = TextEditingController(text: e.seasonTags.join(', '));
    _enabled = e.enabled;
    _priority = e.priority;
    _share = e.seasonShare;
    _only = [...e.onlyTags];
    _never = [...e.neverTags];
    _limitLibrary = e.limitLibrary;
    _searchOnly = e.librarySearchOnly;
    final supported = _base.skin.supportedFx.map((f) => f.name).toSet();
    _fx = {...e.fx.where(supported.contains)};
    _dropped.addAll(e.fx.where((f) => !supported.contains(f)));
    final raw = e.patchJson.trim().isEmpty
        ? const <String, Object?>{}
        : (jsonDecode(e.patchJson) as Map).cast<String, Object?>();
    final specs = _base.skin.schema.specs;
    _patch = {
      for (final MapEntry(:key, :value) in raw.entries)
        if (specs.containsKey(key)) key: value,
    };
    _dropped.addAll(raw.keys.where((k) => !specs.containsKey(k)));

    final now = _now;
    final hour = DateTime.utc(now.year, now.month, now.day, now.hour + 1);
    final span = e.hasOnce() ? onceSpan(e.once) : null;
    _kind = e.hasYearly() ? _Kind.yearly : _Kind.once;
    _from = span?.$1 ?? hour;
    _until = span?.$2 ?? hour.add(const Duration(hours: 3));
    if (span != null && e.once.startsAtUnixMs != 0) {
      _instants = pb.EventSpan(
        startsAtUnixMs: e.once.startsAtUnixMs,
        endsAtUnixMs: e.once.endsAtUnixMs,
      );
      _instantsAt = span;
    }
    _yearFrom = e.hasYearly() ? e.yearly.start : pb.MonthDay(month: 12, day: 1);
    _yearTo = e.hasYearly() ? e.yearly.end : pb.MonthDay(month: 12, day: 26);
    _savedBytes = _build().writeToBuffer();
  }

  @override
  void dispose() {
    _name.dispose();
    _id.dispose();
    _tags.dispose();
    super.dispose();
  }

  List<String> get _tagList => _tags.text
      .split(RegExp(r'[,\s]+'))
      .map((t) => t.trim().toLowerCase())
      .where((t) => t.isNotEmpty)
      .toSet()
      .toList();

  bool get _filters => _only.isNotEmpty || _never.isNotEmpty;

  pb.RoomEvent _build() {
    final e = pb.RoomEvent(
      id: _id.text.trim(),
      name: _name.text.trim(),
      priority: _priority,
      enabled: _enabled,
      patchJson: encodeOverrides(_patch),
      fx: _fx.toList()..sort(),
      seasonTags: _tagList,
      seasonShare: _tagList.isEmpty ? 0 : _share,
      onlyTags: _only,
      neverTags: _never,
      limitLibrary: _filters && _limitLibrary,
      librarySearchOnly: _searchOnly,
    );
    if (_kind == _Kind.once) {
      e.once = pb.EventSpan(
        startsLocal: formatLocal(_from),
        endsLocal: formatLocal(_until),
      );
      if (_instantsAt == (_from, _until)) e.once.mergeFromMessage(_instants!);
    } else {
      e.yearly = pb.YearlyWindow(start: _yearFrom, end: _yearTo);
    }
    return e;
  }

  /// Unchanged times go as the original instants, which wall-clock minutes can't always express.
  pb.RoomEvent _outgoing() {
    final e = _build();
    if (e.hasOnce() && e.once.startsAtUnixMs != 0) {
      e.once
        ..clearStartsLocal()
        ..clearEndsLocal();
    }
    return e;
  }

  bool get _dirty => !listEquals(_build().writeToBuffer(), _savedBytes);

  String? get _problem {
    if (_name.text.trim().isEmpty) return 'Give the event a name';
    if (!validSlug(_id.text.trim())) {
      return 'The id is 1-40 lowercase letters, digits or dashes';
    }
    if (_isNew && widget.list.events.any((e) => e.id == _id.text.trim())) {
      return 'Another event already uses this id';
    }
    if (_kind == _Kind.once && !_until.isAfter(_from)) {
      return 'The event must end after it starts';
    }
    return null;
  }

  void _edit(void Function() change) => setState(() {
    change();
    _serverError = null;
  });

  Future<void> _save() async {
    setState(() => _saving = true);
    String? error;
    try {
      await ref
          .read(roomProvider(widget.roomId).notifier)
          .send(
            pb.Command(
              putRoomEvent: pb.PutRoomEvent(
                event: _outgoing(),
                createOnly: _isNew,
              ),
            ),
          );
    } on CommandError catch (e) {
      error = e.error.detail.isEmpty ? '$e' : e.error.detail;
    } catch (e) {
      error = '$e';
    }
    if (!mounted) return;
    if (error == null) {
      showToast(context, ToastData('Event saved'));
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = false;
      _serverError = error;
    });
  }

  Future<void> _delete() async {
    final name = widget.initial!.name.isEmpty
        ? widget.initial!.id
        : widget.initial!.name;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete $name?'),
        content: const Text("The room's theme goes back to normal if it's on."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            key: const Key('event-delete-confirm'),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(roomProvider(widget.roomId).notifier)
          .send(
            pb.Command(
              deleteRoomEvent: pb.DeleteRoomEvent(id: widget.initial!.id),
            ),
          );
      if (mounted) Navigator.of(context).pop();
    } on CommandError catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _serverError = e.error.detail.isEmpty ? '$e' : e.error.detail;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _serverError = '$e';
        });
      }
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty || _saving) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text("This event's changes haven't been saved."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            key: const Key('event-discard'),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _pickTime(bool start) async {
    final current = start ? _from : _until;
    final day = await showDatePicker(
      context: context,
      initialDate: DateTime(current.year, current.month, current.day),
      firstDate: DateTime(min(_now.year - 1, current.year)),
      lastDate: DateTime(max(_now.year + 5, current.year), 12, 31),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null) return;
    final at = DateTime.utc(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    );
    _edit(() {
      if (start) {
        final length = _until.difference(_from);
        _from = at;
        if (!_until.isAfter(at)) _until = at.add(length);
      } else {
        _until = at;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final event = _build();
    final list = widget.list;
    final others = [
      for (final e in list.events)
        if (e.id != widget.initial?.id && e.id != event.id) e,
    ];
    final active = list.activeIds.toSet();
    final now = _now;
    final stackWith = _stack
        ? [
            for (final e in others)
              if (active.contains(e.id)) e,
          ]
        : const <pb.RoomEvent>[];
    final theme = previewTheme(_base, event, stackWith);
    final validation = _base.skin.schema.validate(_patch);
    final errors = {for (final e in validation.errors) e.key ?? '': e.message};
    final alone = previewTheme(_base, event, const []).tokens;
    final (:worst, :failing, :clash) = eventContrast(_base, event, [
      for (final o in others)
        if (o.enabled && overlaps(event, o, now)) o,
    ]);
    final issues =
        '${failing.length} contrast ${failing.length == 1 ? 'issue' : 'issues'}';
    final problem =
        _problem ??
        (_unparsed.isNotEmpty ? 'Finish typing the colour to save' : null) ??
        (errors.isNotEmpty ? 'Fix the invalid tokens to save' : null) ??
        (failing.isEmpty
            ? null
            : clash == null
            ? 'Fix $issues to save'
            : 'Unreadable alongside $clash: fix $issues to save');
    final live =
        ref.watch(roomProvider(widget.roomId).select((v) => v.status)) ==
        LinkStatus.live;
    final dirty = _dirty;
    widget.dirty?.value = dirty && !_saving;
    final canSave = live && !_saving && problem == null && dirty;

    final form = <Widget>[
      _section('Event', [
        TextField(
          key: const Key('event-name'),
          controller: _name,
          enabled: !_saving,
          decoration: const InputDecoration(labelText: 'Name'),
          onChanged: (v) => _edit(() {
            if (!_idEdited) _id.text = slugFor(v);
          }),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('event-id'),
          controller: _id,
          enabled: _isNew && !_saving,
          decoration: InputDecoration(
            labelText: 'Id',
            helperText: _isNew ? "Can't be changed later" : null,
          ),
          onChanged: (_) => _edit(() => _idEdited = true),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Expanded(child: Text('Enabled')),
            Switch(
              key: const Key('event-enabled'),
              value: _enabled,
              onChanged: _saving ? null : (v) => _edit(() => _enabled = v),
            ),
          ],
        ),
        _priorityRow(event, others, now),
      ]),
      _section('When', [
        SegmentedButton<_Kind>(
          key: const Key('event-schedule'),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: _Kind.once, label: Text('Once')),
            ButtonSegment(value: _Kind.yearly, label: Text('Every year')),
          ],
          selected: {_kind},
          onSelectionChanged: (v) => _edit(() => _kind = v.single),
        ),
        const SizedBox(height: 12),
        if (_kind == _Kind.once) ...[
          _timeRow('Starts', 'event-start', _from, () => _pickTime(true)),
          _timeRow(
            'Ends (not included)',
            'event-end',
            _until,
            () => _pickTime(false),
          ),
        ] else ...[
          _monthDayRow(
            'First day',
            'event-from',
            _yearFrom,
            (v) => _edit(() => _yearFrom = v),
          ),
          _monthDayRow(
            'Last day (included)',
            'event-to',
            _yearTo,
            (v) => _edit(() => _yearTo = v),
          ),
        ],
        const SizedBox(height: 6),
        Text(
          'Times are in ${list.timeZone.isEmpty ? "the room's zone" : list.timeZone}',
          style: _hint(context),
        ),
      ]),
      _section('Effects & music', [
        if (_base.skin.supportedFx.isEmpty)
          Text('This skin has no effects.', style: _hint(context)),
        Wrap(
          spacing: 8,
          children: [
            for (final f in _base.skin.supportedFx)
              FilterChip(
                key: Key('fx-${f.name}'),
                label: Text(tokenLabel(f.name)),
                selected: _fx.contains(f.name),
                onSelected: (on) =>
                    _edit(() => on ? _fx.add(f.name) : _fx.remove(f.name)),
              ),
          ],
        ),
        if (_dropped.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Not supported by the ${_base.skin.id} skin and removed on save: '
              '${_dropped.join(', ')}',
              key: const Key('event-dropped'),
              style: _hint(context),
            ),
          ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('event-tags'),
          controller: _tags,
          enabled: !_saving,
          decoration: const InputDecoration(
            labelText: 'Library tags',
            helperText:
                'Seasonal tracks with these tags play only while the event is on; '
                'the share boosts every track with them',
          ),
          onChanged: (_) => _edit(() {}),
        ),
        if (ref.watch(libraryTagsProvider(widget.roomId)).value
            case final known? when known.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              key: const Key('event-tag-suggestions'),
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final t in known)
                  if (!_tagList.contains(t.name))
                    ActionChip(
                      key: Key('event-tag-${t.name}'),
                      avatar: Icon(
                        t.seasonal ? Icons.celebration_outlined : Icons.add,
                        size: 16,
                      ),
                      label: Text(t.name),
                      onPressed: _saving
                          ? null
                          : () => _edit(
                              () =>
                                  _tags.text = [..._tagList, t.name].join(', '),
                            ),
                    ),
              ],
            ),
          ),
        if (_tagList.isNotEmpty)
          Row(
            children: [
              const Text('Share of the mix'),
              Expanded(
                child: Slider(
                  key: const Key('event-share'),
                  value: _share.toDouble(),
                  max: 100,
                  divisions: 20,
                  label: '$_share%',
                  onChanged: (v) => _edit(() => _share = v.round()),
                ),
              ),
              SizedBox(width: 44, child: Text('$_share%')),
            ],
          ),
      ]),
      _section('Limit the music', [
        Text(
          'Background play follows these tags while the event is on. An Only '
          "list replaces the room's own; Never adds to it.",
          style: _hint(context),
        ),
        const SizedBox(height: 10),
        TagFilterLists(
          keyPrefix: 'event',
          only: _only,
          never: _never,
          known:
              ref.watch(libraryTagsProvider(widget.roomId)).value ?? const [],
          emptyHint: "Empty: the room's own filler tags apply",
          enabled: !_saving,
          onChanged: (only, never) => _edit(() {
            _only = only;
            _never = never;
          }),
        ),
        const SizedBox(height: 10),
        _switchRow(
          'event-limit-library',
          'Limit the library to these tags',
          _filters
              ? 'The library shows only tracks that fit. Spotify and other '
                    'sources stay open unless you also turn on the next switch'
              : 'Pick a tag first',
          _filters && _limitLibrary,
          _filters ? (v) => _limitLibrary = v : null,
        ),
        _switchRow(
          'event-search-only',
          'Library search only',
          'No Spotify or other sources; only songs already in the library '
              'can be requested',
          _searchOnly,
          (v) => _searchOnly = v,
        ),
      ]),
      _section('Theme changes', [
        Text(
          'Only the tokens you change here are applied over the room theme.',
          style: _hint(context),
        ),
        const SizedBox(height: 8),
        TokenEditor(
          skin: _base.skin,
          tokens: alone,
          overridden: _patch.keys.toSet(),
          enabled: !_saving,
          errors: errors,
          failures: failing.values.toList(),
          onInvalid: (key, bad) {
            if (!mounted) return;
            setState(() => bad ? _unparsed.add(key) : _unparsed.remove(key));
          },
          onChanged: (key, json) => _edit(() {
            if (json == null) {
              _patch.remove(key);
            } else {
              _patch[key] = json;
            }
          }),
        ),
      ]),
    ];

    final preview = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          key: const Key('event-form-stack'),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('As if active')),
            ButtonSegment(value: true, label: Text('With active events')),
          ],
          selected: {_stack},
          onSelectionChanged: (v) => setState(() => _stack = v.single),
        ),
        const SizedBox(height: 12),
        Center(
          child: SizedBox(
            width: 300,
            child: ThemePreview(skin: _base.skin, theme: theme),
          ),
        ),
        const SizedBox(height: 14),
        ContrastPanel(
          results: worst.values.toList(),
          blocking: failing.keys.toSet(),
        ),
      ],
    );

    final bar = _FormBar(
      problem: _serverError ?? problem,
      serverError: _serverError != null,
      saving: _saving,
      canSave: canSave,
      onSave: _save,
      onDelete: _isNew ? null : _delete,
    );

    return PopScope(
      canPop: !_dirty || _saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_isNew ? 'New event' : 'Edit event')),
        body: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 980;
            return Column(
              children: [
                Expanded(
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: ListView(
                                padding: const EdgeInsets.all(20),
                                children: form,
                              ),
                            ),
                            SizedBox(
                              width: 380,
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.all(20),
                                child: preview,
                              ),
                            ),
                          ],
                        )
                      : ListView(
                          padding: const EdgeInsets.all(16),
                          children: [...form, preview],
                        ),
                ),
                bar,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _priorityRow(
    pb.RoomEvent event,
    List<pb.RoomEvent> others,
    DateTime now,
  ) {
    final rivals = [
      for (final o in others)
        if (o.enabled && overlaps(event, o, now)) o,
    ];
    String names(Iterable<pb.RoomEvent> l) =>
        l.map((e) => e.name.isEmpty ? e.id : e.name).join(', ');
    final beats = rivals.where((o) => winsOver(event, o));
    final loses = rivals.where((o) => !winsOver(event, o));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: Text('Priority')),
            IconButton(
              key: const Key('event-priority-down'),
              onPressed: _priority > -1000
                  ? () => _edit(() => _priority--)
                  : null,
              icon: const Icon(Icons.remove),
            ),
            SizedBox(
              width: 48,
              child: Text(
                '$_priority',
                key: const Key('event-priority'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              key: const Key('event-priority-up'),
              onPressed: _priority < 1000
                  ? () => _edit(() => _priority++)
                  : null,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        if (beats.isNotEmpty)
          Text('Wins over ${names(beats)}', style: _hint(context)),
        if (loses.isNotEmpty)
          Text(
            'Loses to ${names(loses)} where they change the same tokens',
            style: _hint(context),
          ),
      ],
    );
  }

  Widget _switchRow(
    String key,
    String title,
    String hint,
    bool value,
    ValueChanged<bool>? set,
  ) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title),
              Text(hint, style: _hint(context)),
            ],
          ),
        ),
        Switch(
          key: Key(key),
          value: value,
          onChanged: _saving || set == null ? null : (v) => _edit(() => set(v)),
        ),
      ],
    ),
  );

  Widget _timeRow(String label, String key, DateTime at, VoidCallback onTap) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(label),
            OutlinedButton.icon(
              key: Key(key),
              onPressed: _saving ? null : onTap,
              icon: const Icon(Icons.event, size: 18),
              label: Text(describeLocal(at)),
            ),
          ],
        ),
      );

  Widget _monthDayRow(
    String label,
    String key,
    pb.MonthDay value,
    ValueChanged<pb.MonthDay> onChanged,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        DropdownButton<int>(
          key: Key('$key-day'),
          value: value.day.clamp(1, _daysIn[value.month - 1]),
          items: [
            for (var d = 1; d <= _daysIn[value.month - 1]; d++)
              DropdownMenuItem(value: d, child: Text('$d')),
          ],
          onChanged: _saving
              ? null
              : (d) => onChanged(pb.MonthDay(month: value.month, day: d)),
        ),
        const SizedBox(width: 10),
        DropdownButton<int>(
          key: Key('$key-month'),
          value: value.month,
          items: [
            for (var m = 1; m <= 12; m++)
              DropdownMenuItem(value: m, child: Text(monthNames[m - 1])),
          ],
          onChanged: _saving
              ? null
              : (m) => onChanged(
                  pb.MonthDay(
                    month: m,
                    day: value.day.clamp(1, _daysIn[m! - 1]),
                  ),
                ),
        ),
      ],
    ),
  );

  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: AdminPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [SectionTitle(title), ...children],
      ),
    ),
  );
}

TextStyle _hint(BuildContext context) => TextStyle(
  fontSize: 12,
  color: context.tokens.color(Tk.onSurface).withValues(alpha: .65),
);

class _FormBar extends StatelessWidget {
  const _FormBar({
    required this.problem,
    required this.serverError,
    required this.saving,
    required this.canSave,
    required this.onSave,
    required this.onDelete,
  });

  final String? problem;
  final bool serverError, saving, canSave;
  final VoidCallback onSave;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.color(Tk.surface),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              if (onDelete != null)
                TextButton(
                  key: const Key('event-delete'),
                  onPressed: saving ? null : onDelete,
                  child: Text(
                    'Delete',
                    style: TextStyle(color: t.color(Tk.danger)),
                  ),
                ),
              const SizedBox(width: 8),
              Expanded(
                child: problem == null
                    ? const SizedBox.shrink()
                    : Text(
                        problem!,
                        key: serverError
                            ? const Key('event-server-error')
                            : const Key('event-problem'),
                        style: TextStyle(
                          color: serverError ? t.color(Tk.danger) : null,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
              FilledButton(
                key: const Key('event-save'),
                onPressed: canSave ? onSave : null,
                child: Text(saving ? 'Saving…' : 'Save event'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

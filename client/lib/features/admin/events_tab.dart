import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/event_schedule.dart';
import '../../net/room_connection.dart';
import '../../protocol/protocol.dart' as pb;
import '../../skin/registry.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../state/providers.dart';
import '../../theme/core_tokens.dart';
import '../../theme/resolver.dart';
import '../../theme/server_theme.dart';
import '../../theme/tokens.dart';
import 'admin_ui.dart';
import 'event_form.dart';
import 'theme_preview.dart';

final roomEventsProvider = FutureProvider.autoDispose
    .family<pb.ListRoomEventsResult, String>((ref, roomId) {
      ref.watch(roomJoinsProvider(roomId));
      final live = ref.watch(
        roomProvider(roomId).select((v) => v.status == LinkStatus.live),
      );
      if (!live) return Completer<pb.ListRoomEventsResult>().future;
      return ref
          .read(roomProvider(roomId).notifier)
          .send(pb.Command(listRoomEvents: pb.ListRoomEvents()))
          .then((r) {
            _fetchedAt[r.listRoomEvents] = DateTime.now();
            return r.listRoomEvents;
          });
    });

final _fetchedAt = Expando<DateTime>();

/// The room's wall clock now, advanced from when [list] was fetched.
DateTime roomNow(pb.ListRoomEventsResult list) {
  final at = parseLocal(list.nowLocal) ?? civilNow();
  final fetched = _fetchedAt[list];
  return fetched == null ? at : at.add(DateTime.now().difference(fetched));
}

class RoomThemeBase {
  RoomThemeBase(this.skin, this.room);

  factory RoomThemeBase.of(WidgetRef ref, String roomId) {
    final skins = ref.read(skinRegistryProvider);
    final t = ref.read(roomProvider(roomId)).room.theme;
    final skin = t == null
        ? skins[defaultSkinId]!
        : skins[themeFromProto(t, skins).skinId]!;
    final overrides = t == null
        ? const <String, Object?>{}
        : roomOverrides(t, skins);
    return RoomThemeBase(skin, skin.schema.validate(overrides).patch);
  }

  final Skin skin;
  final TokenPatch room;
}

EventOverlay overlayOf(pb.RoomEvent e, Skin skin) {
  final patch = e.patchJson.trim().isEmpty
      ? const <String, Object?>{}
      : (jsonDecode(e.patchJson) as Map).cast<String, Object?>();
  return EventOverlay(
    id: e.id,
    priority: e.priority,
    patch: skin.schema.validate(patch).patch,
    fx: {for (final f in e.fx) ...FxSlot.values.where((s) => s.name == f)},
  );
}

ResolvedTheme previewTheme(
  RoomThemeBase base,
  pb.RoomEvent event,
  List<pb.RoomEvent> stackWith,
) => resolveTheme(
  base.skin,
  room: base.room,
  events: [
    for (final e in stackWith)
      if (e.id != event.id) overlayOf(e, base.skin),
    overlayOf(event, base.skin),
  ],
);

class EventsTab extends ConsumerStatefulWidget {
  const EventsTab({super.key, required this.roomId, this.formDirty});

  final String roomId;

  final ValueNotifier<bool>? formDirty;

  @override
  ConsumerState<EventsTab> createState() => _EventsTabState();
}

class _EventsTabState extends ConsumerState<EventsTab> {
  String? _previewId;
  bool _stack = false;

  Future<void> _edit(pb.ListRoomEventsResult list, pb.RoomEvent? event) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => EventFormPage(
          roomId: widget.roomId,
          initial: event,
          list: list,
          dirty: widget.formDirty,
        ),
      ),
    );
    if (!mounted) return;
    widget.formDirty?.value = false;
    ref.invalidate(roomEventsProvider(widget.roomId));
  }

  @override
  Widget build(BuildContext context) {
    final roomId = widget.roomId;
    ref.listen(roomProvider(roomId), (prev, next) {
      final changed =
          next.event?.whichBody() == pb.Event_Body.roomEventsChanged;
      if (changed) ref.invalidate(roomEventsProvider(roomId));
    });
    final async = ref.watch(roomEventsProvider(roomId));
    return switch (async) {
      AsyncData(:final value) => _body(value),
      AsyncError(:final error) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Couldn't load the events: $error"),
            TextButton(
              onPressed: () => ref.invalidate(roomEventsProvider(roomId)),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  Widget _body(pb.ListRoomEventsResult list) {
    final now = roomNow(list);
    final active = list.activeIds.toSet();
    final base = RoomThemeBase.of(ref, widget.roomId);
    final byPhase = <EventPhase, List<pb.RoomEvent>>{};
    for (final e in list.events) {
      byPhase.putIfAbsent(eventPhase(e, active, now), () => []).add(e);
    }
    for (final l in byPhase.values) {
      l.sort((a, b) {
        final p = b.priority.compareTo(a.priority);
        if (p != 0) return p;
        final na = nextStart(a, now), nb = nextStart(b, now);
        return na == null || nb == null ? 0 : na.compareTo(nb);
      });
    }
    final shown =
        list.events.where((e) => e.id == _previewId).firstOrNull ??
        byPhase[EventPhase.active]?.firstOrNull ??
        list.events.firstOrNull;
    final activeEvents = [
      for (final e in list.events)
        if (active.contains(e.id)) e,
    ];

    final header = Row(
      children: [
        Expanded(
          child: Text(
            'Times are in ${list.timeZone.isEmpty ? 'the room\'s zone' : list.timeZone}',
            style: TextStyle(
              color: context.tokens.color(Tk.onSurface).withValues(alpha: .65),
            ),
          ),
        ),
        FilledButton.icon(
          key: const Key('event-new'),
          onPressed: () => _edit(list, null),
          icon: const Icon(Icons.add),
          label: const Text('New event'),
        ),
      ],
    );
    final cards = <Widget>[
      header,
      const SizedBox(height: 12),
      if (list.events.isEmpty)
        const AdminPanel(
          child: Text(
            'No events yet. An event changes the theme for a while, '
            'adds effects such as snow, and can bring seasonal tracks into the mix.',
          ),
        ),
      for (final phase in EventPhase.values)
        if (byPhase[phase] case final events?) ...[
          SectionTitle(switch (phase) {
            EventPhase.active => 'Active now',
            EventPhase.upcoming => 'Upcoming',
            EventPhase.past => 'Finished',
            EventPhase.disabled => 'Disabled',
          }),
          for (final e in events)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _EventCard(
                event: e,
                phase: phase,
                notes: overlapNotes(e, list.events, now),
                selected: e.id == shown?.id,
                onPreview: () => setState(() => _previewId = e.id),
                onEdit: () => _edit(list, e),
              ),
            ),
          const SizedBox(height: 6),
        ],
    ];

    final preview = shown == null
        ? null
        : Column(
            children: [
              SegmentedButton<bool>(
                key: const Key('event-preview-stack'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('As if active')),
                  ButtonSegment(value: true, label: Text('With active events')),
                ],
                selected: {_stack},
                onSelectionChanged: (v) => setState(() => _stack = v.single),
              ),
              const SizedBox(height: 12),
              Text(
                shown.name.isEmpty ? shown.id : shown.name,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              ThemePreview(
                key: const Key('event-preview'),
                skin: base.skin,
                theme: previewTheme(
                  base,
                  shown,
                  _stack ? activeEvents : const [],
                ),
              ),
            ],
          );

    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < 760 || preview == null) {
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              ...cards,
              if (preview != null)
                Center(child: SizedBox(width: 300, child: preview)),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: cards,
              ),
            ),
            const SizedBox(width: 26),
            SizedBox(width: 340, child: SingleChildScrollView(child: preview)),
          ],
        );
      },
    );
  }
}

List<(String, bool)> overlapNotes(
  pb.RoomEvent e,
  List<pb.RoomEvent> all,
  DateTime now,
) {
  if (!e.enabled) return const [];
  Set<String> keys(pb.RoomEvent x) => x.patchJson.trim().isEmpty
      ? const {}
      : (jsonDecode(x.patchJson) as Map).keys.cast<String>().toSet();
  bool filters(pb.RoomEvent x) =>
      x.onlyTags.isNotEmpty || x.neverTags.isNotEmpty;
  final mine = keys(e);
  final out = <(String, bool)>[];
  for (final o in all) {
    if (o.id == e.id || !o.enabled || !overlaps(e, o, now)) continue;
    final name = o.name.isEmpty ? o.id : o.name;
    final shared = [
      ...mine.intersection(keys(o)).map(tokenLabel),
      if (filters(e) && filters(o)) 'music tags',
    ]..sort();
    if (winsOver(e, o)) {
      out.add(('Wins over $name while both are on', true));
    } else if (shared.isEmpty) {
      out.add(('Runs alongside $name', false));
    } else {
      out.add((
        'Overridden by $name for ${shared.join(', ').toLowerCase()}',
        false,
      ));
    }
  }
  return out;
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.event,
    required this.phase,
    required this.notes,
    required this.selected,
    required this.onPreview,
    required this.onEdit,
  });

  final pb.RoomEvent event;
  final EventPhase phase;
  final List<(String, bool)> notes;
  final bool selected;
  final VoidCallback onPreview, onEdit;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ink = t.color(Tk.onSurface);
    final extras = [
      if (event.fx.isNotEmpty) event.fx.join(', '),
      if (event.seasonTags.isNotEmpty) 'seasonal tracks ${event.seasonShare}%',
    ];
    return AdminPanel(
      key: Key('event-${event.id}'),
      highlight: phase == EventPhase.active
          ? adminGood
          : selected
          ? t.color(Tk.accent)
          : null,
      padding: const EdgeInsets.all(14),
      child: LayoutBuilder(
        builder: (context, box) {
          final icon = Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: ink.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              event.fx.contains('snow')
                  ? Icons.ac_unit
                  : event.fx.isNotEmpty
                  ? Icons.auto_awesome
                  : Icons.celebration,
            ),
          );
          final info = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    event.name.isEmpty ? event.id : event.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (phase == EventPhase.active)
                    const StatusChip('Active', tone: ChipTone.good),
                  if (phase == EventPhase.disabled)
                    const StatusChip('Disabled'),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                [scheduleSummary(event), ...extras].join(' · '),
                style: TextStyle(color: ink.withValues(alpha: .7)),
              ),
              for (final (note, wins) in notes)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    note,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: wins
                          ? t.color(Tk.balloon)
                          : ink.withValues(alpha: .7),
                    ),
                  ),
                ),
            ],
          );
          final priority = Column(
            children: [
              Text(
                'PRIORITY',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                  color: ink.withValues(alpha: .5),
                ),
              ),
              Text(
                '${event.priority}',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          );
          Widget buttons(Axis direction) => Wrap(
            direction: direction,
            spacing: 6,
            children: [
              OutlinedButton(
                key: Key('event-preview-${event.id}'),
                onPressed: onPreview,
                child: const Text('Preview'),
              ),
              OutlinedButton(
                key: Key('event-edit-${event.id}'),
                onPressed: onEdit,
                child: const Text('Edit'),
              ),
            ],
          );
          if (box.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    icon,
                    const SizedBox(width: 14),
                    Expanded(child: info),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    Text(
                      'Priority ${event.priority}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    buttons(Axis.horizontal),
                  ],
                ),
              ],
            );
          }
          return Row(
            children: [
              icon,
              const SizedBox(width: 14),
              Expanded(child: info),
              const SizedBox(width: 10),
              priority,
              const SizedBox(width: 10),
              buttons(Axis.vertical),
            ],
          );
        },
      ),
    );
  }
}

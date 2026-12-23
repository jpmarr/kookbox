import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../protocol/protocol.dart' as pb;
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../state/providers.dart';
import '../../theme/core_tokens.dart';
import 'admin_ui.dart';
import 'tag_filter_lists.dart';
import 'tags_tab.dart';

final roomTagFilterProvider = FutureProvider.autoDispose
    .family<pb.RoomTagFilterResult, String>((ref, roomId) {
      ref.watch(roomJoinsProvider(roomId));
      final live = ref.watch(
        roomProvider(roomId).select((v) => v.status == LinkStatus.live),
      );
      if (!live) return Completer<pb.RoomTagFilterResult>().future;
      ref.listen(roomProvider(roomId), (_, next) {
        final ev = next.event;
        final stale = switch (ev?.whichBody()) {
          pb.Event_Body.tagsChanged ||
          pb.Event_Body.roomEventsChanged ||
          pb.Event_Body.musicAdded => true,
          pb.Event_Body.banned => ev!.banned.ban.target.hasTrack(),
          pb.Event_Body.unbanned => ev!.unbanned.target.hasTrack(),
          _ => false,
        };
        if (stale) ref.invalidateSelf();
      });
      return ref
          .read(roomProvider(roomId).notifier)
          .send(pb.Command(getRoomTagFilter: pb.GetRoomTagFilter()))
          .then((r) => r.getRoomTagFilter);
    });

class FillerTab extends ConsumerStatefulWidget {
  const FillerTab({super.key, required this.roomId, required this.dirty});

  final String roomId;
  final ValueNotifier<bool> dirty;

  @override
  ConsumerState<FillerTab> createState() => _FillerTabState();
}

class _FillerTabState extends ConsumerState<FillerTab> {
  pb.RoomTagFilterResult? _saved;
  var _only = <String>[];
  var _never = <String>[];
  var _saving = false;

  bool get _isDirty =>
      _saved != null &&
      !(listEquals(_only, _saved!.only) && listEquals(_never, _saved!.never));

  void _adopt(pb.RoomTagFilterResult f) {
    final keep = _isDirty;
    _saved = f;
    if (!keep) {
      _only = [...f.only];
      _never = [...f.never];
    }
    widget.dirty.value = _isDirty;
  }

  void _edit(void Function() change) {
    setState(change);
    widget.dirty.value = _isDirty;
  }

  void _revert() => _edit(() {
    _only = [..._saved!.only];
    _never = [..._saved!.never];
  });

  Future<void> _save() async {
    setState(() => _saving = true);
    String? error;
    pb.RoomTagFilterResult? saved;
    try {
      final r = await ref
          .read(roomProvider(widget.roomId).notifier)
          .send(
            pb.Command(
              setRoomTagFilter: pb.SetRoomTagFilter(only: _only, never: _never),
            ),
          );
      saved = r.setRoomTagFilter;
    } on CommandError catch (e) {
      error = e.error.detail.isEmpty ? '$e' : e.error.detail;
    } catch (_) {
      error = 'Lost the connection';
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (saved != null) {
        _saved = saved;
        _only = [...saved.only];
        _never = [...saved.never];
      }
    });
    widget.dirty.value = _isDirty;
    if (error != null) {
      showToast(
        context,
        ToastData(
          'Could not save the filler tags: $error',
          kind: ToastKind.error,
        ),
      );
    }
  }

  @override
  void dispose() {
    widget.dirty.value = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final roomId = widget.roomId;
    ref.listen(roomTagFilterProvider(roomId), (_, next) {
      if (next case AsyncData(:final value)) setState(() => _adopt(value));
    });
    final filter = ref.watch(roomTagFilterProvider(roomId));
    if (_saved == null) {
      if (filter case AsyncData(:final value)) _adopt(value);
    }
    if (_saved == null) {
      return switch (filter) {
        AsyncError(:final error) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text("Couldn't load the filler tags: $error"),
              TextButton(
                onPressed: () => ref.invalidate(roomTagFilterProvider(roomId)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      };
    }
    final tags = ref.watch(libraryTagsProvider(roomId));
    return _body(tags.value ?? const [], tagsFailed: tags.hasError);
  }

  Widget _body(List<pb.LibraryTag> known, {required bool tagsFailed}) {
    final muted = context.tokens.color(Tk.onSurface).withValues(alpha: .65);
    final matching = _saved!.matching;
    return ListView(
      key: const Key('filler-tab'),
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Text(
          'Background play draws from the library. Tags here narrow what it '
          'draws; it never filters requests.',
          style: TextStyle(color: muted),
        ),
        if (tagsFailed)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              key: const Key('filler-tags-failed'),
              children: [
                const Expanded(child: Text("Couldn't load the library tags")),
                TextButton(
                  onPressed: () =>
                      ref.invalidate(libraryTagsProvider(widget.roomId)),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        TagFilterLists(
          keyPrefix: 'filler',
          only: _only,
          never: _never,
          known: known,
          enabled: !_saving,
          onChanged: (only, never) => _edit(() {
            _only = only;
            _never = never;
          }),
        ),
        const SizedBox(height: 12),
        Text(
          'While an event with its own Only list is on, that list replaces '
          "this one. The event's Never tags add to these. For other seasonal "
          "events, add the event's tag to Only play to let its tracks in.",
          style: TextStyle(color: muted, fontSize: 13),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: _isDirty
                    ? Text(
                        'Save to see how many tracks match',
                        style: TextStyle(color: muted),
                      )
                    : StatusChip(
                        key: const Key('filler-matching'),
                        matching == 0
                            ? 'Nothing matches: the room plays only requests'
                            : '${matching == 1 ? 'One track matches' : '$matching tracks match'} right now',
                        tone: matching == 0 ? ChipTone.bad : ChipTone.neutral,
                      ),
              ),
            ),
            TextButton(
              key: const Key('filler-revert'),
              onPressed: _isDirty && !_saving ? _revert : null,
              child: const Text('Revert'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('filler-save'),
              onPressed: _isDirty && !_saving ? _save : null,
              child: const Text('Save'),
            ),
          ],
        ),
      ],
    );
  }
}

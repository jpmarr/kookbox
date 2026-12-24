import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../skin/skin_scope.dart';
import '../../state/api.dart';
import '../../state/providers.dart';
import '../../theme/core_tokens.dart';
import 'admin_ui.dart';

final roomSpeakerProvider = FutureProvider.autoDispose
    .family<RoomSpeaker, String>(retry: (_, _) => null, (ref, room) async {
      try {
        return await ref.read(apiProvider).roomSpeaker(room);
      } finally {
        if (ref.mounted) {
          final refresh = Timer(const Duration(seconds: 5), ref.invalidateSelf);
          ref.onDispose(refresh.cancel);
        }
      }
    });

const _none = '';
const _missing = 'missing';

class SpeakerSection extends ConsumerStatefulWidget {
  const SpeakerSection({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<SpeakerSection> createState() => _SpeakerSectionState();
}

class _SpeakerSectionState extends ConsumerState<SpeakerSection> {
  String? _picking;
  bool _looking = false;
  String? _error;

  Future<void> _run(Future<void> Function(KookboxApi api) call) async {
    setState(() => _error = null);
    try {
      await call(ref.read(apiProvider));
      ref.invalidate(roomSpeakerProvider(widget.roomId));
      await ref.read(roomSpeakerProvider(widget.roomId).future);
    } catch (e) {
      if (mounted) setState(() => _error = _why(e));
    } finally {
      if (mounted) {
        setState(() {
          _picking = null;
          _looking = false;
        });
      }
    }
  }

  void _look() {
    setState(() => _looking = true);
    _run((api) => api.roomSpeaker(widget.roomId, look: true));
  }

  void _pick(String uuid) {
    setState(() => _picking = uuid);
    _run((api) => api.setRoomSpeaker(widget.roomId, uuid));
  }

  @override
  Widget build(BuildContext context) {
    final speaker = ref.watch(roomSpeakerProvider(widget.roomId));
    final error = Theme.of(context).colorScheme.error;
    final value = speaker.value;
    final problem = _error ?? (speaker.hasError ? _why(speaker.error!) : null);
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('Where this room plays out loud')),
                  OutlinedButton.icon(
                    key: const Key('speaker-look'),
                    onPressed: _looking || value == null ? null : _look,
                    icon: const Icon(Icons.refresh),
                    label: Text(_looking ? 'Looking…' : 'Look again'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (value != null)
                value.problem.isEmpty
                    ? _list(value)
                    : Text(value.problem, key: const Key('speaker-problem'))
              else if (!speaker.hasError)
                const Center(child: CircularProgressIndicator()),
              if (problem != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    problem,
                    key: const Key('speaker-error'),
                    style: TextStyle(color: error),
                  ),
                ),
              if (value != null && value.fixed)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    "This room's speaker is set by KOOKBOX_SINKS on the server.",
                    key: const Key('speaker-fixed'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(RoomSpeaker value) {
    final chosen = value.speakers.where((s) => s.chosen).firstOrNull;
    final locked = value.fixed || _picking != null;
    final current =
        _picking ?? chosen?.uuid ?? (value.missing.isEmpty ? _none : _missing);
    Widget row(
      String uuid,
      String name,
      String detail, {
      Widget? chip,
      required bool enabled,
      bool again = false,
    }) => RadioListTile<String>(
      key: Key('speaker-$uuid'),
      value: uuid,
      enabled: enabled,
      toggleable: again,
      title: Text(name),
      subtitle: detail.isEmpty ? null : Text(detail),
      secondary: chip,
      selected: uuid == current,
      selectedTileColor: context.tokens.color(Tk.accent).withValues(alpha: .1),
    );
    return AdminPanel(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(
          context.tokens.number(Tk.radiusPanel),
        ),
        child: RadioGroup<String>(
          groupValue: current,
          onChanged: (uuid) => _pick(uuid ?? chosen!.uuid),
          child: Column(
            children: [
              row(
                _none,
                'No speaker',
                'Only browsers and the display play this room',
                enabled: !locked,
              ),
              if (value.missing.isNotEmpty)
                row(
                  _missing,
                  value.missing,
                  'Plays again when it is back',
                  chip: const StatusChip('Not found', tone: ChipTone.bad),
                  enabled: false,
                ),
              for (final s in value.speakers)
                row(
                  s.uuid,
                  s.name,
                  _detail(s, fixed: value.fixed),
                  chip: _chip(s),
                  enabled: !locked && s.room.isEmpty,
                  again: s.chosen && s.state != SpeakerState.playing,
                ),
              if (value.speakers.isEmpty)
                const ListTile(
                  key: Key('speaker-none-found'),
                  title: Text('No Sonos speakers found'),
                  subtitle: Text(
                    'They need to be on the same network as the server.',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _why(Object e) => e is ApiError ? e.message : '$e';

Widget? _chip(SonosSpeaker s) => switch (s.state) {
  _ when s.room.isNotEmpty => null,
  SpeakerState.playing => const StatusChip(
    'Playing this room',
    tone: ChipTone.good,
  ),
  SpeakerState.busy || SpeakerState.tv => const StatusChip('Busy'),
  _ => null,
};

String _detail(SonosSpeaker s, {required bool fixed}) {
  if (s.room.isNotEmpty) return 'Chosen for ${s.room}';
  if (s.chosen) {
    final back = fixed ? 'Pause and play the room' : 'Tap';
    switch (s.state) {
      case SpeakerState.busy || SpeakerState.tv:
        return 'Playing something else. $back to take it back.';
      case SpeakerState.paused:
        return 'Paused on the speaker. $back to start it again.';
      case SpeakerState.starting:
        return 'Starting…';
      case _:
    }
  }
  return [
        if (s.pair && s.size == 1) 'Stereo pair',
        if (s.size > 1) 'Group of ${s.size}',
        ?switch (s.state) {
          SpeakerState.free => 'Free',
          SpeakerState.busy => 'playing something else',
          SpeakerState.tv => 'TV sound',
          SpeakerState.unknown => 'not responding',
          _ => null,
        },
      ]
      .join(' · ')
      .replaceFirstMapped(RegExp('^[a-z]'), (m) => m[0]!.toUpperCase());
}

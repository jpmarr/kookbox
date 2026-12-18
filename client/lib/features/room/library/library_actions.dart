import 'package:material_ui/material_ui.dart';

import '../../../domain/roster.dart';
import '../../../protocol/protocol.dart';
import '../../../ui/avatar.dart';

const maxDedication = 280;
const defaultDedication = "This one's for you…";

List<Person> dedicationRecipients(Roster roster) => [
  for (final p in [...roster.connected, ...roster.offline])
    if (!p.self && p.ban == null && p.member?.former != true) p,
];

class RequestChoice {
  const RequestChoice({
    this.dedication = '',
    this.dedicatedTo = '',
    this.locked = false,
    this.nonAutoplay = false,
  });

  final String dedication;
  final String dedicatedTo;
  final bool locked, nonAutoplay;
}

Future<RequestChoice?> showRequestSheet(
  BuildContext context, {
  required Track track,
  required bool canLock,
  required bool nonAutoplay,
  List<Person> recipients = const [],
}) => showModalBottomSheet<RequestChoice>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _RequestSheet(
    track: track,
    canLock: canLock,
    nonAutoplay: nonAutoplay,
    recipients: recipients,
  ),
);

class _RequestSheet extends StatefulWidget {
  const _RequestSheet({
    required this.track,
    required this.canLock,
    required this.nonAutoplay,
    required this.recipients,
  });

  final Track track;
  final bool canLock, nonAutoplay;
  final List<Person> recipients;

  @override
  State<_RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends State<_RequestSheet> {
  final _dedication = TextEditingController();
  var _locked = false;
  String? _to;
  late var _nonAutoplay = widget.nonAutoplay;

  /// Counted in code points, as the server counts them.
  int get _length => _dedication.text.trim().runes.length;
  bool get _tooLong => _length > maxDedication;

  @override
  void initState() {
    super.initState();
    _dedication.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _dedication.dispose();
    super.dispose();
  }

  void _submit() {
    if (_tooLong) return;
    Navigator.of(context).pop(
      RequestChoice(
        dedication: _dedication.text.trim(),
        dedicatedTo: _to ?? '',
        locked: _locked,
        nonAutoplay: _nonAutoplay,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = widget.track;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Request ${t.title}', style: text.titleLarge),
          if (t.artist.isNotEmpty) Text(t.artist, style: text.bodyMedium),
          const SizedBox(height: 16),
          if (widget.recipients.isNotEmpty) ...[
            DropdownButtonFormField<String?>(
              key: const Key('request-recipient'),
              initialValue: _to,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'For'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Everyone')),
                for (final p in widget.recipients)
                  DropdownMenuItem(
                    value: p.userId,
                    child: Row(
                      children: [
                        AvatarBadge(
                          userId: p.userId,
                          avatar: p.avatar,
                          name: displayName(p),
                          size: 24,
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            p.online
                                ? displayName(p)
                                : '${displayName(p)} · away',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _to = v),
            ),
            const SizedBox(height: 8),
          ],
          TextField(
            key: const Key('request-dedication'),
            controller: _dedication,
            minLines: 1,
            maxLines: 3,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: _to == null ? 'Dedication (optional)' : 'Dedication',
              hintText: defaultDedication,
              floatingLabelBehavior: _to == null
                  ? null
                  : FloatingLabelBehavior.always,
              counterText: '$_length/$maxDedication',
              errorText: _tooLong ? 'Too long' : null,
            ),
          ),
          if (widget.canLock)
            SwitchListTile(
              key: const Key('request-locked'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Locked'),
              subtitle: const Text("Nobody can vote it off"),
              value: _locked,
              onChanged: (v) => setState(() => _locked = v),
            ),
          SwitchListTile(
            key: const Key('request-non-autoplay'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Keep out of background play'),
            subtitle: const Text(
              "If it's new to the library, shuffle won't pick it",
            ),
            value: _nonAutoplay,
            onChanged: (v) => setState(() => _nonAutoplay = v),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('request-confirm'),
                onPressed: _tooLong ? null : _submit,
                child: const Text('Request'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum BanLength {
  hour('1 hour', Duration(hours: 1)),
  day('1 day', Duration(days: 1)),
  week('1 week', Duration(days: 7)),
  permanent('Permanently', null);

  const BanLength(this.label, this.duration);

  final String label;
  final Duration? duration;
}

Future<BanLength?> showBanDialog(BuildContext context, Track track) =>
    showDialog<BanLength>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('Ban ${track.title}?'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text("Nobody can request it and background play skips it."),
          ),
          for (final l in BanLength.values)
            SimpleDialogOption(
              key: Key('ban-${l.name}'),
              onPressed: () => Navigator.of(context).pop(l),
              child: Text(l.label),
            ),
        ],
      ),
    );

/// Asks for 0–3 stars for [title]; [cascade] says how many tracks the rating covers.
Future<int?> showRateDialog(
  BuildContext context, {
  required String title,
  int? current,
  String? cascade,
}) => showDialog<int>(
  context: context,
  builder: (context) => SimpleDialog(
    title: Text('Rate $title'),
    children: [
      if (cascade != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(cascade),
        ),
      for (var stars = 3; stars >= 0; stars--)
        SimpleDialogOption(
          key: Key('rate-$stars'),
          onPressed: () => Navigator.of(context).pop(stars),
          child: Row(
            children: [
              Text(
                stars == 0 ? 'Clear rating' : '★' * stars,
                style: TextStyle(
                  fontWeight: stars == current ? FontWeight.w700 : null,
                ),
              ),
              if (stars == current) ...[
                const SizedBox(width: 8),
                const Icon(Icons.check, size: 16),
              ],
            ],
          ),
        ),
    ],
  ),
);

import 'package:material_ui/material_ui.dart';

import '../../protocol/protocol.dart';
import '../../ui/track_info.dart';
import 'queue_text.dart';

enum QueueAction { info, find, skip, voteKeep, voteSkip }

/// What the listener may do to [e], by the server's rules.
List<QueueAction> queueActions(
  QueueEntry e, {
  required bool played,
  required bool canSkip,
  required bool canVote,
  required String? self,
}) {
  final actions = [QueueAction.info, QueueAction.find];
  if (played) return actions;
  if (canSkip) actions.add(QueueAction.skip);
  if (e.locked || self == null) return actions;
  if (pollRunning(e)) {
    final voted =
        e.poll.keepUserIds.contains(self) || e.poll.skipUserIds.contains(self);
    if (!voted) actions.addAll([QueueAction.voteKeep, QueueAction.voteSkip]);
  } else if (!e.hasPoll() && canVote) {
    actions.add(QueueAction.voteSkip);
  }
  return actions;
}

String actionLabel(QueueAction a, {required bool polling}) => switch (a) {
  QueueAction.info => 'Information',
  QueueAction.find => 'Find in Library',
  QueueAction.skip => 'Skip',
  QueueAction.voteKeep => 'Vote to keep',
  QueueAction.voteSkip => polling ? 'Vote to skip' : 'Start a skip vote',
};

IconData _actionIcon(QueueAction a) => switch (a) {
  QueueAction.info => Icons.info_outline,
  QueueAction.find => Icons.manage_search,
  QueueAction.skip => Icons.skip_next,
  QueueAction.voteKeep => Icons.thumb_up_outlined,
  QueueAction.voteSkip => Icons.how_to_vote_outlined,
};

Future<QueueAction?> showQueueMenu(
  BuildContext context,
  Offset at,
  QueueEntry e, {
  required List<QueueAction> actions,
  required List<String> notes,
}) {
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final polling = pollRunning(e);
  return showMenu<QueueAction>(
    context: context,
    position: RelativeRect.fromRect(at & Size.zero, Offset.zero & overlay.size),
    items: [
      PopupMenuItem(
        enabled: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              e.track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            for (final n in notes)
              Text(n, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
      const PopupMenuDivider(),
      for (final a in actions)
        PopupMenuItem(
          key: Key('menu-${a.name}'),
          value: a,
          child: ListTile(
            leading: Icon(_actionIcon(a)),
            title: Text(actionLabel(a, polling: polling)),
          ),
        ),
    ],
  );
}

Future<void> showTrackInfo(BuildContext context, QueueEntry e, {String? self}) {
  final t = e.track;
  final rows = [
    ('Title', t.title),
    ('Artist', t.artist),
    ('Album', t.album),
    if (t.durationMs > 0) ('Length', formatClock(t.durationMs)),
    ('Source', t.ref.source),
    (
      'Requested',
      e.requestedByUserId.isEmpty
          ? 'Shuffle'
          : who(e.requestedByUserId, self: self, entry: e),
    ),
    if (e.dedication.isNotEmpty) ('Dedication', e.dedication),
    if (e.locked) ('Locked', "Yes: it can't be voted off"),
  ].where((r) => r.$2.isNotEmpty);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('track-info'),
      title: const Text('Information'),
      content: SingleChildScrollView(
        child: Table(
          columnWidths: const {0: IntrinsicColumnWidth()},
          defaultVerticalAlignment: TableCellVerticalAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            for (final (k, v) in rows)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 16, bottom: 6),
                    child: Text(
                      k,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(v),
                  ),
                ],
              ),
          ],
        ),
      ),
      actions: [
        ?SourceLink.of(t),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

/// Hover tooltip, right-click / long-press menu and a hover "more" button.
class QueueTileChrome extends StatefulWidget {
  const QueueTileChrome({
    super.key,
    required this.notes,
    required this.onMenu,
    required this.child,
    this.moreAlignment = Alignment.centerRight,
  });

  final List<String> notes;
  final void Function(Offset globalPosition) onMenu;
  final Widget child;
  final Alignment moreAlignment;

  @override
  State<QueueTileChrome> createState() => _QueueTileChromeState();
}

class _QueueTileChromeState extends State<QueueTileChrome> {
  final _moreKey = GlobalKey();
  var _hover = false;

  void _openFromMore() {
    final box = _moreKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    widget.onMenu(box.localToGlobal(box.size.bottomLeft(Offset.zero)));
  }

  @override
  Widget build(BuildContext context) {
    Widget child = widget.child;
    if (widget.notes.isNotEmpty) {
      child = Tooltip(
        message: widget.notes.join('\n'),
        triggerMode: TooltipTriggerMode.manual,
        child: child,
      );
    }
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onSecondaryTapUp: (d) => widget.onMenu(d.globalPosition),
        onLongPressStart: (d) => widget.onMenu(d.globalPosition),
        child: Stack(
          children: [
            child,
            if (_hover)
              Positioned.fill(
                child: Align(
                  alignment: widget.moreAlignment,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    child: IconButton.filledTonal(
                      key: _moreKey,
                      tooltip: 'More',
                      iconSize: 18,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.more_horiz),
                      onPressed: _openFromMore,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

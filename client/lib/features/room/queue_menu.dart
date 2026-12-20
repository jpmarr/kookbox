import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../protocol/protocol.dart';
import '../../ui/source_badge.dart';
import '../../ui/avatar.dart';
import '../../ui/track_info.dart';
import '../../domain/poll.dart';
import 'queue_text.dart';

enum QueueAction {
  info,
  find,
  chart,
  skip,
  voteKeep,
  voteSkip,
  clearDedication,
}

List<QueueAction> queueActions({
  required bool played,
  required bool canSkip,
  required VoteOptions votes,
  bool canClearDedication = false,
  bool chart = false,
}) => [
  QueueAction.info,
  QueueAction.find,
  if (chart) QueueAction.chart,
  if (!played && canSkip) QueueAction.skip,
  if (votes.keep) QueueAction.voteKeep,
  if (votes.skip || votes.start) QueueAction.voteSkip,
  if (!played && canClearDedication) QueueAction.clearDedication,
];

String actionLabel(QueueAction a, {required bool polling}) => switch (a) {
  QueueAction.info => 'Information',
  QueueAction.find => 'Find in Library',
  QueueAction.chart => 'Requests chart',
  QueueAction.skip => 'Skip',
  QueueAction.voteKeep => 'Vote to keep',
  QueueAction.voteSkip => polling ? 'Vote to skip' : 'Start a skip vote',
  QueueAction.clearDedication => 'Remove dedication',
};

IconData _actionIcon(QueueAction a) => switch (a) {
  QueueAction.info => Icons.info_outline,
  QueueAction.find => Icons.manage_search,
  QueueAction.chart => Icons.leaderboard_outlined,
  QueueAction.skip => Icons.skip_next,
  QueueAction.voteKeep => Icons.thumb_up_outlined,
  QueueAction.voteSkip => Icons.how_to_vote_outlined,
  QueueAction.clearDedication => Icons.speaker_notes_off_outlined,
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
  return showRowMenu<QueueAction>(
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

Future<void> showTrackInfo(
  BuildContext context,
  Track t, {
  QueueEntry? entry,
  String? self,
}) {
  final e = entry;
  final rows = <(String, String, Widget?)>[
    ('Title', t.title, null),
    ('Artist', t.artist, null),
    ('Album', t.album, null),
    if (t.durationMs > 0) ('Length', formatClock(t.durationMs), null),
    ('Source', sourceLabel(t.ref.source), null),
    ('Also on', t.alsoOn.join(', '), null),
    if (e != null) ...[
      e.requestedByUserId.isEmpty
          ? ('Requested', 'Shuffle', null)
          : (
              'Requested',
              who(e.requestedByUserId, self: self, entry: e),
              requesterBadge(e, 22),
            ),
      ('Dedication', e.dedication, null),
      if (e.dedicatedToUserId.isNotEmpty)
        (
          'Dedicated to',
          e.dedicatedToUserId == self ? 'you' : recipientName(e) ?? '',
          recipientBadge(e, 22),
        ),
      if (e.locked) ('Locked', "Yes: it can't be voted off", null),
    ],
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
            for (final (k, v, badge) in rows)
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
                    child: badge == null
                        ? Text(v)
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Baseline(
                                baseline: 16,
                                baselineType: TextBaseline.alphabetic,
                                child: badge,
                              ),
                              const SizedBox(width: 8),
                              Flexible(child: Text(v)),
                            ],
                          ),
                  ),
                ],
              ),
          ],
        ),
      ),
      actions: [
        ?SourceOpenLink.of(t),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

class QueueTileChrome extends StatefulWidget {
  const QueueTileChrome({
    super.key,
    required this.onMenu,
    required this.child,
    this.moreAlignment = Alignment.centerRight,
    this.quiet = false,
  });

  /// Hides the hover ⋯ button; the menu still opens.
  final bool quiet;
  final void Function(Offset globalPosition) onMenu;
  final Widget child;
  final Alignment moreAlignment;

  @override
  State<QueueTileChrome> createState() => _QueueTileChromeState();
}

var _suppressors = 0;

@visibleForTesting
int get browserMenuSuppressors => _suppressors;

void suppressBrowserMenu() {
  if (_suppressors++ == 0 && kIsWeb) {
    unawaited(BrowserContextMenu.disableContextMenu());
  }
}

void restoreBrowserMenu() {
  if (--_suppressors == 0 && kIsWeb) {
    unawaited(BrowserContextMenu.enableContextMenu());
  }
}

/// [showMenu] with the browser's context menu off while it is open, so a
/// right-click outside dismisses it instead of opening the browser's menu.
Future<T?> showRowMenu<T>({
  required BuildContext context,
  required RelativeRect position,
  required List<PopupMenuEntry<T>> items,
}) async {
  suppressBrowserMenu();
  try {
    return await showMenu<T>(
      context: context,
      position: position,
      items: items,
    );
  } finally {
    restoreBrowserMenu();
  }
}

/// Keeps the browser's own context menu away while the pointer is over [child].
class NoBrowserMenu extends StatefulWidget {
  const NoBrowserMenu({super.key, required this.child});

  final Widget child;

  @override
  State<NoBrowserMenu> createState() => _NoBrowserMenuState();
}

class _NoBrowserMenuState extends State<NoBrowserMenu> {
  var _inside = false;

  void _set(bool inside) {
    if (inside == _inside) return;
    _inside = inside;
    inside ? suppressBrowserMenu() : restoreBrowserMenu();
  }

  @override
  void dispose() {
    _set(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => _set(true),
    onExit: (_) => _set(false),
    child: widget.child,
  );
}

class _QueueTileChromeState extends State<QueueTileChrome> {
  final _moreKey = GlobalKey();
  final _moreFocus = FocusNode(skipTraversal: true);
  var _hover = false, _focused = false;

  @override
  void dispose() {
    if (_hover) _leave();
    _moreFocus.dispose();
    super.dispose();
  }

  void _enter() => suppressBrowserMenu();

  void _leave() => restoreBrowserMenu();

  void _openAt(GlobalKey? key) {
    final ctx = key?.currentContext ?? context;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null) return;
    final anchor = key == null
        ? box.size.centerLeft(Offset.zero)
        : box.size.bottomLeft(Offset.zero);
    widget.onMenu(box.localToGlobal(anchor));
  }

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.contextMenu): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.f10, shift: true): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => _openAt(null),
        ),
      },
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) {
        if (v == _hover) return;
        v ? _enter() : _leave();
        setState(() => _hover = v);
      },
      child: GestureDetector(
        onSecondaryTapUp: (d) => widget.onMenu(d.globalPosition),
        onLongPressStart: (d) => widget.onMenu(d.globalPosition),
        child: Stack(
          children: [
            widget.child,
            if ((_hover && !widget.quiet) || _focused)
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
                      focusNode: _moreFocus,
                      tooltip: 'More',
                      iconSize: 18,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.more_horiz),
                      onPressed: () => _openAt(_moreKey),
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

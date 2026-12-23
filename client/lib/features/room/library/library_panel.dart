import 'dart:async';

import 'package:clock/clock.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/library_limit.dart';
import '../../../domain/library_location.dart';
import '../../../domain/library_marks.dart';
import '../../../domain/library_tree.dart';
import '../../../domain/queue_timing.dart';
import '../../../domain/roster.dart';
import '../../../net/room_connection.dart';
import '../../../protocol/protocol.dart';
import '../../../skin/skin.dart';
import '../../../skin/skin_scope.dart';
import '../../../ui/avatar.dart';
import '../../../ui/source_badge.dart';
import '../../../ui/track_info.dart';
import '../../../ui/wall_clock.dart';
import '../queue_menu.dart';
import 'library_actions.dart';
import 'search_results.dart';
import 'tag_sheet.dart';

/// Asks the Music tab to search for a query now, even one it already shows.
class LibraryFinder extends ChangeNotifier {
  String _query = '';

  String get query => _query;

  void find(String query) {
    _query = query;
    notifyListeners();
  }
}

class LibraryPermissions {
  const LibraryPermissions({
    this.request = false,
    this.requestAlbum = false,
    this.lock = false,
    this.ban = false,
    this.tags = false,
  });

  final bool request, requestAlbum, lock, ban, tags;
}

enum _Action {
  request,
  requestAlbum,
  addRestOfAlbum,
  rate,
  tags,
  select,
  ban,
  unban,
  info,
}

const _maxTagTargets = 500;

class LibraryPanel extends StatefulWidget {
  const LibraryPanel({
    super.key,
    required this.send,
    required this.view,
    required this.location,
    required this.onNavigate,
    required this.onHistory,
    this.active = true,
    this.permissions = const LibraryPermissions(),
    this.recipients = const [],
    this.sources,
    this.finder,
    this.raters,
    this.me,
    this.ratingsGen = 0,
    this.tagsGen = 0,
    this.onRated,
    this.addRestOfAlbum,
    this.padding = EdgeInsets.zero,
  });

  final Future<Result> Function(Command) send;
  final RoomView view;
  final LibraryLocation location;

  /// Moves to [location]; with replace it takes the current history entry's place.
  final void Function(LibraryLocation location, {bool replace}) onNavigate;

  /// Steps back (-1) or forward (1) through the history.
  final ValueChanged<int> onHistory;

  /// Whether the tab is showing; a hidden tab loads nothing.
  final bool active;
  final LibraryPermissions permissions;
  final List<Person> recipients;

  /// Changes when the room's searchable sources may have changed, which reloads the library.
  final Object? sources;
  final LibraryFinder? finder;

  /// Other listeners whose ratings are public, as (user id, name).
  /// Null until the room's members are known.
  final List<ActorData>? raters;

  final ActorData? me;

  /// Bumped when the listener rates outside the panel.
  final int ratingsGen;

  /// Bumped when the library's tags may have changed.
  final int tagsGen;

  /// Records the listener's rating of the playing entry; null hides rating.
  final void Function(String entryId, int stars)? onRated;

  /// Adds a Spotify album's missing tracks to the library and says how it went; null hides the action.
  final Future<({String message, bool ok})> Function(String albumId)?
  addRestOfAlbum;
  final EdgeInsets padding;

  @override
  State<LibraryPanel> createState() => _LibraryPanelState();
}

class _LibraryPanelState extends State<LibraryPanel> {
  static const _typeAheadReset = Duration(seconds: 1);

  final _controller = TextEditingController();
  final _scroll = ScrollController();
  List<TreeRow>? _shownRows;
  final _treeFocus = FocusNode(debugLabel: 'library-tree');
  late final LibraryTree _tree = LibraryTree(_browse);
  late final LibrarySearch _search = LibrarySearch(
    widget.send,
    onFailure: (m) => _toast(m, error: true),
  );
  final _requesting = <String>{};
  var _nonAutoplay = false;
  Timer? _debounce;
  Timer? _typeAheadTimer;
  Timer? _expiry;
  var _typeAhead = '';
  var _treeStale = false;
  var _pendingSearch = false, _pendingReveal = false;
  LibraryMarks? _marks;
  Object? _marksFor;
  List<LibraryTag> _tags = const [];
  var _tagsStale = true;

  /// Opened by a tap, so already on screen and not revealed.
  String? _opened;

  /// The tracks picked for tagging, by key; null when not selecting.
  Map<String, Track>? _selection;

  bool get _live => widget.view.status == LinkStatus.live;
  ListingFilter get _listing => widget.location.listing;
  bool get _searching => _controller.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    widget.finder?.addListener(_find);
    _controller.text = widget.location.query;
    _applyFilter();
    _tree.addListener(_treeChanged);
    _search.addListener(_redraw);
    _pendingSearch = _searching;
    _pendingReveal = true;
    _catchUp();
  }

  @override
  void didUpdateWidget(LibraryPanel old) {
    super.didUpdateWidget(old);
    _search.send = widget.send;
    if (old.finder != widget.finder) {
      old.finder?.removeListener(_find);
      widget.finder?.addListener(_find);
    }
    final loc = widget.location, was = old.location;
    if (loc.listing != was.listing) {
      _applyFilter();
      _pendingReveal = true;
      if (_searching) _pendingSearch = true;
    }
    if (loc.query != was.query && loc.query != _controller.text) {
      _debounce?.cancel();
      _controller.text = loc.query;
      _pendingSearch = true;
    }
    if (loc.artistId != was.artistId) {
      if ((was.artistId, loc.artistId) case (final id?, null)) {
        _tree.collapseArtist(id);
      }
      if (loc.artistId != _opened) _pendingReveal = true;
      _opened = null;
    }
    if (old.sources != widget.sources) {
      if (_search.active) _search.refreshWhenLive = true;
      _treeStale = true;
    }
    if (_live && old.view.status != LinkStatus.live) {
      _treeStale = true;
      _tagsStale = true;
    }
    if (widget.tagsGen != old.tagsGen) {
      _tagsStale = true;
      _ratingsChanged();
    }
    if (!widget.permissions.tags) _selection = null;
    if (widget.ratingsGen != old.ratingsGen) _ratingsChanged();
    final raters = widget.raters;
    if (loc.ratedBy.isNotEmpty &&
        raters != null &&
        !raters.any((r) => r.userId == loc.ratedBy)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _dropRater());
    }
    _catchUp();
  }

  void _ratingsChanged() {
    _treeStale = true;
    if (_searching) _pendingSearch = true;
  }

  Future<void> _loadTags() async {
    try {
      final res = await widget.send(Command(listTags: ListTags()));
      if (!mounted) return;
      setState(() => _tags = res.listTags.tags);
      final tag = widget.location.tag;
      if (tag.isNotEmpty && !_tags.any((t) => t.name == tag)) _setTag('');
    } catch (_) {
      _tagsStale = true;
    }
  }

  void _setTag(String tag) {
    if (tag == _listing.tag) return;
    _debounce?.cancel();
    widget.onNavigate(
      widget.location.copyWith(
        tag: tag,
        query: _controller.text,
        artist: () => null,
      ),
    );
  }

  bool get _canTag => widget.permissions.tags && _live;

  void _select(Track t) {
    final selection = _selection ??= {};
    final key = trackKey(t);
    if (selection.remove(key) == null) {
      if (selection.length >= _maxTagTargets) {
        _toast('Tag at most $_maxTagTargets tracks at once', error: true);
        return;
      }
      selection[key] = t;
    }
    _redraw();
  }

  Future<void> _editTags(
    String title,
    List<TagTarget> targets, {
    bool selection = false,
  }) async {
    if (targets.isEmpty) return;
    final n = await showTagSheet(
      context,
      send: widget.send,
      targets: targets,
      title: title,
    );
    if (n == null || !mounted) return;
    if (selection && _selection != null) setState(() => _selection = {});
    _toast(
      n == 1 ? 'Updated the tags of 1 track' : 'Updated the tags of $n tracks',
    );
  }

  void _dropRater() {
    final loc = widget.location;
    if (!mounted || loc.ratedBy.isEmpty) return;
    widget.onNavigate(loc.copyWith(ratedBy: ''), replace: true);
  }

  /// Runs what changed while the tab was hidden or offline.
  void _catchUp() {
    if (!_live || !widget.active) return;
    if (_tagsStale) {
      _tagsStale = false;
      unawaited(_loadTags());
    }
    if (_treeStale) {
      _treeStale = false;
      _tree.refresh();
      _pendingReveal = true;
    }
    if (_search.refreshWhenLive) {
      _search.refreshWhenLive = false;
      _pendingSearch = true;
    }
    if (_pendingSearch) {
      _pendingSearch = false;
      _runSearch(_controller.text);
    }
    if (_pendingReveal) {
      _pendingReveal = false;
      _revealArtist();
    }
  }

  @override
  void dispose() {
    widget.finder?.removeListener(_find);
    _debounce?.cancel();
    _typeAheadTimer?.cancel();
    _expiry?.cancel();
    _tree.dispose();
    _search.dispose();
    _controller.dispose();
    _scroll.dispose();
    _treeFocus.dispose();
    super.dispose();
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  /// Keeps the first visible row in place when a window loads above it.
  void _treeChanged() {
    final anchor = _visibleAnchor();
    _redraw();
    if (anchor == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _searching) return;
      final rows = _tree.rows;
      final i = rows.indexWhere((r) => identical(_rowItem(r), anchor.$1));
      if (i < 0) return;
      final to = widget.padding.top + i * _extent + anchor.$2;
      if ((to - _scroll.offset).abs() < 1) return;
      _scroll.jumpTo(to.clamp(0.0, _scroll.position.maxScrollExtent));
    });
  }

  (Object, double)? _visibleAnchor() {
    final shown = _shownRows;
    if (shown == null || !_scroll.hasClients || _scroll.offset <= 0) {
      return null;
    }
    final top = widget.padding.top;
    final first = ((_scroll.offset - top) / _extent).floor().clamp(
      0,
      shown.length,
    );
    for (var i = first; i < shown.length; i++) {
      if (_rowItem(shown[i]) case final item?) {
        return (item, _scroll.offset - top - i * _extent);
      }
    }
    return null;
  }

  static Object? _rowItem(TreeRow r) => switch (r) {
    NodeRow(:final node) => node,
    TrackRow(:final track) => track,
    LoaderRow() => null,
  };

  Future<BrowseResult> _browse(Browse b) async =>
      (await widget.send(Command(browse: b))).browse;

  void _applyFilter() => _tree.reset(filter: _listing);

  void _runSearch(String text) {
    _debounce?.cancel();
    unawaited(_search.search(text, filter: _listing));
  }

  void _find() {
    _debounce?.cancel();
    _controller.text = widget.finder!.query;
    _pendingSearch = true;
    _catchUp();
    _redraw();
  }

  void _onChanged(String text) {
    _search.typing();
    _debounce?.cancel();
    _debounce = Timer(LibrarySearch.debounce, () => _commit(text));
  }

  void _commit(String text) {
    final loc = widget.location;
    widget.onNavigate(
      loc.copyWith(query: text, artist: () => null),
      replace: loc.query.isNotEmpty && text.isNotEmpty,
    );
    _runSearch(text);
  }

  void _setFilter(LibraryFilter filter, {String? ratedBy}) {
    final by = filter.byRating ? ratedBy ?? _listing.ratedBy : '';
    if (ListingFilter(filter, by, _listing.tag) == _listing) return;
    _debounce?.cancel();
    widget.onNavigate(
      widget.location.copyWith(
        filter: filter,
        ratedBy: by,
        query: _controller.text,
        artist: () => null,
      ),
    );
  }

  void _setRatedBy(String userId) => _setFilter(
    _listing.filter.byRating ? _listing.filter : LibraryFilter.rated,
    ratedBy: userId,
  );

  bool get _canRate => widget.onRated != null && _live;

  Future<void> _rate({
    required String title,
    required int? current,
    Track? track,
    LibraryNode? node,
  }) async {
    final cascade = node == null
        ? null
        : node.ref.kind == BrowseKind.BROWSE_KIND_ALBUM
        ? 'Applies to every track on the album.'
        : 'Applies to every track of ${node.title}.';
    final stars = await showRateDialog(
      context,
      title: title,
      current: current,
      cascade: cascade,
    );
    if (stars == null || !mounted) return;
    final playing = widget.view.room.nowPlaying;
    Result? res;
    final ok = await _send(
      Command(
        rate: Rate(
          stars: stars,
          track: track?.ref,
          node: node?.ref,
          nowPlaying: playing?.track.ref,
        ),
      ),
      what: 'rate $title',
      onResult: (r) => res = r,
    );
    if (!ok || !mounted) return;
    if (playing != null && res!.rate.hasNowPlayingRating()) {
      widget.onRated?.call(playing.id, res!.rate.nowPlayingRating);
    }
    final own = _listing.ratedBy.isEmpty;
    if (track != null && own && !_listing.filter.byRating) {
      setState(() => stars == 0 ? track.clearRating() : track.rating = stars);
      if (_searching) _treeStale = true;
      return;
    }
    _ratingsChanged();
    _catchUp();
  }

  void _revealArtist() {
    final loc = widget.location;
    final id = loc.artistId;
    if (id == null || loc.query.isNotEmpty) return;
    unawaited(
      _tree.reveal(id, loc.artistName).then((node) {
        if (node != null && mounted) _scrollTo(node);
      }),
    );
  }

  double get _extent =>
      MediaQuery.textScalerOf(context).scale(context.skin.libraryRowExtent);

  /// Rows a seek just loaded may not be laid out yet, so a target past the end waits a frame or two.
  void _scrollTo(LibraryNode node, [int frames = 3]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _searching) return;
      final row = _tree.rowOf(node);
      if (row == null) return;
      final target = widget.padding.top + row * _extent;
      final max = _scroll.position.maxScrollExtent;
      _scroll.jumpTo(target.clamp(0.0, max));
      if (target > max && frames > 1) _scrollTo(node, frames - 1);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  KeyEventResult _onTreeKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final ch = e.character;
    final mods = HardwareKeyboard.instance;
    if (ch == null ||
        ch.trim().isEmpty && _typeAhead.isEmpty ||
        ch.runes.any((r) => r < 0x20) ||
        mods.isControlPressed ||
        mods.isMetaPressed ||
        mods.isAltPressed) {
      return KeyEventResult.ignored;
    }
    _typeAhead += ch;
    _typeAheadTimer?.cancel();
    _typeAheadTimer = Timer(_typeAheadReset, () => _typeAhead = '');
    final prefix = _typeAhead;
    unawaited(
      _tree.seek(prefix).then((node) {
        if (node != null && mounted && prefix == _typeAhead) _scrollTo(node);
      }),
    );
    return KeyEventResult.handled;
  }

  LibraryMarks get _currentMarks {
    final view = widget.view;
    final now =
        view.serverNow(clock.now().millisecondsSinceEpoch) ??
        clock.now().millisecondsSinceEpoch;
    final key = (view.room, now ~/ 60000);
    if (_marks == null || _marksFor != key) {
      _marksFor = key;
      final marks = _marks = LibraryMarks(view.room, now);
      _expiry?.cancel();
      if (marks.nextExpiryMs case final at?) {
        _expiry = Timer(Duration(milliseconds: at - now + 50), () {
          _marksFor = null;
          _redraw();
        });
      }
    }
    return _marks!;
  }

  void _toast(String message, {bool error = false, String? tag}) {
    if (!mounted) return;
    showToast(
      context,
      ToastData(
        message,
        kind: error ? ToastKind.error : ToastKind.info,
        tag: tag,
      ),
    );
  }

  Future<bool> _send(
    Command c, {
    required String what,
    String? ok,
    String? key,
    void Function(Result)? onResult,
  }) async {
    if (key != null) setState(() => _requesting.add(key));
    final messenger = ScaffoldMessenger.of(context);
    ToastData? toast = ok == null ? null : ToastData(ok);
    try {
      final res = await widget.send(c);
      onResult?.call(res);
    } on CommandError catch (e) {
      final detail = e.error.detail.isEmpty ? '$e' : e.error.detail;
      toast = ToastData('Could not $what: $detail', kind: ToastKind.error);
    } catch (_) {
      toast = ToastData(
        'Lost the connection; check the queue before trying to $what again',
        kind: ToastKind.error,
      );
    }
    if (!mounted) return false;
    if (key != null) setState(() => _requesting.remove(key));
    if (toast != null) toastVia(messenger, toast);
    return toast?.kind != ToastKind.error;
  }

  Future<void> _request(Track t, [RequestChoice? choice]) async {
    final ok = await _send(
      Command(
        request: Request(
          track: t.ref,
          dedication: choice == null || choice.dedication.isEmpty
              ? null
              : choice.dedication,
          dedicatedToUserId: choice == null || choice.dedicatedTo.isEmpty
              ? null
              : choice.dedicatedTo,
          locked: choice?.locked == true ? true : null,
          nonAutoplay: (choice?.nonAutoplay ?? _nonAutoplay) ? true : null,
        ),
      ),
      what: 'request ${t.title}',
      ok: 'Requested ${t.title}',
      key: trackKey(t),
    );
    // A catalogue track joins the library when requested.
    if (ok && !t.hasAddedUnixMs() && mounted) {
      _treeStale = true;
      _catchUp();
    }
  }

  Future<void> _requestWith(Track t) async {
    final choice = await showRequestSheet(
      context,
      track: t,
      canLock: widget.permissions.lock,
      nonAutoplay: _nonAutoplay,
      recipients: widget.recipients,
    );
    if (choice != null) await _request(t, choice);
  }

  Future<void> _requestAlbum(LibraryNode album) => _send(
    Command(
      request: Request(
        album: album.album,
        nonAutoplay: _nonAutoplay ? true : null,
      ),
    ),
    what: 'request ${album.title}',
    ok: 'Requested ${album.title}',
  );

  Future<void> _addRestOfAlbum(LibraryNode album) async {
    final tag = 'add-rest-${album.ref.id}';
    _toast('Adding the rest of ${album.title}…', tag: tag);
    try {
      final r = await widget.addRestOfAlbum!(album.ref.id);
      _toast(r.message, error: !r.ok, tag: tag);
    } catch (e) {
      _toast(
        "Couldn't add the rest of ${album.title}: $e",
        error: true,
        tag: tag,
      );
    }
  }

  Future<void> _ban(Track t) async {
    final length = await showBanDialog(context, t);
    if (length == null || !mounted) return;
    final now =
        widget.view.serverNow(clock.now().millisecondsSinceEpoch) ??
        clock.now().millisecondsSinceEpoch;
    await _send(
      Command(
        ban: Ban(
          target: BanTarget(track: t.ref),
          untilUnixMs: switch (length.duration) {
            final d? => Int64(now + d.inMilliseconds),
            null => null,
          },
        ),
      ),
      what: 'ban ${t.title}',
    );
  }

  Future<void> _unban(Track t) => _send(
    Command(
      unban: Unban(target: BanTarget(track: t.ref)),
    ),
    what: 'lift the ban on ${t.title}',
  );

  String? _requestHint(Track t, LibraryMarks marks) {
    if (!_live) return 'Not connected';
    if (!widget.permissions.request) return "You can't request tracks";
    if (marks.ban(t) != null) return 'Banned';
    return switch (marks.queued(t)) {
      QueueMark.playing => 'Playing now',
      QueueMark.requested => 'Already requested',
      null => _requesting.contains(trackKey(t)) ? 'Requesting…' : null,
    };
  }

  List<_Action> _trackActions(Track t, LibraryMarks marks) => [
    if (_requestHint(t, marks) == null) _Action.request,
    if (_canRate && t.hasAddedUnixMs()) _Action.rate,
    if (_canTag && t.hasAddedUnixMs()) ...[
      _Action.tags,
      if (_selection == null) _Action.select,
    ],
    if (widget.permissions.ban && _live && t.hasAddedUnixMs())
      marks.ban(t) == null ? _Action.ban : _Action.unban,
    _Action.info,
  ];

  Future<void> _menu(
    Offset at, {
    required String title,
    required List<_Action> actions,
    Track? track,
    LibraryNode? album,
  }) async {
    if (actions.isEmpty) return;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final picked = await showRowMenu<_Action>(
      context: context,
      position: RelativeRect.fromRect(
        at & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem(
          enabled: false,
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        const PopupMenuDivider(),
        for (final a in actions)
          PopupMenuItem(
            key: Key('library-action-${a.name}'),
            value: a,
            child: ListTile(
              dense: true,
              leading: Icon(switch (a) {
                _Action.request => Icons.playlist_add,
                _Action.requestAlbum => Icons.library_add,
                _Action.addRestOfAlbum => Icons.playlist_add,
                _Action.rate => Icons.star_outline_rounded,
                _Action.tags => Icons.sell_outlined,
                _Action.select => Icons.checklist,
                _Action.ban => Icons.block,
                _Action.unban => Icons.lock_open,
                _Action.info => Icons.info_outline,
              }),
              title: Text(switch (a) {
                _Action.request => 'Request…',
                _Action.requestAlbum => 'Request whole album',
                _Action.addRestOfAlbum => 'Add rest of album',
                _Action.rate => 'Rate…',
                _Action.tags => 'Tags…',
                _Action.select => 'Select for tagging',
                _Action.ban => 'Ban track…',
                _Action.unban => 'Lift ban',
                _Action.info => 'Information',
              }),
            ),
          ),
      ],
    );
    if (!mounted) return;
    switch (picked) {
      case _Action.request when track != null:
        await _requestWith(track);
      case _Action.requestAlbum when album != null:
        await _requestAlbum(album);
      case _Action.addRestOfAlbum when album != null:
        await _addRestOfAlbum(album);
      case _Action.rate:
        await _rate(
          title: title,
          current: track == null || _listing.ratedBy.isNotEmpty
              ? null
              : track.rating,
          track: track,
          node: album,
        );
      case _Action.tags:
        await _editTags(title, [
          if (track != null) TagTarget(track: track.ref),
          if (album != null) TagTarget(node: album.ref),
        ]);
      case _Action.select when track != null:
        _select(track);
      case _Action.ban when track != null:
        await _ban(track);
      case _Action.unban when track != null:
        await _unban(track);
      case _Action.info when track != null:
        await showTrackInfo(context, track);
      default:
    }
  }

  String _banLabel(BanInfo b) => b.hasUntilUnixMs()
      ? 'Banned until ${wallClock(context, b.untilUnixMs.toInt(), widget.view.serverOffsetMs)}'
      : 'Banned';

  String? _queuedLabel(QueueMark? m) => switch (m) {
    QueueMark.playing => 'Playing',
    QueueMark.requested => 'Requested',
    null => null,
  };

  Widget _trackRow(
    Track t, {
    required int depth,
    required String subtitle,
    required LibraryMarks marks,
    Key? key,
  }) {
    final hint = _requestHint(t, marks);
    final ban = marks.ban(t);
    final actions = _trackActions(t, marks);
    final row = context.skin.libraryRow(
      context,
      LibraryRowData(
        kind: LibraryRowKind.track,
        title: t.title,
        subtitle: subtitle,
        depth: depth,
        track: t,
        queued: _queuedLabel(marks.queued(t)),
        isNew: t.hasAddedUnixMs() && marks.isNew(t.addedUnixMs.toInt()),
        banned: ban == null ? null : _banLabel(ban),
        requestable: true,
        onRequest: hint == null ? () => _request(t) : null,
        requestHint: hint,
        sourceBadge: SourceBadge(t),
        menu: true,
        othersRating: _listing.ratedBy.isNotEmpty,
        tags: t.tags,
        selected: _selection == null || !t.hasAddedUnixMs()
            ? null
            : _selection!.containsKey(trackKey(t)),
        onTap: _selection != null && t.hasAddedUnixMs()
            ? () => _select(t)
            : () => _treeFocus.requestFocus(),
      ),
    );
    return QueueTileChrome(
      key: key,
      onMenu: (at) => _menu(at, title: t.title, actions: actions, track: t),
      child: row,
    );
  }

  Widget _treeRow(TreeRow r, LibraryMarks marks) {
    final skin = context.skin;
    switch (r) {
      case LoaderRow():
        if (!r.failed) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _live && widget.active) _tree.load(r);
          });
        }
        return skin.libraryRow(
          context,
          LibraryRowData(
            kind: r.failed ? LibraryRowKind.failed : LibraryRowKind.loading,
            title: r.failed ? "Couldn't load · tap to retry" : 'Fetching…',
            depth: r.depth,
            onTap: r.failed ? () => _tree.retry(r) : null,
          ),
        );
      case NodeRow(:final node):
        final kind = switch (node.ref.kind) {
          BrowseKind.BROWSE_KIND_ALBUM => LibraryRowKind.album,
          BrowseKind.BROWSE_KIND_LOOSE => LibraryRowKind.loose,
          _ => LibraryRowKind.artist,
        };
        final isNew = marks.isNew(node.newestAddedUnixMs.toInt());
        final albumActions = [
          if (node.hasAlbum() && widget.permissions.requestAlbum && _live)
            _Action.requestAlbum,
          if (widget.addRestOfAlbum != null &&
              _live &&
              node.album.source == 'spotify')
            _Action.addRestOfAlbum,
          if (_canRate && node.ref.id.isNotEmpty) _Action.rate,
          if (_canTag && node.ref.id.isNotEmpty) _Action.tags,
        ];
        final row = skin.libraryRow(
          context,
          LibraryRowData(
            kind: kind,
            title: node.title,
            subtitle: node.year > 0 ? '${node.year}' : '',
            depth: r.depth,
            expanded: r.expanded,
            isNew: isNew,
            menu: albumActions.isNotEmpty,
            onTap: () => _toggle(r),
          ),
        );
        return KeyedSubtree(
          key: ValueKey('node-${r.key}'),
          child: albumActions.isEmpty
              ? row
              : QueueTileChrome(
                  onMenu: (at) => _menu(
                    at,
                    title: node.title,
                    actions: albumActions,
                    album: node,
                  ),
                  child: row,
                ),
        );
      case TrackRow(:final track):
        return _trackRow(
          track,
          depth: r.depth,
          subtitle: track.durationMs > 0 ? formatMinutes(track.durationMs) : '',
          marks: marks,
          key: ValueKey('track-${trackKey(track)}'),
        );
    }
  }

  void _toggle(NodeRow r) {
    _treeFocus.requestFocus();
    final opening = !r.expanded;
    _tree.toggle(r);
    if (r.depth != 0) return;
    final loc = widget.location;
    if (opening) {
      if (loc.artistId != r.node.ref.id) _opened = r.node.ref.id;
      widget.onNavigate(
        loc.copyWith(artist: () => r.node.ref.id, artistName: r.node.title),
        replace: true,
      );
    } else if (loc.artistId == r.node.ref.id) {
      widget.onNavigate(loc.copyWith(artist: () => null), replace: true);
    }
  }

  Widget _resultRow(ResultRow r, LibraryMarks marks) {
    final skin = context.skin;
    switch (r) {
      case GroupHeaderRow(:final group):
        return KeyedSubtree(
          key: ValueKey('group-${group.id}'),
          child: skin.libraryRow(
            context,
            LibraryRowData(
              kind: LibraryRowKind.header,
              title: group.label,
              subtitle: group.note ?? '',
            ),
          ),
        );
      case ResultTrackRow(:final track):
        final also = track.alsoOn.isEmpty
            ? ''
            : ' · also on ${track.alsoOn.join(', ')}';
        return _trackRow(
          track,
          depth: 0,
          subtitle: '${describeTrack(track)}$also',
          marks: marks,
          key: ValueKey('result-${trackKey(track)}'),
        );
      case MoreRow(:final group):
        return KeyedSubtree(
          key: ValueKey('more-${group.id}'),
          child: skin.libraryRow(
            context,
            LibraryRowData(
              kind: LibraryRowKind.more,
              title: 'More from ${group.label}',
              onTap: _live && !group.loading && !_search.searching
                  ? () => _search.more(group)
                  : null,
            ),
          ),
        );
    }
  }

  Widget _raterItem(ActorData? r, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (r != null) ...[actorBadge(r, 24), const SizedBox(width: 10)],
      Flexible(child: Text(label)),
    ],
  );

  Widget _ratersChip() {
    final by = _listing.ratedBy;
    final rater = by.isEmpty
        ? widget.me
        : widget.raters?.where((r) => r.userId == by).firstOrNull;
    final name = by.isEmpty ? null : rater?.name ?? 'Someone';
    return PopupMenuButton<String>(
      key: const Key('filter-rated-by'),
      enabled: _live,
      tooltip: 'Whose ratings',
      onSelected: _setRatedBy,
      itemBuilder: (_) => [
        PopupMenuItem(
          key: const Key('rated-by-me'),
          value: '',
          child: _raterItem(widget.me, 'My ratings'),
        ),
        for (final r in widget.raters ?? const <ActorData>[])
          PopupMenuItem(
            key: Key('rated-by-${r.userId}'),
            value: r.userId,
            child: _raterItem(r, "${r.name}'s ratings"),
          ),
      ],
      child: Chip(
        avatar: rater == null
            ? const Icon(Icons.person_outline, size: 18)
            : actorBadge(rater, 24),
        label: Text(name == null ? 'My ratings' : "$name's ratings"),
      ),
    );
  }

  Widget _tagRail() {
    final names = [
      for (final t in _tags) t.name,
      if (_listing.tag.isNotEmpty && !_tags.any((t) => t.name == _listing.tag))
        _listing.tag,
    ];
    final seasonal = {
      for (final t in _tags)
        if (t.seasonal) t.name,
    };
    return SizedBox(
      height: 44,
      child: ListView(
        key: const Key('tag-rail'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        children: [
          for (final name in names)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                key: Key('tag-$name'),
                avatar: seasonal.contains(name)
                    ? const Icon(Icons.celebration_outlined, size: 16)
                    : null,
                label: Text(name),
                tooltip: seasonal.contains(name)
                    ? 'Seasonal: plays only while an event names it'
                    : null,
                selected: _listing.tag == name,
                onSelected: _live ? (on) => _setTag(on ? name : '') : null,
              ),
            ),
        ],
      ),
    );
  }

  Widget _selectionBar(Map<String, Track> selection) {
    final n = selection.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Row(
        key: const Key('selection-bar'),
        children: [
          Expanded(
            child: Text(
              n == 0
                  ? 'Tap tracks to select them'
                  : n == 1
                  ? '1 track selected'
                  : '$n tracks selected',
            ),
          ),
          if (n > 0)
            TextButton(
              key: const Key('selection-clear'),
              onPressed: () => setState(selection.clear),
              child: const Text('Clear'),
            ),
          FilledButton.icon(
            key: const Key('selection-tags'),
            onPressed: n > 0 && _live
                ? () => _editTags(
                    n == 1 ? selection.values.single.title : 'Selected tracks',
                    [for (final t in selection.values) TagTarget(track: t.ref)],
                    selection: true,
                  )
                : null,
            icon: const Icon(Icons.sell_outlined),
            label: const Text('Tags…'),
          ),
          IconButton(
            key: const Key('selection-done'),
            tooltip: 'Stop selecting',
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => _selection = null),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final marks = _currentMarks;
    final searching = _searching;
    final error = _search.error;
    final extent = _extent;
    final limitText = libraryLimitText(widget.view.room.theme?.libraryLimit);
    final Widget body;
    if (searching) {
      _shownRows = null;
      final rows = _search.rows;
      body = ListView.builder(
        key: const Key('library-results'),
        controller: _scroll,
        padding: widget.padding,
        itemExtent: extent,
        itemCount: rows.length,
        itemBuilder: (_, i) => _resultRow(rows[i], marks),
      );
    } else if (_tree.empty) {
      _shownRows = null;
      body = Center(
        child: Text(switch (_listing.filter) {
          _ when _listing.tag.isNotEmpty => 'No tracks tagged ${_listing.tag}',
          LibraryFilter.all when limitText != null =>
            'Nothing in the library fits the event',
          LibraryFilter.all => 'The library is empty',
          LibraryFilter.recent => 'Nothing added in the last week',
          _ when _listing.ratedBy.isNotEmpty => 'No tracks rated like that',
          _ => "You haven't rated any tracks like that",
        }),
      );
    } else {
      final rows = _shownRows = _tree.rows;
      body = Focus(
        focusNode: _treeFocus,
        onKeyEvent: _onTreeKey,
        child: ListView.builder(
          key: const Key('library-tree'),
          controller: _scroll,
          padding: widget.padding,
          itemExtent: extent,
          itemCount: rows.length,
          itemBuilder: (_, i) => _treeRow(rows[i], marks),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
          child: Row(
            children: [
              IconButton(
                key: const Key('library-back'),
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => widget.onHistory(-1),
              ),
              IconButton(
                key: const Key('library-forward'),
                tooltip: 'Forward',
                icon: const Icon(Icons.arrow_forward),
                onPressed: () => widget.onHistory(1),
              ),
              const SizedBox(width: 4),
              if (widget.permissions.tags)
                IconButton(
                  key: const Key('library-select'),
                  tooltip: _selection == null
                      ? 'Select tracks to tag'
                      : 'Stop selecting',
                  isSelected: _selection != null,
                  icon: const Icon(Icons.checklist),
                  onPressed: _live
                      ? () => setState(
                          () => _selection = _selection == null ? {} : null,
                        )
                      : null,
                ),
              Expanded(
                child: TextField(
                  key: const Key('search'),
                  controller: _controller,
                  enabled: _live,
                  decoration: InputDecoration(
                    labelText: 'Search',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: searching
                        ? IconButton(
                            key: const Key('search-clear'),
                            tooltip: 'Clear',
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _controller.clear();
                              _commit('');
                            },
                          )
                        : null,
                  ),
                  onChanged: _onChanged,
                  onSubmitted: (text) {
                    _debounce?.cancel();
                    _commit(text);
                  },
                ),
              ),
            ],
          ),
        ),
        if (limitText != null)
          Padding(
            key: const Key('library-limit'),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                const Icon(Icons.celebration_outlined, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    limitText,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final f in LibraryFilter.values)
                ChoiceChip(
                  key: Key('filter-${f.code ?? 'all'}'),
                  label: Text(switch (f) {
                    LibraryFilter.all => 'All',
                    LibraryFilter.recent => 'Recently added',
                    LibraryFilter.rated => 'Rated',
                    LibraryFilter.one => '★',
                    LibraryFilter.two => '★★',
                    LibraryFilter.three => '★★★',
                  }),
                  tooltip: switch (f) {
                    LibraryFilter.one => 'Rated 1 star',
                    LibraryFilter.two => 'Rated 2 stars',
                    LibraryFilter.three => 'Rated 3 stars',
                    _ => null,
                  },
                  selected: _listing.filter == f,
                  onSelected: _live ? (_) => _setFilter(f) : null,
                ),
              if ((widget.raters?.isNotEmpty ?? false) ||
                  _listing.ratedBy.isNotEmpty)
                _ratersChip(),
              FilterChip(
                key: const Key('non-autoplay'),
                label: const Text('Keep my requests out of background play'),
                selected: _nonAutoplay,
                onSelected: (v) => setState(() => _nonAutoplay = v),
              ),
            ],
          ),
        ),
        if (_tags.isNotEmpty || _listing.tag.isNotEmpty) _tagRail(),
        if (_selection case final selection?) _selectionBar(selection),
        if (error != null && searching)
          ListTile(
            title: Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(child: body),
      ],
    );
  }
}

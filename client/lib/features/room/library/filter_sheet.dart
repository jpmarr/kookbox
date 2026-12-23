import 'package:material_ui/material_ui.dart';

import '../../../domain/library_location.dart';
import '../../../protocol/protocol.dart';
import '../../../skin/skin.dart';
import '../../../ui/avatar.dart';

class FilterLabel extends StatelessWidget {
  const FilterLabel(this.filter, {super.key});

  final LibraryFilter filter;

  @override
  Widget build(BuildContext context) => switch (filter) {
    LibraryFilter.all => const Text('All'),
    LibraryFilter.recent => const Text('Recently added'),
    LibraryFilter.rated => const Text('Rated'),
    LibraryFilter.one => _stars(1),
    LibraryFilter.two => _stars(2),
    LibraryFilter.three => _stars(3),
  };

  Widget _stars(int n) => Semantics(
    label: n == 1 ? 'Rated 1 star' : 'Rated $n stars',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < n; i++) const Icon(Icons.star_rounded, size: 18),
      ],
    ),
  );
}

/// Picks what the library shows; each pick goes to [onChanged] at once.
Future<void> showFilterSheet(
  BuildContext context, {
  required ListingFilter listing,
  required ValueChanged<ListingFilter> onChanged,
  required List<LibraryTag> tags,
  required List<ActorData> raters,
  ActorData? me,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (_) => _FilterSheet(
    listing: listing,
    onChanged: onChanged,
    tags: tags,
    raters: raters,
    me: me,
  ),
);

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.listing,
    required this.onChanged,
    required this.tags,
    required this.raters,
    required this.me,
  });

  final ListingFilter listing;
  final ValueChanged<ListingFilter> onChanged;
  final List<LibraryTag> tags;
  final List<ActorData> raters;
  final ActorData? me;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late var _listing = widget.listing;

  void _set(LibraryFilter filter, String ratedBy, String tag) {
    final to = ListingFilter(filter, filter.byRating ? ratedBy : '', tag);
    if (to == _listing) return;
    setState(() => _listing = to);
    widget.onChanged(to);
  }

  Widget _section(String title, List<Widget> chips) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: chips),
      ],
    ),
  );

  Widget _rater(String key, String userId, String name, ActorData? actor) {
    final ListingFilter(:filter, :ratedBy, :tag) = _listing;
    return ChoiceChip(
      key: Key('rated-by-$key'),
      avatar: actor == null ? null : actorBadge(actor, 24),
      showCheckmark: false,
      label: Text(name),
      selected: filter.byRating && ratedBy == userId,
      onSelected: (_) =>
          _set(filter.byRating ? filter : LibraryFilter.rated, userId, tag),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ListingFilter(:filter, :ratedBy, :tag) = _listing;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _section('Show', [
            for (final f in LibraryFilter.values)
              ChoiceChip(
                key: Key('filter-${f.code ?? 'all'}'),
                label: FilterLabel(f),
                selected: filter == f,
                onSelected: (_) => _set(f, ratedBy, tag),
              ),
          ]),
          if (widget.raters.isNotEmpty)
            _section('Whose ratings', [
              _rater('me', '', 'Mine', widget.me),
              for (final r in widget.raters)
                if (r.userId case final id?) _rater(id, id, r.name, r),
            ]),
          if (widget.tags.isNotEmpty)
            _section('Tag', [
              for (final t in widget.tags)
                ChoiceChip(
                  key: Key('tag-${t.name}'),
                  avatar: t.seasonal
                      ? const Icon(Icons.celebration_outlined, size: 16)
                      : null,
                  label: Text(t.name),
                  tooltip: t.seasonal
                      ? 'Seasonal: plays only while an event names it'
                      : null,
                  selected: tag == t.name,
                  onSelected: (on) => _set(filter, ratedBy, on ? t.name : ''),
                ),
            ]),
        ],
      ),
    );
  }
}

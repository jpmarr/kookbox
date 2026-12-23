import 'package:flutter/foundation.dart';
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

typedef FilterOptions = ({
  ListingFilter listing,
  List<LibraryTag> tags,
  List<ActorData> raters,
});

Future<void> showFilterSheet(
  BuildContext context, {
  required ValueListenable<FilterOptions> options,
  required ValueChanged<ListingFilter> onChanged,
  ActorData? me,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (_) => ValueListenableBuilder(
    valueListenable: options,
    builder: (_, options, _) =>
        _FilterSheet(options: options, onChanged: onChanged, me: me),
  ),
);

class _FilterSheet extends StatelessWidget {
  const _FilterSheet({
    required this.options,
    required this.onChanged,
    required this.me,
  });

  final FilterOptions options;
  final ValueChanged<ListingFilter> onChanged;
  final ActorData? me;

  void _set(LibraryFilter filter, String ratedBy, String tag) =>
      onChanged(ListingFilter(filter, filter.byRating ? ratedBy : '', tag));

  Widget _section(BuildContext context, String title, List<Widget> chips) =>
      Padding(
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
    final ListingFilter(:filter, :ratedBy, :tag) = options.listing;
    return ChoiceChip(
      key: Key('rated-by-$key'),
      avatar: actor == null
          ? null
          : ExcludeSemantics(child: actorBadge(actor, 24)),
      showCheckmark: false,
      label: Text(name),
      selected: filter.byRating && ratedBy == userId,
      onSelected: (_) =>
          _set(filter.byRating ? filter : LibraryFilter.rated, userId, tag),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ListingFilter(:filter, :ratedBy, :tag) = options.listing;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _section(context, 'Show', [
            for (final f in LibraryFilter.values)
              ChoiceChip(
                key: Key('filter-${f.code ?? 'all'}'),
                label: FilterLabel(f),
                selected: filter == f,
                onSelected: (_) => _set(f, ratedBy, tag),
              ),
          ]),
          if (options.raters.isNotEmpty)
            _section(context, 'Whose ratings', [
              _rater('me', '', 'Mine', me),
              for (final r in options.raters)
                if (r.userId case final id?) _rater(id, id, r.name, r),
            ]),
          if (options.tags.isNotEmpty)
            _section(context, 'Tag', [
              for (final t in options.tags)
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

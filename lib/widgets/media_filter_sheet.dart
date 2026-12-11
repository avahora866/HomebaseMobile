import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/media.dart';
import '../providers/media_provider.dart';
import '../theme/app_theme.dart';
import '../utils/media_logic.dart';

const _optionKeys = ['status', 'publicationStatus', 'kind'];
const _labelKeys = ['fandoms', 'tags', 'genres'];

/// How many filter groups are narrowing the list (search is not counted —
/// it has its own field).
int activeFilterCount(MediaFilters f) =>
    f.options.values.where((v) => v.isNotEmpty).length +
    f.labels.values.where((v) => v.isNotEmpty).length +
    (f.minRating != null ? 1 : 0) +
    (f.animated != 'all' ? 1 : 0);

Future<void> showMediaFilterSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    useSafeArea: true,
    builder: (_) => const _MediaFilterSheet(),
  );
}

class _MediaFilterSheet extends StatelessWidget {
  const _MediaFilterSheet();

  @override
  Widget build(BuildContext context) {
    return Consumer<MediaProvider>(
      builder: (context, provider, _) {
        final type = provider.selectedType;
        final info = type == null ? null : provider.typeInfo(type);
        if (type == null || info == null) return const SizedBox.shrink();
        final items = provider.itemsByType[type] ?? const <MediaItem>[];
        final filters = provider.filtersByType[type] ?? const MediaFilters.empty();

        List<String> optionsFor(String key) => switch (key) {
              'status' => info.statuses,
              'publicationStatus' => info.publicationStatuses,
              _ => info.kinds,
            };

        void toggle(bool labels, String key, String value, bool on) {
          final group = labels ? filters.labels : filters.options;
          final current = {...(group[key] ?? <String>{})};
          on ? current.add(value) : current.remove(value);
          final next = {...group, key: current};
          provider.setFilters(labels ? filters.copyWith(labels: next) : filters.copyWith(options: next));
        }

        Widget group(String title, List<Widget> chips) => Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.body(12, weight: FontWeight.w600, color: AppColors.ink(0.6))),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 8, children: chips),
                ],
              ),
            );

        final steps = ratingSteps(info.wholeStarsOnly).where((s) => s > 0);
        final rating = filters.minRating;

        return Container(
          decoration: const BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Filters', style: AppTypography.heading(17))),
                    TextButton(
                      // Keeps the search text: it lives in the screen's search box.
                      onPressed: activeFilterCount(filters) == 0
                          ? null
                          : () => provider.setFilters(MediaFilters(search: filters.search)),
                      child: const Text('Clear'),
                    ),
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
                  ],
                ),
                for (final key in info.filters.where(_optionKeys.contains))
                  group(fieldLabel(info, key), [
                    for (final o in optionsFor(key))
                      FilterChip(
                        label: Text(o),
                        selected: filters.options[key]?.contains(o) ?? false,
                        onSelected: (on) => toggle(false, key, o, on),
                      ),
                  ]),
                for (final key in info.filters.where(_labelKeys.contains))
                  group(fieldLabel(info, key), [
                    for (final o in labelOptions(items, key))
                      FilterChip(
                        label: Text(o),
                        selected: filters.labels[key]?.contains(o) ?? false,
                        onSelected: (on) => toggle(true, key, o, on),
                      ),
                  ]),
                if (info.filters.contains('rating'))
                  group('Rating', [
                    ChoiceChip(
                      label: const Text('Any'),
                      selected: rating == null,
                      onSelected: (_) => provider.setFilters(filters.copyWith(clearMinRating: true)),
                    ),
                    ChoiceChip(
                      label: const Text('Unrated'),
                      selected: rating == 'unrated',
                      onSelected: (_) => provider.setFilters(filters.copyWith(minRating: 'unrated')),
                    ),
                    for (final s in steps)
                      ChoiceChip(
                        label: Text('≥ ${s % 1 == 0 ? s.toInt() : s}'),
                        selected: rating == s,
                        onSelected: (_) => provider.setFilters(filters.copyWith(minRating: s)),
                      ),
                  ]),
                if (info.filters.contains('animated'))
                  group('Animation', [
                    for (final (value, label) in const [('all', 'All'), ('animated', 'Animated'), ('live', 'Live action')])
                      ChoiceChip(
                        label: Text(label),
                        selected: filters.animated == value,
                        onSelected: (_) => provider.setFilters(filters.copyWith(animated: value)),
                      ),
                  ]),
              ],
            ),
          ),
        );
      },
    );
  }
}

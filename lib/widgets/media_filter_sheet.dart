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

Future<void> _showNested(BuildContext context, Widget child) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    useSafeArea: true,
    builder: (_) => child,
  );
}

/// The type's option list for an option filter key.
List<String> _optionsFor(MediaTypeInfo info, String key) => switch (key) {
      'status' => info.statuses,
      'publicationStatus' => info.publicationStatuses,
      _ => info.kinds,
    };

/// Single-choice entries for Rating and Animation: label, whether it's chosen, and how to apply it.
typedef _Choice = (String, bool Function(MediaFilters), MediaFilters Function(MediaFilters));

List<_Choice> _ratingChoices(MediaTypeInfo info) => [
      ('Any', (f) => f.minRating == null, (f) => f.copyWith(clearMinRating: true)),
      ('Unrated', (f) => f.minRating == 'unrated', (f) => f.copyWith(minRating: 'unrated')),
      for (final s in ratingSteps(info.wholeStarsOnly).where((s) => s > 0))
        ('≥ ${s % 1 == 0 ? s.toInt() : s}', (f) => f.minRating == s, (f) => f.copyWith(minRating: s)),
    ];

final List<_Choice> _animatedChoices = [
  for (final (value, label) in const [('all', 'All'), ('animated', 'Animated'), ('live', 'Live action')])
    (label, (MediaFilters f) => f.animated == value, (MediaFilters f) => f.copyWith(animated: value)),
];

String _choiceSummary(List<_Choice> choices, MediaFilters f) =>
    choices.firstWhere((c) => c.$2(f), orElse: () => choices.first).$1;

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

        Widget row(String title, String summary, VoidCallback? onTap, {bool active = false}) => ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(title, style: AppTypography.body(15)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: Text(
                      summary,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(14,
                          weight: active ? FontWeight.w600 : FontWeight.w400,
                          color: active ? AppColors.accent : AppColors.ink(0.55)),
                    ),
                  ),
                  if (onTap != null) Icon(Icons.chevron_right, color: AppColors.ink(0.4)),
                ],
              ),
              onTap: onTap,
            );

        final ratingChoices = _ratingChoices(info);

        return _SheetFrame(
          header: Row(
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
          children: [
            for (final key in info.filters.where(_optionKeys.contains))
              row(
                fieldLabel(info, key),
                filterSummary(filters.options[key] ?? const <String>{}),
                () => _showNested(context, _ChecklistSheet(filterKey: key, isLabel: false)),
                active: (filters.options[key] ?? const <String>{}).isNotEmpty,
              ),
            for (final key in info.filters.where(_labelKeys.contains))
              if (labelOptions(items, key).isEmpty)
                row(fieldLabel(info, key), 'None yet', null)
              else
                row(
                  fieldLabel(info, key),
                  filterSummary(filters.labels[key] ?? const <String>{}),
                  () => _showNested(context, _ChecklistSheet(filterKey: key, isLabel: true)),
                  active: (filters.labels[key] ?? const <String>{}).isNotEmpty,
                ),
            if (info.filters.contains('rating'))
              row(
                'Rating',
                _choiceSummary(ratingChoices, filters),
                () => _showNested(context, _ChoiceSheet(title: 'Rating', choices: ratingChoices)),
                active: filters.minRating != null,
              ),
            if (info.filters.contains('animated'))
              row(
                'Animation',
                _choiceSummary(_animatedChoices, filters),
                () => _showNested(context, _ChoiceSheet(title: 'Animation', choices: _animatedChoices)),
                active: filters.animated != 'all',
              ),
          ],
        );
      },
    );
  }
}

/// Rounded sheet with a fixed header and a scrolling body.
class _SheetFrame extends StatelessWidget {
  final Widget header;
  final List<Widget> children;
  const _SheetFrame({required this.header, required this.children});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      clipBehavior: Clip.antiAlias,
      // The keyboard's space sits outside the height cap, so the list keeps
      // 80% of whatever room is left above the keyboard.
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: (MediaQuery.of(context).size.height - MediaQuery.of(context).viewInsets.bottom) * 0.8,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Flexible(child: ListView(shrinkWrap: true, children: children)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _nestedHeader(BuildContext context, String title) => Row(
      children: [
        IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        Expanded(child: Text(title, style: AppTypography.heading(17))),
      ],
    );

/// Multi-select checklist for one option or label filter; label filters get a search box.
class _ChecklistSheet extends StatefulWidget {
  final String filterKey;
  final bool isLabel;
  const _ChecklistSheet({required this.filterKey, required this.isLabel});

  @override
  State<_ChecklistSheet> createState() => _ChecklistSheetState();
}

class _ChecklistSheetState extends State<_ChecklistSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<MediaProvider>(
      builder: (context, provider, _) {
        final type = provider.selectedType;
        final info = type == null ? null : provider.typeInfo(type);
        if (type == null || info == null) return const SizedBox.shrink();
        final key = widget.filterKey;
        final filters = provider.filtersByType[type] ?? const MediaFilters.empty();
        final group = widget.isLabel ? filters.labels : filters.options;
        final selected = group[key] ?? const <String>{};
        final all = widget.isLabel
            ? labelOptions(provider.itemsByType[type] ?? const <MediaItem>[], key)
            : _optionsFor(info, key);
        final shown = widget.isLabel ? matchOptions(all, _search.text) : all;
        final label = fieldLabel(info, key);

        void toggle(String value, bool on) {
          final next = {...selected};
          on ? next.add(value) : next.remove(value);
          final updated = {...group, key: next};
          provider.setFilters(
              widget.isLabel ? filters.copyWith(labels: updated) : filters.copyWith(options: updated));
        }

        return _SheetFrame(
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _nestedHeader(context, label),
              if (widget.isLabel)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      hintText: 'Search ${label.toLowerCase()}…',
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
            ],
          ),
          children: [
            for (final o in shown)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(o),
                value: selected.contains(o),
                onChanged: (on) => toggle(o, on ?? false),
              ),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(all.isEmpty ? 'None yet' : 'No matches', style: AppTypography.body(14, color: AppColors.ink(0.5))),
              ),
          ],
        );
      },
    );
  }
}

/// Single-choice list for Rating or Animation; picking one closes the sheet.
class _ChoiceSheet extends StatelessWidget {
  final String title;
  final List<_Choice> choices;
  const _ChoiceSheet({required this.title, required this.choices});

  @override
  Widget build(BuildContext context) {
    return Consumer<MediaProvider>(
      builder: (context, provider, _) {
        final type = provider.selectedType;
        if (type == null) return const SizedBox.shrink();
        final filters = provider.filtersByType[type] ?? const MediaFilters.empty();
        return _SheetFrame(
          header: _nestedHeader(context, title),
          children: [
            for (final c in choices)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(c.$1),
                trailing: c.$2(filters) ? Icon(Icons.check, color: AppColors.accent) : null,
                onTap: () {
                  provider.setFilters(c.$3(filters));
                  Navigator.pop(context);
                },
              ),
          ],
        );
      },
    );
  }
}

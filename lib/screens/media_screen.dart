import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/media.dart';
import '../providers/media_provider.dart';
import '../theme/app_theme.dart';
import '../utils/media_logic.dart';
import '../widgets/media_add_sheet.dart';
import '../widgets/media_filter_sheet.dart';
import '../widgets/update_run_sheet.dart';
import 'media_detail_route.dart';

const _sortLabels = {'name': 'Name', 'rating': 'Rating', 'logDate': 'Last checked'};
const addedNotice = 'The rest is filled in by the next weekly update.';

String ratingText(double? rating) {
  if (rating == null) return '—';
  if (rating == 0) return '☆';
  return '★' * rating.floor() + (rating % 1 >= 0.5 ? '½' : '');
}

class MediaScreen extends StatefulWidget {
  const MediaScreen({super.key});

  @override
  State<MediaScreen> createState() => _MediaScreenState();
}

class _MediaScreenState extends State<MediaScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  /// Loads the types, then opens the selected type (the first on first open).
  Future<void> _start({bool force = false}) async {
    final provider = context.read<MediaProvider>();
    await provider.loadTypes();
    if (!mounted || provider.types.isEmpty) return;
    if (provider.updated == null || force) unawaited(provider.loadUpdated());
    final type = provider.selectedType ?? provider.types.first.type;
    await provider.selectType(type, force: force);
    if (!mounted) return;
    _syncSearch(provider);
  }

  void _select(MediaProvider provider, String type) {
    provider.selectType(type);
    _syncSearch(provider);
  }

  void _syncSearch(MediaProvider provider) {
    final type = provider.selectedType;
    final search = type == null ? '' : (provider.filtersByType[type]?.search ?? '');
    if (_searchCtrl.text != search) _searchCtrl.text = search;
  }

  Future<void> _add(MediaProvider provider, MediaTypeInfo info) async {
    final item = await showMediaAddSheet(context, info);
    if (item != null && mounted) openMediaDetail(context, item, notice: addedNotice);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Consumer<MediaProvider>(
          builder: (context, provider, _) {
            final type = provider.selectedType;
            final info = type == null ? null : provider.typeInfo(type);
            final cached = type != null && provider.itemsByType.containsKey(type);
            return Scaffold(
              backgroundColor: AppColors.bg,
              floatingActionButton: info == null || provider.showUpdated
                  ? null
                  : FloatingActionButton.extended(
                      onPressed: () => _add(provider, info),
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.bg,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add'),
                    ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(context, provider),
                  if (provider.types.isNotEmpty) _typeChips(provider),
                  if (provider.error != null) _errorBanner(provider.error!),
                  Expanded(child: provider.showUpdated ? _updatedBody(provider) : _body(provider, info, cached)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _header(BuildContext context, MediaProvider provider) => Container(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider, width: 2))),
        child: Row(
          children: [
            GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: AppColors.text),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text('Media', style: AppTypography.heading(17))),
            if (provider.types.isNotEmpty)
              IconButton(
                tooltip: 'Run update',
                visualDensity: VisualDensity.compact,
                onPressed: () => showUpdateRunSheet(context),
                icon: const Icon(Icons.sync_rounded, size: 22, color: AppColors.text),
              ),
          ],
        ),
      );

  Widget _typeChips(MediaProvider provider) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(provider.updated == null ? 'Updated' : 'Updated (${provider.updated!.length})'),
                selected: provider.showUpdated,
                onSelected: (_) => provider.openUpdated(),
              ),
            ),
            for (final t in provider.types)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(t.label),
                  selected: !provider.showUpdated && t.type == provider.selectedType,
                  onSelected: (_) => _select(provider, t.type),
                ),
              ),
          ],
        ),
      );

  Widget _errorBanner(String message) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
        child: Row(
          children: [
            Expanded(child: Text(message, style: AppTypography.body(13, color: AppColors.ink(0.8)))),
            TextButton(onPressed: () => _start(force: true), child: const Text('Retry')),
          ],
        ),
      );

  Widget _body(MediaProvider provider, MediaTypeInfo? info, bool cached) {
    if (info == null || !cached) {
      if (provider.error != null) return const SizedBox.shrink();
      return Center(
        child: Padding(
          padding: const EdgeInsets.only(top: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (provider.loading) ...[
                const CircularProgressIndicator(color: AppColors.accent),
                const SizedBox(height: 14),
                Text(provider.waking ? 'Waking Homebase up…' : 'Loading…',
                    style: AppTypography.body(13, color: AppColors.ink(0.55))),
              ],
            ],
          ),
        ),
      );
    }

    final type = info.type;
    final filters = provider.filtersByType[type] ?? const MediaFilters.empty();
    final items = provider.visibleItems();
    final sorts = info.sorts.where(_sortLabels.containsKey).toList();
    final sort = provider.sortByType[type] ?? sorts.firstOrNull;
    final active = activeFilterCount(filters);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
          child: TextField(
            controller: _searchCtrl,
            onChanged: (v) => provider.setFilters(filters.copyWith(search: v)),
            decoration: InputDecoration(
              hintText: 'Search by name…',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              filled: true,
              fillColor: AppColors.surface,
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.field),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 8, 0),
          child: Row(
            children: [
              Text('${items.length} of ${provider.topLevelCount()}',
                  style: AppTypography.body(13, color: AppColors.ink(0.6))),
              const Spacer(),
              TextButton.icon(
                onPressed: () => showMediaFilterSheet(context),
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: Text(active > 0 ? 'Filters ($active)' : 'Filters'),
              ),
              if (sorts.isNotEmpty)
                PopupMenuButton<String>(
                  tooltip: 'Sort',
                  icon: const Icon(Icons.sort_rounded),
                  initialValue: sort,
                  onSelected: provider.setSort,
                  itemBuilder: (_) => [
                    for (final s in sorts) PopupMenuItem(value: s, child: Text(_sortLabels[s]!)),
                  ],
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.accent,
            onRefresh: () => provider.selectType(type, force: true),
            child: items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: Center(
                          child: Text('Nothing here.', style: AppTypography.body(14, color: AppColors.ink(0.55))),
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 90),
                    itemCount: items.length,
                    itemBuilder: (context, i) => _MediaRow(
                      item: items[i],
                      hasProgress: info.hasProgress,
                      onTap: () => openMediaDetail(context, items[i]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

extension on _MediaScreenState {
  Widget _updatedBody(MediaProvider provider) {
    final items = provider.updated;
    if (items == null) {
      return Center(
        child: provider.updatedError != null
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                Text(provider.updatedError!, style: AppTypography.body(13, color: AppColors.ink(0.8))),
                TextButton(onPressed: provider.loadUpdated, child: const Text('Retry')),
              ])
            : const CircularProgressIndicator(color: AppColors.accent),
      );
    }
    final groups = groupByType(items, provider.types);
    return RefreshIndicator(
      color: AppColors.accent,
      onRefresh: provider.loadUpdated,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
        children: [
          if (provider.updatedError != null)
            Row(children: [
              Expanded(child: Text(provider.updatedError!, style: AppTypography.body(13, color: AppColors.ink(0.8)))),
              TextButton(onPressed: provider.loadUpdated, child: const Text('Retry')),
            ]),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Center(
                child: Text("Nothing new. You're caught up on everything.",
                    style: AppTypography.body(14, color: AppColors.ink(0.55))),
              ),
            )
          else ...[
            Text('${items.length} with new chapters', style: AppTypography.body(13, color: AppColors.ink(0.6))),
            for (final g in groups) ...[
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 2),
                child: Text(g.label, style: AppTypography.heading(14)),
              ),
              for (final item in g.items)
                _UpdatedRow(
                  key: ValueKey('updated-${item.id}'),
                  item: item,
                  onTap: () => openMediaDetail(context, item),
                  onCaughtUp: () => _caughtUpFromList(provider, item),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _caughtUpFromList(MediaProvider provider, MediaItem item) async {
    final (_, error) = await provider.caughtUp(item);
    if (error != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  }
}

class _UpdatedRow extends StatefulWidget {
  final MediaItem item;
  final VoidCallback onTap;
  final Future<void> Function() onCaughtUp;
  const _UpdatedRow({super.key, required this.item, required this.onTap, required this.onCaughtUp});

  @override
  State<_UpdatedRow> createState() => _UpdatedRowState();
}

class _UpdatedRowState extends State<_UpdatedRow> {
  bool _busy = false;

  Future<void> _press() async {
    setState(() => _busy = true);
    await widget.onCaughtUp();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final fresh = newCount(item);
    return InkWell(
      onTap: widget.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(displayName(item) ?? 'Untitled',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(15, weight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (fresh != null) '$fresh new',
                      '${item.currentProgress ?? '—'} / ${item.total ?? '—'}',
                    ].join('  ·  '),
                    style: AppTypography.body(12.5, color: AppColors.ink(0.6)),
                  ),
                ],
              ),
            ),
            TextButton(onPressed: _busy ? null : _press, child: const Text('Caught Up')),
          ],
        ),
      ),
    );
  }
}

class _MediaRow extends StatelessWidget {
  final MediaItem item;
  final bool hasProgress;
  final VoidCallback onTap;
  const _MediaRow({required this.item, required this.hasProgress, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final name = displayName(item);
    final muted = AppTypography.body(12.5, color: AppColors.ink(0.6));
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name ?? 'Untitled',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(15, weight: FontWeight.w600, color: AppColors.text.withValues(alpha: item.name == null ? 0.5 : 1))
                        .copyWith(fontStyle: item.name == null ? FontStyle.italic : FontStyle.normal),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (item.status != null) item.status!,
                      if (hasProgress) '${item.currentProgress ?? '—'}/${item.total ?? '—'}',
                    ].join('  ·  '),
                    style: muted,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(ratingText(item.rating), style: AppTypography.body(14, color: AppColors.accent)),
          ],
        ),
      ),
    );
  }
}

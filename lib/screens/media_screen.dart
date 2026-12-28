import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/media.dart';
import '../providers/media_provider.dart';
import '../theme/app_theme.dart';
import '../utils/media_logic.dart';
import '../widgets/atoms.dart';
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
    unawaited(provider.loadReadyCounts());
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
              floatingActionButton: info == null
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
                  Expanded(child: _body(provider, info, cached)),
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
            for (final t in provider.types)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: _typeLabel(t, provider.readyCount(t.type)),
                  selected: t.type == provider.selectedType,
                  onSelected: (_) => _select(provider, t.type),
                ),
              ),
          ],
        ),
      );

  Widget _typeLabel(MediaTypeInfo t, int ready) => ready == 0
      ? Text(t.label)
      : Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(t.label),
            const SizedBox(width: 6),
            Container(
              key: Key('ready-count-${t.type}'),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text(
                '$ready',
                semanticsLabel: '$ready ready to read',
                style: AppTypography.body(11, weight: FontWeight.w600, color: AppColors.bg),
              ),
            ),
          ],
        );

  /// Starts from empty filters, so an earlier search can't hide a ready story.
  void _toggleReady(MediaProvider provider, bool showing) {
    provider.setFilters(showing
        ? const MediaFilters.empty()
        : const MediaFilters(options: {'status': {'Ready'}}));
    _syncSearch(provider);
  }

  Widget _readyBanner(MediaProvider provider, int ready, bool showing) => Container(
        margin: const EdgeInsets.fromLTRB(18, 10, 18, 0),
        padding: const EdgeInsets.fromLTRB(14, 2, 6, 2),
        decoration: BoxDecoration(
          color: AppColors.accent100,
          borderRadius: BorderRadius.circular(AppRadius.field),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                ready == 0 ? 'No stories are ready to read' : readyMessage(ready),
                style: AppTypography.body(13.5, weight: FontWeight.w600, color: AppColors.accent800),
              ),
            ),
            TextButton(
              onPressed: () => _toggleReady(provider, showing),
              child: Text(showing ? 'Show all' : 'Show'),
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
    final ready = provider.readyCount(type);
    final statusFilter = filters.options['status'] ?? const <String>{};
    final showingReady = statusFilter.length == 1 && statusFilter.contains('Ready');

    return Column(
      children: [
        if (ready > 0 || showingReady) _readyBanner(provider, ready, showingReady),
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
            onRefresh: () {
              unawaited(provider.loadReadyCounts());
              return provider.selectType(type, force: true);
            },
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
                      readyChapters: info.readyChapters,
                      onTap: () => openMediaDetail(context, items[i]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _MediaRow extends StatelessWidget {
  final MediaItem item;
  final bool hasProgress;
  final int? readyChapters;
  final VoidCallback onTap;
  const _MediaRow({required this.item, required this.hasProgress, this.readyChapters, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final name = displayName(item);
    final muted = AppTypography.body(12.5, color: AppColors.ink(0.6));
    final waiting = waitingProgress(item, readyChapters);
    final ready = item.status == 'Ready';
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
                  Row(
                    children: [
                      if (ready) ...[const OutlineTag('READY'), const SizedBox(width: 8)],
                      Flexible(
                        child: Text(
                          [
                            if (item.status != null && !ready) item.status!,
                            if (hasProgress && waiting == null) '${item.currentProgress ?? '—'}/${item.total ?? '—'}',
                          ].join('  ·  '),
                          style: muted,
                        ),
                      ),
                      if (waiting != null) ...[
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 72,
                          child: LinearProgressIndicator(
                            value: waiting.fraction,
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(3),
                            color: AppColors.accent,
                            backgroundColor: AppColors.neutral300,
                            semanticsLabel: 'Chapters until ready',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(waiting.text, style: muted),
                      ],
                    ],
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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/media.dart';
import '../providers/media_provider.dart';
import '../theme/app_theme.dart';
import '../utils/media_logic.dart';
import '../widgets/atoms.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/media_progress_control.dart';
import '../widgets/media_rating_stars.dart';
import '../widgets/slide_route.dart';
import 'media_edit_screen.dart';

/// Keys shown in the top block instead of the field list.
const _topKeys = {'status', 'rating', 'currentProgress'};

class MediaDetailScreen extends StatefulWidget {
  final MediaItem item;
  final String? notice;

  /// False when [item] is only a stub built from a parent's child row; Edit
  /// and Delete stay disabled until a fetch has loaded the full item.
  final bool complete;
  const MediaDetailScreen({super.key, required this.item, this.notice, this.complete = true});

  @override
  State<MediaDetailScreen> createState() => _MediaDetailScreenState();
}

class _MediaDetailScreenState extends State<MediaDetailScreen> {
  late MediaItem _item = widget.item;
  late bool _complete = widget.complete;
  // A load of an incomplete item was dropped while an edit was in flight.
  bool _reloadAfterEdit = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh();
    });
  }

  void _snack(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  /// [next] with the children we already hold when it has none (the
  /// cached list and PATCH responses don't carry them).
  MediaItem _merge(MediaItem next) {
    final kids = _item.raw['children'];
    if (next.raw['children'] == null && kids != null) {
      return MediaItem.fromJson({...next.raw, 'children': kids});
    }
    return next;
  }

  Future<void> _refresh() async {
    final provider = context.read<MediaProvider>();
    final gen = provider.editGeneration;
    final (item, error) = await provider.fetchItem(_item.id);
    if (!mounted) return;
    // An edit started or finished meanwhile: this GET may predate it.
    if (provider.editGeneration != gen) {
      if (!_complete) {
        if (provider.busy) {
          _reloadAfterEdit = true; // _quick reloads once its edit ends
        } else {
          _refresh();
        }
      }
      return;
    }
    if (item != null) {
      setState(() {
        _item = _merge(item);
        _complete = true;
      });
    } else if (error != null) {
      _snack(
        error,
        action: _complete ? null : SnackBarAction(label: 'Retry', onPressed: _refresh),
      );
    }
  }

  /// Shows [patch] at once, then restores the patched keys if refused.
  Future<void> _quick(Map<String, dynamic> patch) async {
    final before = _item;
    setState(() => _item = MediaItem.fromJson({...before.raw, ...patch}));
    final (updated, error) = await context.read<MediaProvider>().quickPatch(before, patch);
    if (!mounted) return;
    setState(() {
      if (updated != null) {
        _item = _merge(updated);
      } else {
        final raw = {..._item.raw};
        for (final k in patch.keys) {
          if (before.raw.containsKey(k)) {
            raw[k] = before.raw[k];
          } else {
            raw.remove(k);
          }
        }
        _item = MediaItem.fromJson(raw);
      }
    });
    if (error != null) _snack(error);
    if (_reloadAfterEdit && !_complete) {
      _reloadAfterEdit = false;
      _refresh();
    }
  }

  Future<void> _caughtUp() async {
    final (updated, error) = await context.read<MediaProvider>().caughtUp(_item);
    if (!mounted) return;
    if (updated != null) setState(() => _item = _merge(updated));
    if (error != null) _snack(error);
  }

  Future<void> _pickStatus(MediaTypeInfo info) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.bg,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final s in info.statuses)
              ListTile(
                title: Text(s),
                trailing: s == _item.status ? const Icon(Icons.check, color: AppColors.accent) : null,
                onTap: () => Navigator.pop(ctx, s),
              ),
          ],
        ),
      ),
    );
    if (chosen != null && chosen != _item.status && mounted) _quick({'status': chosen});
  }

  Future<void> _edit(MediaTypeInfo info) async {
    final result = await Navigator.of(context).push(slideRoute(MediaEditScreen(item: _item, info: info)));
    if (result is MediaItem && mounted) setState(() => _item = _merge(result));
  }

  Future<void> _delete(MediaTypeInfo info) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete',
      message: deleteConfirmText(_item, info.childKind),
    );
    if (!confirmed || !mounted) return;
    final (deleted, error) = await context.read<MediaProvider>().delete(_item);
    if (!mounted) return;
    if (deleted) {
      Navigator.of(context).pop();
    } else if (error != null) {
      _snack(error);
    }
  }

  Future<void> _openChild(MediaChild child) async {
    final provider = context.read<MediaProvider>();
    final cached = provider.itemsByType[_item.mediaType]?.where((i) => i.id == child.id).firstOrNull;
    final item = cached ??
        MediaItem.fromJson({
          'id': child.id,
          'mediaType': _item.mediaType,
          'parentId': _item.id,
          'name': child.name,
          'status': child.status,
          'total': child.total,
          'currentProgress': child.currentProgress,
        });
    await Navigator.of(context).push(slideRoute(MediaDetailScreen(item: item, complete: cached != null)));
    // The child may have been edited or deleted; the parent's copy is stale.
    if (mounted) _refresh();
  }

  Future<void> _openLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MediaProvider>();
    final info = provider.typeInfo(_item.mediaType);
    final busy = provider.busy;
    // Not displayName: the link and ISBN already have their own rows below.
    final name = (_item.name ?? '').isEmpty ? null : _item.name;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(info?.label ?? 'Media'),
        actions: [
          if (info != null) ...[
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: busy || !_complete ? null : () => _edit(info),
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: busy || !_complete ? null : () => _delete(info),
            ),
          ],
        ],
      ),
      body: info == null
          ? const Center(child: Text('Unknown media type'))
          : ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Text(
                  name ?? 'Untitled',
                  style: AppTypography.heading(22, color: name == null ? AppColors.ink(0.45) : AppColors.text),
                ),
                if (widget.notice != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.accent100,
                      borderRadius: BorderRadius.circular(AppRadius.field),
                    ),
                    child: Text(widget.notice!, style: AppTypography.body(13, color: AppColors.ink(0.75))),
                  ),
                ],
                const SizedBox(height: 14),
                _top(info, busy),
                const SizedBox(height: 18),
                const ThickDivider(),
                for (final f in [...info.fields, ...info.readOnly])
                  if (!_topKeys.contains(f.key)) _fieldRow(f),
                if (info.childKind != null && _item.parentId == null) _children(info, busy),
              ],
            ),
    );
  }

  Widget _top(MediaTypeInfo info, bool busy) {
    final hasField = {for (final f in info.fields) f.key};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasField.contains('status'))
          Semantics(
            button: true,
            label: 'Status: ${_item.status ?? 'none'}',
            child: ActionChip(
              label: Text(_item.status ?? 'No status'),
              avatar: const Icon(Icons.arrow_drop_down, size: 20),
              onPressed: busy ? null : () => _pickStatus(info),
            ),
          ),
        if (hasField.contains('rating')) ...[
          const SizedBox(height: 10),
          MediaRatingStars(
            value: _item.rating,
            wholeStarsOnly: info.wholeStarsOnly,
            enabled: !busy,
            onChanged: (r) => _quick({'rating': r}),
          ),
        ],
        if (info.hasProgress) ...[
          const SizedBox(height: 10),
          MediaProgressControl(
            value: _item.currentProgress,
            total: _item.total,
            enabled: !busy,
            onChanged: (n) => _quick({'currentProgress': n}),
          ),
        ],
        if (info.hasCaughtUp) ...[
          const SizedBox(height: 10),
          OutlinedButton(onPressed: busy ? null : _caughtUp, child: const Text('Caught up')),
        ],
      ],
    );
  }

  Widget _fieldRow(MediaFieldInfo f) {
    final v = _item[f.key];
    final empty = v == null || v == '' || (v is List && v.isEmpty);
    Widget value;
    if (empty) {
      value = Text('—', style: AppTypography.body(14, color: AppColors.ink(0.45)));
    } else if (f.input == 'labels') {
      value = Wrap(spacing: 6, runSpacing: 6, children: [for (final l in _item.labels(f.key)) Chip(label: Text(l))]);
    } else if (f.input == 'url' && v is String) {
      final isWeb = v.startsWith('http://') || v.startsWith('https://');
      value = isWeb
          ? InkWell(
              onTap: () => _openLink(v),
              child: Text(v,
                  style: AppTypography.body(14, color: AppColors.accent).copyWith(decoration: TextDecoration.underline)),
            )
          : Text(v, style: AppTypography.body(14));
    } else if (v is bool) {
      value = Text(v ? 'Yes' : 'No', style: AppTypography.body(14));
    } else {
      value = Text('$v', style: AppTypography.body(14));
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(f.label, style: AppTypography.body(12, weight: FontWeight.w600, color: AppColors.ink(0.6))),
          const SizedBox(height: 4),
          value,
        ],
      ),
    );
  }

  Widget _children(MediaTypeInfo info, bool busy) {
    final kids = _item.children;
    final kind = info.childKind!;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionKicker('${kind}s${kids == null ? '' : ' (${kids.length})'}'),
          const SizedBox(height: 6),
          if (kids != null && kids.isEmpty)
            Text('None', style: AppTypography.body(14, color: AppColors.ink(0.45))),
          for (final c in kids ?? const <MediaChild>[])
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(c.name ?? 'Untitled'),
              subtitle: Text(c.status ?? '—'),
              trailing: Text(c.total == null ? '${c.currentProgress ?? 0}' : '${c.currentProgress ?? 0}/${c.total}'),
              onTap: () => _openChild(c),
            ),
        ],
      ),
    );
  }
}

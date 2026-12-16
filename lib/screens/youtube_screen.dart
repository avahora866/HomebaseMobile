import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/youtube.dart';
import '../providers/youtube_provider.dart';
import '../theme/app_theme.dart';
import '../utils/youtube_logic.dart';
import '../widgets/slide_route.dart';
import 'youtube_playlist_screen.dart';
import 'youtube_widgets.dart';

/// Your playlists, Watch Later first, with search and the Zettle Area/Topic filters.
class YouTubeScreen extends StatefulWidget {
  const YouTubeScreen({super.key});

  @override
  State<YouTubeScreen> createState() => _YouTubeScreenState();
}

class _YouTubeScreenState extends State<YouTubeScreen> {
  final _search = TextEditingController();
  String? _area;
  String? _topic;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<YouTubeProvider>();
      if (provider.playlists == null) provider.loadPlaylists();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _choose(String title, List<String> options, String? current, ValueChanged<String?> onPick) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.bg,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 8), child: Text(title, style: AppTypography.heading(16))),
            for (final o in ['', ...options])
              ListTile(
                title: Text(o.isEmpty ? 'Any' : o),
                trailing: (o.isEmpty ? current == null : current == o) ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.of(context).pop(o),
              ),
          ],
        ),
      ),
    );
    if (picked != null) onPick(picked.isEmpty ? null : picked);
  }

  void _open(YouTubePlaylist p) {
    context.read<YouTubeProvider>().openPlaylist(p.id);
    Navigator.of(context).push(slideRoute(YouTubePlaylistScreen(playlistId: p.id, title: p.displayTitle)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Consumer<YouTubeProvider>(builder: (context, provider, _) {
          final all = provider.playlists ?? const <YouTubePlaylist>[];
          final areas = areasOf(all);
          final topics = topicsOf(all, _area);
          final shown = filterPlaylists(all, search: _search.text, area: _area, topic: _topic);
          final notice = all.map((p) => p.notice).firstWhere((n) => n != null, orElse: () => null);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const YouTubeHeader(title: 'YouTube'),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search playlists…',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    filled: true,
                    fillColor: AppColors.surface,
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.field), borderSide: BorderSide.none),
                  ),
                ),
              ),
              if (areas.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
                  child: Row(children: [
                    TextButton(
                      onPressed: () => _choose('Area', areas, _area, (v) => setState(() {
                        _area = v;
                        if (_topic != null && !topicsOf(all, v).contains(_topic)) _topic = null;
                      })),
                      child: Text('Area: ${_area ?? 'Any'}'),
                    ),
                    TextButton(
                      onPressed: _area == null
                          ? null
                          : () => _choose('Topic', topics, _topic, (v) => setState(() => _topic = v)),
                      child: Text('Topic: ${_topic ?? 'Any'}'),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => setState(() {
                        _area = null;
                        _topic = null;
                        _search.clear();
                      }),
                      child: const Text('Clear'),
                    ),
                  ]),
                ),
              if (provider.playlistsError != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                  child: Row(children: [
                    Expanded(child: Text(provider.playlistsError!, style: AppTypography.body(13, color: AppColors.ink(0.8)))),
                    TextButton(onPressed: () => provider.loadPlaylists(refresh: true), child: const Text('Retry')),
                  ]),
                ),
              if (notice != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                  child: Text(notice, style: AppTypography.body(13, color: AppColors.ink(0.7))),
                ),
              Expanded(
                child: provider.playlists == null
                    ? Center(
                        child: provider.playlistsLoading
                            ? const CircularProgressIndicator(color: AppColors.accent)
                            : const SizedBox.shrink(),
                      )
                    : RefreshIndicator(
                        color: AppColors.accent,
                        onRefresh: () => provider.loadPlaylists(refresh: true),
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(18, 4, 18, 40),
                          children: [
                            if (shown.isEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 40),
                                child: Center(child: Text('Nothing matches.', style: AppTypography.body(14, color: AppColors.ink(0.55)))),
                              ),
                            for (final p in shown) _PlaylistRow(playlist: p, onTap: () => _open(p)),
                          ],
                        ),
                      ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  final YouTubePlaylist playlist;
  final VoidCallback onTap;
  const _PlaylistRow({required this.playlist, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = playlist;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
        child: Row(children: [
          YouTubeThumb(
            url: p.thumbnailUrl,
            width: 96,
            placeholder: p.id == watchLaterId ? Icons.watch_later_outlined : Icons.playlist_play_rounded,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.body(15, weight: FontWeight.w600)),
              const SizedBox(height: 3),
              Text(
                [
                  '${p.itemCount} video${p.itemCount == 1 ? '' : 's'}',
                  if (p.area != null) p.area!,
                ].join('  ·  '),
                style: AppTypography.body(12.5, color: AppColors.ink(0.6)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

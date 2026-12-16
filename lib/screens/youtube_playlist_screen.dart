import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/youtube.dart';
import '../providers/youtube_provider.dart';
import '../theme/app_theme.dart';
import '../utils/youtube_logic.dart';
import '../widgets/slide_route.dart';
import 'youtube_video_screen.dart';
import 'youtube_widgets.dart';

const _lengthLabels = {
  VideoLength.any: 'Any length',
  VideoLength.short: 'Short (< 10 min)',
  VideoLength.medium: 'Medium (10–30 min)',
  VideoLength.long: 'Long (> 30 min)',
};
const _sortLabels = {VideoSort.playlist: 'Playlist order', VideoSort.title: 'Title', VideoSort.length: 'Length'};

/// One playlist's videos with search, length filter, sorting and a random pick.
class YouTubePlaylistScreen extends StatefulWidget {
  final String playlistId;
  final String title;
  const YouTubePlaylistScreen({super.key, required this.playlistId, required this.title});

  @override
  State<YouTubePlaylistScreen> createState() => _YouTubePlaylistScreenState();
}

class _YouTubePlaylistScreenState extends State<YouTubePlaylistScreen> {
  final _search = TextEditingController();
  VideoLength _length = VideoLength.any;
  VideoSort _sort = VideoSort.playlist;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _showVideo(YouTubeVideo v) => Navigator.of(context).push(slideRoute(YouTubeVideoScreen(video: v)));

  YouTubeVideo? _pick(List<YouTubeVideo> shown) => shown.isEmpty ? null : (shown.toList()..shuffle()).first;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Consumer<YouTubeProvider>(builder: (context, provider, _) {
          final loaded = provider.videosById[widget.playlistId];
          final all = loaded?.videos ?? const <YouTubeVideo>[];
          final shown = sortVideos(filterVideos(all, search: _search.text, length: _length), _sort);
          final current = provider.selectedId == widget.playlistId;
          return Column(children: [
            YouTubeHeader(title: widget.title, actions: [
              IconButton(
                tooltip: 'Random pick',
                onPressed: shown.isEmpty ? null : () => _showVideo(_pick(shown)!),
                icon: const Icon(Icons.casino_outlined),
              ),
              IconButton(
                tooltip: 'Open random',
                onPressed: shown.isEmpty ? null : () => openVideoUrl(context, _pick(shown)!.url),
                icon: const Icon(Icons.open_in_new_rounded),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search title or channel…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  filled: true,
                  fillColor: AppColors.surface,
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.field), borderSide: BorderSide.none),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 8, 0),
              child: Row(children: [
                Expanded(
                  child: Text(
                    '${shown.length} of ${all.length}${(loaded?.missing ?? 0) > 0 ? '  ·  ${loaded!.missing} unavailable' : ''}',
                    style: AppTypography.body(13, color: AppColors.ink(0.6)),
                  ),
                ),
                PopupMenuButton<VideoLength>(
                  tooltip: 'Length',
                  initialValue: _length,
                  onSelected: (v) => setState(() => _length = v),
                  itemBuilder: (_) => [for (final e in _lengthLabels.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    child: Text(_lengthLabels[_length]!, style: AppTypography.body(13, color: AppColors.accent)),
                  ),
                ),
                PopupMenuButton<VideoSort>(
                  tooltip: 'Sort',
                  icon: const Icon(Icons.sort_rounded),
                  initialValue: _sort,
                  onSelected: (v) => setState(() => _sort = v),
                  itemBuilder: (_) => [for (final e in _sortLabels.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
                ),
              ]),
            ),
            if (current && provider.videosError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                child: Row(children: [
                  Expanded(child: Text(provider.videosError!, style: AppTypography.body(13, color: AppColors.ink(0.8)))),
                  TextButton(
                    onPressed: () => provider.openPlaylist(widget.playlistId, refresh: true),
                    child: const Text('Retry'),
                  ),
                ]),
              ),
            Expanded(
              child: loaded == null
                  ? Center(
                      child: current && provider.videosLoading
                          ? const CircularProgressIndicator(color: AppColors.accent)
                          : const SizedBox.shrink(),
                    )
                  : RefreshIndicator(
                      color: AppColors.accent,
                      onRefresh: () => provider.openPlaylist(widget.playlistId, refresh: true),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 40),
                        children: [
                          if (shown.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 40),
                              child: Center(
                                child: Text(all.isEmpty ? 'No videos in this list.' : 'Nothing matches.',
                                    style: AppTypography.body(14, color: AppColors.ink(0.55))),
                              ),
                            ),
                          for (final v in shown) _VideoRow(video: v, onTap: () => _showVideo(v)),
                        ],
                      ),
                    ),
            ),
          ]);
        }),
      ),
    );
  }
}

class _VideoRow extends StatelessWidget {
  final YouTubeVideo video;
  final VoidCallback onTap;
  const _VideoRow({required this.video, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
          child: Row(children: [
            YouTubeThumb(url: video.thumbnailUrl, width: 112),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(video.title.isEmpty ? 'Untitled video' : video.title,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.body(14.5, weight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(
                  [if (video.channelTitle.isNotEmpty) video.channelTitle, formatDuration(video.durationSeconds)].join('  ·  '),
                  style: AppTypography.body(12.5, color: AppColors.ink(0.6)),
                ),
              ]),
            ),
          ]),
        ),
      );
}

import 'package:flutter/material.dart';

import '../models/youtube.dart';
import '../theme/app_theme.dart';
import '../utils/youtube_logic.dart';
import 'youtube_widgets.dart';

/// A video's details with a button to open it in YouTube.
class YouTubeVideoScreen extends StatelessWidget {
  final YouTubeVideo video;
  const YouTubeVideoScreen({super.key, required this.video});

  @override
  Widget build(BuildContext context) {
    final published = video.publishedAt == null ? null : DateTime.tryParse(video.publishedAt!)?.toLocal();
    final label = AppTypography.body(12.5, color: AppColors.ink(0.6));
    final value = AppTypography.body(14);
    Widget row(String l, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [SizedBox(width: 90, child: Text(l, style: label)), Expanded(child: Text(v, style: value))]),
        );
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(children: [
          const YouTubeHeader(title: 'Video'),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(18, 16, 18, 40), children: [
              if (video.thumbnailUrl != null) YouTubeThumb(url: video.thumbnailUrl, width: double.infinity),
              const SizedBox(height: 14),
              Text(video.title.isEmpty ? 'Untitled video' : video.title, style: AppTypography.heading(19)),
              const SizedBox(height: 12),
              row('Channel', video.channelTitle.isEmpty ? '—' : video.channelTitle),
              row('Length', formatDuration(video.durationSeconds)),
              row('Views', formatCount(video.viewCount)),
              row('Likes', formatCount(video.likeCount)),
              row('Published', published == null ? '—' : '${published.day}/${published.month}/${published.year}'),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => openVideoUrl(context, video.url),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('Open on YouTube'),
              ),
              if (video.description.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(video.description, style: AppTypography.body(14, color: AppColors.ink(0.85))),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

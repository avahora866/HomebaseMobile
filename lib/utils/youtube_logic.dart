import '../models/youtube.dart';

enum VideoLength { any, short, medium, long }

enum VideoSort { playlist, title, length }

int _byName(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());

/// Zettle areas, A–Z, each once.
List<String> areasOf(List<YouTubePlaylist> playlists) =>
    {for (final p in playlists) if (p.area != null) p.area!}.toList()..sort(_byName);

/// Zettle topics, A–Z, limited to [area] when one is chosen.
List<String> topicsOf(List<YouTubePlaylist> playlists, String? area) => {
      for (final p in playlists)
        if (p.topic != null && (area == null || p.area == area)) p.topic!,
    }.toList()
      ..sort(_byName);

/// Search on the display title; choosing an area or topic hides playlists that aren't Zettle ones.
List<YouTubePlaylist> filterPlaylists(List<YouTubePlaylist> playlists, {String search = '', String? area, String? topic}) {
  final q = search.trim().toLowerCase();
  return [
    for (final p in playlists)
      if ((q.isEmpty || p.displayTitle.toLowerCase().contains(q)) &&
          (area == null || p.area == area) &&
          (topic == null || p.topic == topic))
        p,
  ];
}

bool _matchesLength(int? seconds, VideoLength length) {
  if (length == VideoLength.any) return true;
  if (seconds == null) return false;
  final minutes = seconds / 60;
  return switch (length) {
    VideoLength.short => minutes < 10,
    VideoLength.medium => minutes >= 10 && minutes <= 30,
    VideoLength.long => minutes > 30,
    VideoLength.any => true,
  };
}

/// Search on title or channel, plus the length bucket (<10, 10–30 inclusive, >30 minutes).
List<YouTubeVideo> filterVideos(List<YouTubeVideo> videos, {String search = '', VideoLength length = VideoLength.any}) {
  final q = search.trim().toLowerCase();
  return [
    for (final v in videos)
      if ((q.isEmpty || v.title.toLowerCase().contains(q) || v.channelTitle.toLowerCase().contains(q)) &&
          _matchesLength(v.durationSeconds, length))
        v,
  ];
}

/// A sorted copy: title A–Z, or shortest first with unknown lengths last; [VideoSort.playlist] keeps the order.
List<YouTubeVideo> sortVideos(List<YouTubeVideo> videos, VideoSort sort) {
  final copy = [...videos];
  switch (sort) {
    case VideoSort.title:
      copy.sort((a, b) => _byName(a.title, b.title));
    case VideoSort.length:
      copy.sort((a, b) => (a.durationSeconds ?? 1 << 62).compareTo(b.durationSeconds ?? 1 << 62));
    case VideoSort.playlist:
      break;
  }
  return copy;
}

String formatDuration(int? seconds) {
  if (seconds == null) return '—';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  String pad(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${pad(m)}:${pad(s)}' : '$m:${pad(s)}';
}

String formatCount(int? n) {
  if (n == null) return '—';
  String short(double v) => v.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
  if (n >= 1000000) return '${short(n / 1000000)}M';
  if (n >= 1000) return '${short(n / 1000)}K';
  return '$n';
}

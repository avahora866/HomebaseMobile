/// Watch Later's playlist id.
const watchLaterId = 'watch-later';

/// A playlist as Homebase serves it; [area]/[topic] are set only for `Zettle-<area>-<topic>` titles.
class YouTubePlaylist {
  final String id;
  final String title;
  final String description;
  final String? thumbnailUrl;
  final int itemCount;
  final String? area;
  final String? topic;
  final String displayTitle;

  /// Set on Watch Later when the YouTube settings are missing on the server.
  final String? notice;

  const YouTubePlaylist({
    required this.id,
    required this.title,
    required this.description,
    required this.thumbnailUrl,
    required this.itemCount,
    required this.area,
    required this.topic,
    required this.displayTitle,
    this.notice,
  });

  factory YouTubePlaylist.fromJson(Map<String, dynamic> json) => YouTubePlaylist(
        id: json['id'] as String,
        title: (json['title'] as String?) ?? '',
        description: (json['description'] as String?) ?? '',
        thumbnailUrl: json['thumbnailUrl'] as String?,
        itemCount: (json['itemCount'] as num?)?.toInt() ?? 0,
        area: json['area'] as String?,
        topic: json['topic'] as String?,
        displayTitle: (json['displayTitle'] as String?) ?? (json['title'] as String?) ?? '',
        notice: json['notice'] as String?,
      );
}

class YouTubeVideo {
  final String id;
  final String title;
  final String channelTitle;
  final String description;
  final String? thumbnailUrl;
  final int? durationSeconds;
  final String? publishedAt;
  final int? viewCount;
  final int? likeCount;
  final String url;

  const YouTubeVideo({
    required this.id,
    required this.title,
    required this.channelTitle,
    required this.description,
    required this.thumbnailUrl,
    required this.durationSeconds,
    required this.publishedAt,
    required this.viewCount,
    required this.likeCount,
    required this.url,
  });

  factory YouTubeVideo.fromJson(Map<String, dynamic> json) => YouTubeVideo(
        id: json['id'] as String,
        title: (json['title'] as String?) ?? '',
        channelTitle: (json['channelTitle'] as String?) ?? '',
        description: (json['description'] as String?) ?? '',
        thumbnailUrl: json['thumbnailUrl'] as String?,
        durationSeconds: (json['durationSeconds'] as num?)?.toInt(),
        publishedAt: json['publishedAt'] as String?,
        viewCount: (json['viewCount'] as num?)?.toInt(),
        likeCount: (json['likeCount'] as num?)?.toInt(),
        url: (json['url'] as String?) ?? 'https://www.youtube.com/watch?v=${json['id']}',
      );
}

/// A playlist's videos in playlist order; [missing] counts videos YouTube no longer returns.
class PlaylistVideos {
  final List<YouTubeVideo> videos;
  final int missing;

  const PlaylistVideos(this.videos, this.missing);

  factory PlaylistVideos.fromJson(Map<String, dynamic> json) => PlaylistVideos(
        [
          for (final e in (json['videos'] as List?) ?? const [])
            YouTubeVideo.fromJson(Map<String, dynamic>.from(e as Map)),
        ],
        (json['missing'] as num?)?.toInt() ?? 0,
      );
}

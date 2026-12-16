import 'package:flutter_test/flutter_test.dart';
import 'package:homebase_mobile/models/youtube.dart';
import 'package:homebase_mobile/utils/youtube_logic.dart';

YouTubePlaylist pl(String id, String displayTitle, {String? area, String? topic}) => YouTubePlaylist(
      id: id,
      title: displayTitle,
      description: '',
      thumbnailUrl: null,
      itemCount: 1,
      area: area,
      topic: topic,
      displayTitle: displayTitle,
    );

YouTubeVideo vid(String id, String title, int? seconds, {String channel = 'Chan'}) => YouTubeVideo.fromJson({
      'id': id,
      'title': title,
      'channelTitle': channel,
      'description': '',
      'durationSeconds': seconds,
      'url': 'https://www.youtube.com/watch?v=$id',
    });

void main() {
  final playlists = [
    pl('watch-later', 'Watch Later'),
    pl('1', 'Habits', area: 'Inner Growth', topic: 'Habits'),
    pl('2', 'Stocks', area: 'Money', topic: 'Stocks'),
    pl('3', 'Budget', area: 'Money', topic: 'Budget'),
    pl('4', 'Cooking'),
  ];

  group('playlists', () {
    test('areas A–Z once, topics limited to the area', () {
      expect(areasOf(playlists), ['Inner Growth', 'Money']);
      expect(topicsOf(playlists, 'Money'), ['Budget', 'Stocks']);
      expect(topicsOf(playlists, null), ['Budget', 'Habits', 'Stocks']);
    });
    test('search on display title; area hides non-Zettle; topic narrows', () {
      ids(List<YouTubePlaylist> l) => l.map((p) => p.id).toList();
      expect(ids(filterPlaylists(playlists, search: 'COOK')), ['4']);
      expect(ids(filterPlaylists(playlists, area: 'Money')), ['2', '3']);
      expect(ids(filterPlaylists(playlists, area: 'Money', topic: 'Stocks')), ['2']);
    });
  });

  group('videos', () {
    final videos = [
      vid('a', 'Zeta', 599),
      vid('b', 'alpha', 600),
      vid('c', 'Mid', 1800, channel: 'Cooks'),
      vid('d', 'Long', 1801),
      vid('e', 'Live', null),
    ];
    ids(List<YouTubeVideo> l) => l.map((v) => v.id).toList();

    test('length buckets; unknown only matches any', () {
      expect(ids(filterVideos(videos, length: VideoLength.short)), ['a']);
      expect(ids(filterVideos(videos, length: VideoLength.medium)), ['b', 'c']);
      expect(ids(filterVideos(videos, length: VideoLength.long)), ['d']);
      expect(filterVideos(videos), hasLength(5));
    });
    test('search on title or channel', () {
      expect(ids(filterVideos(videos, search: 'cook')), ['c']);
      expect(ids(filterVideos(videos, search: 'ALP')), ['b']);
    });
    test('sorting returns a copy', () {
      expect(ids(sortVideos(videos, VideoSort.title)), ['b', 'e', 'd', 'c', 'a']);
      expect(ids(sortVideos(videos, VideoSort.length)), ['a', 'b', 'c', 'd', 'e']);
      expect(ids(sortVideos(videos, VideoSort.playlist)), ['a', 'b', 'c', 'd', 'e']);
      expect(videos.first.id, 'a');
    });
  });

  test('formatting', () {
    expect(formatDuration(3723), '1:02:03');
    expect(formatDuration(65), '1:05');
    expect(formatDuration(null), '—');
    expect(formatCount(999), '999');
    expect(formatCount(1200), '1.2K');
    expect(formatCount(3400000), '3.4M');
    expect(formatCount(null), '—');
  });

  test('models read Homebase JSON, missing fields included', () {
    final p = YouTubePlaylist.fromJson({'id': 'watch-later', 'title': 'Watch Later', 'itemCount': 2, 'displayTitle': 'Watch Later'});
    expect(p.description, '');
    expect(p.area, isNull);
    final v = YouTubeVideo.fromJson({'id': 'x', 'url': 'u', 'viewCount': 5});
    expect(v.title, '');
    expect(v.viewCount, 5);
    expect(v.durationSeconds, isNull);
    final pv = PlaylistVideos.fromJson({'videos': [{'id': 'x', 'url': 'u'}], 'missing': 1});
    expect(pv.videos.single.id, 'x');
    expect(pv.missing, 1);
  });
}

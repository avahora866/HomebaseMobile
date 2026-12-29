import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:homebase_mobile/providers/youtube_provider.dart';
import 'package:homebase_mobile/services/api_service.dart';

class _Call {
  final String endpoint;
  final reply = Completer<Map<String, dynamic>>();
  _Call(this.endpoint);
}

class _FakeApi implements ApiService {
  final calls = <_Call>[];
  @override
  Future<Map<String, dynamic>> get(String endpoint) {
    final c = _Call(endpoint);
    calls.add(c);
    return c.reply.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _ok(_Call c, Object data) => c.reply.complete({'success': true, 'data': data});
void _refuse(_Call c, String message) =>
    c.reply.complete({'success': false, 'error': {'detail': message}, 'status': 503});

Map<String, dynamic> playlist(String id) => {'id': id, 'title': id, 'itemCount': 1, 'displayTitle': id};
Map<String, dynamic> videos(String id) => {
      'videos': [
        {'id': id, 'url': 'u'}
      ],
      'missing': 0
    };

void main() {
  test('loads playlists; refresh asks with refresh=true', () async {
    final api = _FakeApi();
    final p = YouTubeProvider(api: api);
    final first = p.loadPlaylists();
    expect(p.playlistsLoading, isTrue);
    _ok(api.calls.single, [playlist('watch-later')]);
    await first;
    expect(p.playlists!.single.id, 'watch-later');
    final again = p.loadPlaylists(refresh: true);
    expect(api.calls.last.endpoint, '/youtube/playlists?refresh=true');
    _ok(api.calls.last, [playlist('watch-later'), playlist('P1')]);
    await again;
    expect(p.playlists, hasLength(2));
    expect(p.playlistsLoading, isFalse);
  });

  test('a failed refresh keeps the old list and shows why', () async {
    final api = _FakeApi();
    final p = YouTubeProvider(api: api);
    final first = p.loadPlaylists();
    _ok(api.calls.single, [playlist('watch-later')]);
    await first;
    final again = p.loadPlaylists(refresh: true);
    _refuse(api.calls.last, 'Set APP_YOUTUBE_API_KEY');
    await again;
    expect(p.playlists!.single.id, 'watch-later');
    expect(p.playlistsError, 'Set APP_YOUTUBE_API_KEY');
  });

  test('a slow playlist finishing after the next one opened neither overwrites nor reselects', () async {
    final api = _FakeApi();
    final p = YouTubeProvider(api: api);
    final a = p.openPlaylist('a');
    final b = p.openPlaylist('b');
    expect(api.calls.map((c) => c.endpoint), ['/youtube/playlists/a/videos', '/youtube/playlists/b/videos']);
    _ok(api.calls[1], videos('vb'));
    await b;
    _ok(api.calls[0], videos('va'));
    await a;
    expect(p.selectedId, 'b');
    expect(p.videosLoading, isFalse);
    expect(p.videosById.containsKey('a'), isFalse);
    expect(p.videosById['b']!.videos.single.id, 'vb');
  });

  test('a cached playlist is not asked for again unless refreshing', () async {
    final api = _FakeApi();
    final p = YouTubeProvider(api: api);
    final first = p.openPlaylist('x');
    _ok(api.calls.single, videos('v'));
    await first;
    await p.openPlaylist('x');
    expect(api.calls, hasLength(1));
    final again = p.openPlaylist('x', refresh: true);
    expect(api.calls.last.endpoint, '/youtube/playlists/x/videos?refresh=true');
    _ok(api.calls.last, videos('v2'));
    await again;
    expect(p.videosById['x']!.videos.single.id, 'v2');
  });

  test('a failed playlist shows its error', () async {
    final api = _FakeApi();
    final p = YouTubeProvider(api: api);
    final f = p.openPlaylist('watch-later');
    _refuse(api.calls.single, 'Set APP_YOUTUBE_API_KEY and APP_YOUTUBE_CHANNEL_ID on Render');
    await f;
    expect(p.videosError, contains('APP_YOUTUBE_API_KEY'));
    expect(p.videosLoading, isFalse);
  });

  test('a playlist id is escaped in the path', () async {
    final api = _FakeApi();
    final p = YouTubeProvider(api: api);
    unawaited(p.openPlaylist('a b/c'));
    expect(api.calls.single.endpoint, '/youtube/playlists/a%20b%2Fc/videos');
  });
}

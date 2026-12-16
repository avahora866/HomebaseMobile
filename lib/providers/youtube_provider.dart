import 'package:flutter/foundation.dart';

import '../models/youtube.dart';
import '../services/api_service.dart';
import '../utils/media_logic.dart' show errorMessage;

/// Playlists and their videos from Homebase's `/youtube` endpoints. Calls never throw: failures come back as
/// [playlistsError] / [videosError]. Only the latest [openPlaylist] may update the screen.
class YouTubeProvider extends ChangeNotifier {
  YouTubeProvider({ApiService? api}) : _api = api ?? ApiService();

  final ApiService _api;

  /// Null until first loaded.
  List<YouTubePlaylist>? playlists;
  bool playlistsLoading = false;
  String? playlistsError;

  final Map<String, PlaylistVideos> videosById = {};
  bool videosLoading = false;
  String? videosError;
  String? selectedId;

  int _playlistsRequest = 0;
  int _videosRequest = 0;
  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// A failure keeps the list already shown.
  Future<void> loadPlaylists({bool refresh = false}) async {
    final seq = ++_playlistsRequest;
    playlistsLoading = true;
    _notify();
    try {
      final response = await _api.get('/youtube/playlists${refresh ? '?refresh=true' : ''}');
      if (seq != _playlistsRequest) return;
      final failure = errorMessage(response);
      if (failure != null) {
        playlistsError = failure;
      } else {
        playlists = [
          for (final e in response['data'] as List) YouTubePlaylist.fromJson(Map<String, dynamic>.from(e as Map)),
        ];
        playlistsError = null;
      }
    } catch (e) {
      if (seq == _playlistsRequest) playlistsError = errorMessage(e);
    } finally {
      if (seq == _playlistsRequest) {
        playlistsLoading = false;
        _notify();
      }
    }
  }

  /// Opens [id], loading its videos unless they're already loaded (or [refresh]).
  Future<void> openPlaylist(String id, {bool refresh = false}) async {
    final seq = ++_videosRequest;
    selectedId = id;
    videosError = null;
    if (!refresh && videosById.containsKey(id)) {
      videosLoading = false;
      _notify();
      return;
    }
    videosLoading = true;
    _notify();
    try {
      final path = '/youtube/playlists/${Uri.encodeComponent(id)}/videos${refresh ? '?refresh=true' : ''}';
      final response = await _api.get(path);
      if (seq != _videosRequest) return;
      final failure = errorMessage(response);
      if (failure != null) {
        videosError = failure;
      } else {
        videosById[id] = PlaylistVideos.fromJson(Map<String, dynamic>.from(response['data'] as Map));
      }
    } catch (e) {
      if (seq == _videosRequest) videosError = errorMessage(e);
    } finally {
      if (seq == _videosRequest) {
        videosLoading = false;
        _notify();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/media.dart';
import '../services/api_service.dart';
import '../utils/media_logic.dart';

/// Owns the media screen's state: the type rules, each type's loaded list
/// (cached until forced), per-type filters/sort, and item edits.
///
/// Calls never throw: failures come back as a message (see [errorMessage]).
/// Edits (`quickPatch`, `caughtUp`, `save`, `delete`) are serialized — while
/// one is in flight [busy] is true and further ones return immediately
/// without a request, so a late response can't overwrite a newer change.
class MediaProvider extends ChangeNotifier {
  MediaProvider({ApiService? api, this.wakingDelay = const Duration(seconds: 5)}) : _api = api ?? ApiService();

  final ApiService _api;
  final Duration wakingDelay;

  List<MediaTypeInfo> types = [];
  String? selectedType;
  final Map<String, List<MediaItem>> itemsByType = {};
  bool loading = false;
  bool waking = false;
  String? error;
  final Map<String, MediaFilters> filtersByType = {};
  final Map<String, String> sortByType = {};

  /// Every type's "Updated" items; null until first loaded.
  List<MediaItem>? updated;
  bool updatedLoading = false;
  String? updatedError;

  /// The Updated list is showing instead of one type.
  bool showUpdated = false;
  int _updatedRequest = 0;

  bool _busy = false;
  bool get busy => _busy;

  bool _disposed = false;
  final Set<Timer> _timers = {};

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    super.dispose();
  }

  int _pending = 0;
  bool _typesLoaded = false;
  final Map<String, int> _latestRequest = {};

  MediaTypeInfo? typeInfo(String type) {
    for (final t in types) {
      if (t.type == type) return t;
    }
    return null;
  }

  @visibleForTesting
  void seedForTest({List<MediaTypeInfo>? types, Map<String, List<MediaItem>>? items, List<MediaItem>? updated}) {
    if (updated != null) this.updated = updated;
    if (types != null) {
      this.types = types;
      _typesLoaded = true;
    }
    if (items != null) itemsByType.addAll(items);
    _notify();
  }

  // ── Loading ─────────────────────────────────────────────────────────

  /// Marks a request in flight; the returned callback ends it. [waking] turns
  /// on if requests are still pending after the waking delay (the server
  /// sleeps when idle) and off when the last one ends.
  void Function() _beginRequest() {
    _pending++;
    loading = true;
    late final Timer timer;
    timer = Timer(wakingDelay, () {
      _timers.remove(timer);
      waking = true;
      _notify();
    });
    _timers.add(timer);
    return () {
      timer.cancel();
      _timers.remove(timer);
      _pending--;
      if (_pending == 0) {
        loading = false;
        waking = false;
      }
    };
  }

  Future<void> loadTypes() async {
    if (_typesLoaded) return;
    final end = _beginRequest();
    _notify();
    try {
      final response = await _api.get('/media/types');
      final failure = errorMessage(response);
      if (failure != null) {
        error = failure;
      } else {
        types = [
          for (final e in response['data'] as List) MediaTypeInfo.fromJson(Map<String, dynamic>.from(e as Map)),
        ];
        _typesLoaded = true;
        error = null;
      }
    } catch (e) {
      error = errorMessage(e);
    }
    end();
    _notify();
  }

  /// Selects [type] and loads its list unless cached; [force] reloads (Retry).
  /// Shows the Updated list and refreshes it.
  void openUpdated() {
    showUpdated = true;
    _notify();
    loadUpdated();
  }

  /// Loads every type's "Updated" items; a failure keeps the old list.
  Future<void> loadUpdated() async {
    final seq = ++_updatedRequest;
    updatedLoading = true;
    _notify();
    try {
      final response = await _api.get('/media/items/updated');
      if (seq != _updatedRequest) return;
      final failure = errorMessage(response);
      if (failure != null) {
        updatedError = failure;
      } else {
        updated = [
          for (final e in response['data'] as List) MediaItem.fromJson(Map<String, dynamic>.from(e as Map)),
        ];
        updatedError = null;
      }
    } catch (e) {
      if (seq == _updatedRequest) updatedError = errorMessage(e);
    } finally {
      if (seq == _updatedRequest) {
        updatedLoading = false;
        _notify();
      }
    }
  }

  /// Keeps the Updated list in step with a saved edit: an item stays only while its status is "Updated".
  void _syncUpdated(MediaItem item) {
    final list = updated;
    if (list == null) return;
    final present = list.any((i) => i.id == item.id);
    if (item.status == 'Updated') {
      updated = present ? [for (final i in list) i.id == item.id ? item : i] : [...list, item];
    } else if (present) {
      updated = [for (final i in list) if (i.id != item.id) i];
    }
  }

  Future<void> selectType(String type, {bool force = false}) async {
    showUpdated = false;
    selectedType = type;
    if (itemsByType.containsKey(type) && !force) {
      error = null;
      _notify();
      return;
    }
    final seq = (_latestRequest[type] ?? 0) + 1;
    _latestRequest[type] = seq;
    final end = _beginRequest();
    error = null;
    _notify();
    try {
      final response = await _api.get('/media/items?type=$type');
      if (_latestRequest[type] == seq) {
        final failure = errorMessage(response);
        if (failure != null) {
          if (selectedType == type) error = failure;
        } else {
          itemsByType[type] = [
            for (final e in response['data'] as List) MediaItem.fromJson(Map<String, dynamic>.from(e as Map)),
          ];
        }
      }
    } catch (e) {
      if (_latestRequest[type] == seq && selectedType == type) error = errorMessage(e);
    }
    end();
    _notify();
  }

  // ── View ────────────────────────────────────────────────────────────

  /// The selected type's top-level items, filtered and sorted.
  List<MediaItem> visibleItems() {
    final type = selectedType;
    final items = type == null ? null : itemsByType[type];
    if (type == null || items == null) return const [];
    final filtered = filterItems(items, filtersByType[type] ?? const MediaFilters.empty());
    final sort = sortByType[type] ?? typeInfo(type)?.sorts.firstOrNull;
    return sort == null ? filtered : sortItems(filtered, sort);
  }

  int topLevelCount() {
    final items = selectedType == null ? null : itemsByType[selectedType];
    return items?.where((i) => i.parentId == null).length ?? 0;
  }

  void setFilters(MediaFilters filters) {
    final type = selectedType;
    if (type == null) return;
    filtersByType[type] = filters;
    _notify();
  }

  void setSort(String sort) {
    final type = selectedType;
    if (type == null) return;
    sortByType[type] = sort;
    _notify();
  }

  // ── Items ───────────────────────────────────────────────────────────

  int _editGen = 0;

  /// Bumped when an edit starts and again when it ends; a GET that spans a
  /// change in this value may be stale.
  int get editGeneration => _editGen;

  /// The item as the server has it (replaces the cached copy if any, unless
  /// an edit started or finished while the request was out - then the
  /// response may predate it and the cache is left alone).
  Future<(MediaItem?, String?)> fetchItem(int id) async {
    final gen = _editGen;
    try {
      final response = await _api.get('/media/items/$id');
      final failure = errorMessage(response);
      if (failure != null) return (null, failure);
      final item = _parse(response['data'], null);
      if (gen == _editGen) {
        _replaceCached(item);
        _notify();
      }
      return (item, null);
    } catch (e) {
      return (null, errorMessage(e));
    }
  }

  /// Applies [patch] to [item] optimistically, PATCHes, and swaps in the
  /// server's version. On failure only the patched keys are restored.
  /// Returns the updated item, or `(null, message)`; `(null, null)` when
  /// skipped because another edit is in flight.
  Future<(MediaItem?, String?)> quickPatch(MediaItem item, Map<String, dynamic> patch) =>
      _edit(item, patch, () => _api.patch('/media/items/${item.id}', patch));

  Future<(MediaItem?, String?)> caughtUp(MediaItem item) =>
      _edit(item, const {}, () => _api.post('/media/items/${item.id}/caught-up', {}));

  /// Like [quickPatch], for the edit form; no request when [patch] is empty
  /// (returns `(item, null)`).
  Future<(MediaItem?, String?)> save(MediaItem item, Map<String, dynamic> patch) async {
    if (patch.isEmpty) return (item, null);
    return quickPatch(item, patch);
  }

  Future<(MediaItem?, String?)> _edit(
    MediaItem item,
    Map<String, dynamic> patch,
    Future<Map<String, dynamic>> Function() call,
  ) async {
    if (_busy) return (null, null);
    _busy = true;
    _editGen++;
    final before = _cached(item) ?? item;
    try {
      if (patch.isNotEmpty) _replaceCached(_withRaw(before, patch));
      _notify();
      final response = await call();
      final failure = errorMessage(response);
      if (failure != null) {
        _rollback(before, patch.keys);
        return (null, failure);
      }
      final updated = _parse(response['data'], before);
      _replaceCached(updated);
      _syncUpdated(updated);
      return (updated, null);
    } catch (e) {
      _rollback(before, patch.keys);
      return (null, errorMessage(e));
    } finally {
      _busy = false;
      _editGen++;
      _notify();
    }
  }

  /// Starts the media update workflow for [type], or every type when null.
  Future<(UpdateRun?, String?)> startUpdateRun(String? type) =>
      _runCall(() => _api.post('/media/update-runs', {'type': type}));

  /// The last media update run, or why it can't be read.
  Future<(UpdateRun?, String?)> latestUpdateRun() => _runCall(() => _api.get('/media/update-runs/latest'));

  Future<(UpdateRun?, String?)> _runCall(Future<Map<String, dynamic>> Function() call) async {
    try {
      final response = await call();
      final failure = errorMessage(response);
      if (failure != null) return (null, failure);
      return (UpdateRun.fromJson(Map<String, dynamic>.from(response['data'] as Map)), null);
    } catch (e) {
      return (null, errorMessage(e));
    }
  }

  /// After a run finishes, quietly reloads the cached lists it covered
  /// ([type] 'ALL' or null means all of them) without changing the selection.
  Future<void> reloadAfterRun(String? type) async {
    unawaited(loadUpdated());
    final targets = [for (final t in itemsByType.keys) if (type == null || type == 'ALL' || type == t) t];
    await Future.wait(targets.map((t) async {
      final seq = (_latestRequest[t] ?? 0) + 1;
      _latestRequest[t] = seq;
      try {
        final response = await _api.get('/media/items?type=$t');
        if (_latestRequest[t] != seq || errorMessage(response) != null) return;
        itemsByType[t] = [
          for (final e in response['data'] as List) MediaItem.fromJson(Map<String, dynamic>.from(e as Map)),
        ];
        _notify();
      } catch (_) {
        // The list keeps its old contents; the user can pull to refresh.
      }
    }));
  }

  /// `(item, null)` on success; the new item is appended if its type's list
  /// is cached.
  Future<(MediaItem?, String?)> create(String type, Map<String, dynamic> body) async {
    try {
      final response = await _api.post('/media/items', {...body, 'mediaType': type});
      final failure = errorMessage(response);
      if (failure != null) return (null, failure);
      final item = _parse(response['data'], null);
      final list = itemsByType[item.mediaType];
      if (list != null) itemsByType[item.mediaType] = [...list, item];
      _notify();
      return (item, null);
    } catch (e) {
      return (null, errorMessage(e));
    }
  }

  /// `(true, null)` once deleted; `(false, message)` on failure;
  /// `(false, null)` when skipped because another edit is in flight.
  Future<(bool, String?)> delete(MediaItem item) async {
    if (_busy) return (false, null);
    _busy = true;
    _notify();
    (bool, String?) result;
    try {
      final response = await _api.delete('/media/items/${item.id}');
      final failure = errorMessage(response);
      if (failure != null) {
        result = (false, failure);
      } else {
        final list = itemsByType[item.mediaType];
        if (list != null) itemsByType[item.mediaType] = [for (final i in list) if (i.id != item.id) i];
        if (updated != null) updated = [for (final i in updated!) if (i.id != item.id) i];
        result = (true, null);
      }
    } catch (e) {
      result = (false, errorMessage(e));
    }
    _busy = false;
    _notify();
    return result;
  }

  // ── Cache helpers ───────────────────────────────────────────────────

  MediaItem? _cached(MediaItem item) {
    final list = itemsByType[item.mediaType];
    if (list == null) return null;
    for (final i in list) {
      if (i.id == item.id) return i;
    }
    return null;
  }

  void _replaceCached(MediaItem item) {
    final list = itemsByType[item.mediaType];
    if (list == null || !list.any((i) => i.id == item.id)) return;
    itemsByType[item.mediaType] = [for (final i in list) i.id == item.id ? item : i];
  }

  MediaItem _withRaw(MediaItem item, Map<String, dynamic> patch) =>
      MediaItem.fromJson({...item.raw, ...patch});

  /// Puts the patched [keys] back to [before]'s values on the cached item,
  /// leaving any other change to it alone.
  void _rollback(MediaItem before, Iterable<String> keys) {
    final current = _cached(before);
    if (current == null) return;
    final raw = {...current.raw};
    for (final k in keys) {
      if (before.raw.containsKey(k)) {
        raw[k] = before.raw[k];
      } else {
        raw.remove(k);
      }
    }
    _replaceCached(MediaItem.fromJson(raw));
  }

  /// Parses a response item; a missing `children` keeps [previous]'s.
  MediaItem _parse(Object? data, MediaItem? previous) {
    final json = Map<String, dynamic>.from(data as Map);
    if (json['children'] == null && previous?.raw['children'] != null) {
      json['children'] = previous!.raw['children'];
    }
    return MediaItem.fromJson(json);
  }
}

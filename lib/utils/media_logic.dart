import '../models/media.dart';

int _byText(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());

List<MediaItem> filterItems(List<MediaItem> items, MediaFilters f) {
  final search = f.search.trim().toLowerCase();
  return items.where((item) {
    if (item.parentId != null) return false;
    if (search.isNotEmpty && !(item.name ?? '').toLowerCase().contains(search)) return false;
    for (final key in const ['status', 'publicationStatus', 'kind']) {
      final selected = f.options[key];
      if (selected != null && selected.isNotEmpty) {
        final v = item[key];
        if (v is! String || !selected.contains(v)) return false;
      }
    }
    for (final key in const ['fandoms', 'tags', 'genres']) {
      final selected = f.labels[key];
      if (selected != null && selected.isNotEmpty && !item.labels(key).any(selected.contains)) {
        return false;
      }
    }
    final min = f.minRating;
    if (min == 'unrated') {
      if (item.rating != null) return false;
    } else if (min is num) {
      if (item.rating == null || item.rating! < min) return false;
    }
    if (f.animated == 'animated' && item.animated != true) return false;
    if (f.animated == 'live' && item.animated != false) return false;
    return true;
  }).toList();
}

/// Sorts by `name` (A-Z), `rating` (high first) or `logDate` (newest first);
/// items without a value go last. Returns a new list; ties keep their order.
List<MediaItem> sortItems(List<MediaItem> items, String sort) {
  Object? valueOf(MediaItem i) => switch (sort) {
        'name' => i.name,
        'rating' => i.rating,
        'logDate' => i.logDate,
        _ => null,
      };
  int compare(MediaItem a, MediaItem b) {
    final av = valueOf(a), bv = valueOf(b);
    if (av == null || bv == null) return av == bv ? 0 : (av == null ? 1 : -1);
    return switch (sort) {
      'name' => _byText(a.name!, b.name!),
      'rating' => b.rating!.compareTo(a.rating!),
      _ => b.logDate!.compareTo(a.logDate!),
    };
  }

  // List.sort is not stable, so break ties by original position.
  final indexed = [for (var i = 0; i < items.length; i++) (i, items[i])];
  indexed.sort((x, y) {
    final c = compare(x.$2, y.$2);
    return c != 0 ? c : x.$1.compareTo(y.$1);
  });
  return [for (final e in indexed) e.$2];
}

/// Ready items first; everything else keeps its order.
List<MediaItem> readyFirst(List<MediaItem> items) => [
      ...items.where((i) => i.status == 'Ready'),
      ...items.where((i) => i.status != 'Ready'),
    ];

String readyMessage(int count) => count == 1 ? '1 story is ready to read' : '$count stories are ready to read';

/// How far a Waiting item is towards [readyChapters]; null when it isn't waiting.
({String text, double fraction})? waitingProgress(MediaItem item, int? readyChapters) {
  if (item.status != 'Waiting' || readyChapters == null || readyChapters <= 0) return null;
  final fraction = (item.total ?? 0) / readyChapters;
  return (text: '${item.total ?? '—'} / $readyChapters', fraction: fraction > 1 ? 1.0 : fraction);
}

List<String> labelOptions(List<MediaItem> items, String key) {
  final values = <String>{};
  for (final item in items) {
    if (item.parentId != null) continue;
    values.addAll(item.labels(key));
  }
  return values.toList()..sort(_byText);
}

bool _isBlank(Object? v) => v == null || v == '';

bool _sameSet(List<String> a, List<String> b) {
  final sa = a.toSet(), sb = b.toSet();
  return sa.length == sb.length && sa.every(sb.contains);
}

/// The PATCH body for [edited] against [original]: only keys of [fields] that
/// are present in [edited] and changed. Blank becomes null, numbers are sent
/// as int when whole, label lists compare as sets, unparseable numbers are
/// dropped.
Map<String, dynamic> buildPatch(
  MediaItem original,
  Map<String, dynamic> edited,
  List<MediaFieldInfo> fields,
) {
  final patch = <String, dynamic>{};
  for (final f in fields) {
    final key = f.key;
    if (!edited.containsKey(key)) continue;
    final before = original[key];
    final after = edited[key];
    if (f.input == 'labels') {
      final next = after is List ? [for (final e in after) e as String] : <String>[];
      if (!_sameSet(original.labels(key), next)) patch[key] = next;
    } else if (f.input == 'boolean') {
      final next = _isBlank(after) ? null : after;
      if (before != next) patch[key] = next;
    } else {
      final numeric = f.input == 'number' || f.input == 'rating';
      Object? next;
      if (_isBlank(after)) {
        next = null;
      } else if (numeric) {
        final n = after is num ? after : num.tryParse(after.toString().trim());
        if (n == null || !n.isFinite) continue;
        next = n == n.truncate() ? n.toInt() : n.toDouble();
      } else {
        next = after;
      }
      final prev = _isBlank(before) ? null : before;
      if (prev != next) patch[key] = next;
    }
  }
  return patch;
}

List<double> ratingSteps(bool wholeStarsOnly) {
  final step = wholeStarsOnly ? 1.0 : 0.5;
  return [for (var i = 0; i <= 5 / step; i++) i * step];
}

int nextProgress(int? current, int delta) {
  final n = (current ?? 0) + delta;
  return n < 0 ? 0 : n;
}

/// Name, or (until the weekly update fills it in) whatever it was added by.
String? displayName(MediaItem item) {
  for (final v in [item.name, item['link'], item['isbn']]) {
    if (v is String && v.isNotEmpty) return v;
  }
  return null;
}

/// A field's label from the type's fields and read-only fields, else the key.
String fieldLabel(MediaTypeInfo info, String key) {
  for (final f in [...info.fields, ...info.readOnly]) {
    if (f.key == key) return f.label;
  }
  return key;
}

String deleteConfirmText(MediaItem item, String? childKind) {
  final base = 'Delete "${item.name ?? 'this item'}"?';
  final count = item.children?.length ?? 0;
  if (count == 0 || childKind == null) return base;
  final kind = childKind.toLowerCase();
  return '$base Its $count ${count == 1 ? kind : '${kind}s'} will be deleted too.';
}

const networkErrorText = "Couldn't reach Homebase";

/// The text to show for a failed call. [error] is either an ApiService
/// response map (null when it succeeded; otherwise the server's `message`,
/// then `detail`, then the raw error) or a thrown exception — ApiService
/// doesn't catch SocketException / ClientException, so a network failure
/// arrives as a throw and maps to [networkErrorText].
String? errorMessage(Object error) {
  if (error is! Map) return networkErrorText;
  if (error['success'] == true) return null;
  final e = error['error'];
  if (e is Map) return (e['message'] ?? e['detail'] ?? e).toString();
  return (e ?? 'Unknown error (${error['status']})').toString();
}

/// One-line summary of a multi-select filter: "Any", the single value, or "N selected".
String filterSummary(Iterable<String> selected) {
  final list = selected.toList();
  if (list.isEmpty) return 'Any';
  if (list.length == 1) return list.first;
  return '${list.length} selected';
}

/// Options containing the query anywhere, ignoring case; all of them when the query is blank.
List<String> matchOptions(List<String> options, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return options;
  return options.where((o) => o.toLowerCase().contains(q)).toList();
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Manga · finished 10:42", "All types · running since 10:31", … Older days
/// add the date ("8 Dec 02:40"). Same wording as the web app.
String runSummary(UpdateRun run, Map<String, String> labels, [DateTime? now]) {
  if (run.status == 'none') return 'No updates run yet';
  final who = run.type == 'ALL' ? 'All types' : (run.type == null ? 'Update' : labels[run.type] ?? run.type!);
  final today = (now ?? DateTime.now()).toLocal();
  String at(DateTime? t) {
    if (t == null) return '';
    final d = t.toLocal();
    final time = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final sameDay = d.year == today.year && d.month == today.month && d.day == today.day;
    return sameDay ? time : '${d.day} ${_months[d.month - 1]} $time';
  }

  switch (run.status) {
    case 'requested':
      return '$who · starting…';
    case 'queued':
      return '$who · queued';
    case 'in_progress':
      return '$who · running since ${at(run.startedAt)}';
    default:
      final word = switch (run.conclusion) {
        'success' || null => 'finished',
        'failure' => 'failed',
        final other => other.replaceAll('_', ' '),
      };
      return '$who · $word ${at(run.finishedAt)}';
  }
}

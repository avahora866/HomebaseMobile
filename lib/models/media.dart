/// One editable/readable field of a media type, as sent by `/media/types`.
class MediaFieldInfo {
  final String key;
  final String label;
  final String input;

  const MediaFieldInfo({required this.key, required this.label, required this.input});

  factory MediaFieldInfo.fromJson(Map<String, dynamic> json) => MediaFieldInfo(
        key: json['key'] as String,
        label: json['label'] as String,
        input: json['input'] as String,
      );
}

List<String> _strings(Object? v) => [for (final e in (v as List?) ?? const []) e as String];

List<MediaFieldInfo> _fields(Object? v) => [
      for (final e in (v as List?) ?? const []) MediaFieldInfo.fromJson(Map<String, dynamic>.from(e as Map)),
    ];

/// A media type's rules, as sent by `/media/types`.
class MediaTypeInfo {
  final String type;
  final String label;
  final String addBy;
  final String todoStatus;
  final List<String> statuses;
  final List<String> publicationStatuses;
  final List<String> kinds;
  final bool wholeStarsOnly;
  final bool hasCaughtUp;
  final String? parentKind;
  final String? childKind;
  final List<MediaFieldInfo> fields;
  final List<MediaFieldInfo> readOnly;
  final List<String> filters;
  final List<String> sorts;

  /// Chapters at which a Waiting item becomes Ready; null if the type has
  /// neither status (or the backend predates them).
  final int? readyChapters;

  const MediaTypeInfo({
    required this.type,
    required this.label,
    required this.addBy,
    required this.todoStatus,
    required this.statuses,
    required this.publicationStatuses,
    required this.kinds,
    required this.wholeStarsOnly,
    required this.hasCaughtUp,
    required this.parentKind,
    required this.childKind,
    required this.fields,
    required this.readOnly,
    required this.filters,
    required this.sorts,
    this.readyChapters,
  });

  factory MediaTypeInfo.fromJson(Map<String, dynamic> json) => MediaTypeInfo(
        type: json['type'] as String,
        label: json['label'] as String,
        addBy: json['addBy'] as String,
        todoStatus: json['todoStatus'] as String,
        statuses: _strings(json['statuses']),
        publicationStatuses: _strings(json['publicationStatuses']),
        kinds: _strings(json['kinds']),
        wholeStarsOnly: json['wholeStarsOnly'] as bool? ?? false,
        hasCaughtUp: json['hasCaughtUp'] as bool? ?? false,
        parentKind: json['parentKind'] as String?,
        childKind: json['childKind'] as String?,
        fields: _fields(json['fields']),
        readOnly: _fields(json['readOnly']),
        filters: _strings(json['filters']),
        sorts: _strings(json['sorts']),
        readyChapters: (json['readyChapters'] as num?)?.toInt(),
      );

  bool get hasProgress => fields.any((f) => f.key == 'currentProgress');
}

/// A child row (season, issue...) embedded in a top-level item.
class MediaChild {
  final int id;
  final String? name;
  final String? status;
  final int? total;
  final int? currentProgress;

  const MediaChild({required this.id, this.name, this.status, this.total, this.currentProgress});

  factory MediaChild.fromJson(Map<String, dynamic> json) => MediaChild(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String?,
        status: json['status'] as String?,
        total: (json['total'] as num?)?.toInt(),
        currentProgress: (json['currentProgress'] as num?)?.toInt(),
      );
}

/// A media item. Every field is reachable by key through [raw]; the typed
/// getters cover the ones the app logic needs.
class MediaItem {
  final int id;
  final String mediaType;
  final Map<String, dynamic> raw;
  final int? parentId;
  final String? name;
  final String? status;
  final double? rating;
  final int? total;
  final int? currentProgress;
  final bool? animated;
  final String? logDate;
  final List<MediaChild>? children;

  const MediaItem({
    required this.id,
    required this.mediaType,
    required this.raw,
    this.parentId,
    this.name,
    this.status,
    this.rating,
    this.total,
    this.currentProgress,
    this.animated,
    this.logDate,
    this.children,
  });

  factory MediaItem.fromJson(Map<String, dynamic> json) {
    final kids = json['children'] as List?;
    return MediaItem(
      id: (json['id'] as num).toInt(),
      mediaType: json['mediaType'] as String,
      raw: json,
      parentId: (json['parentId'] as num?)?.toInt(),
      name: json['name'] as String?,
      status: json['status'] as String?,
      rating: (json['rating'] as num?)?.toDouble(),
      total: (json['total'] as num?)?.toInt(),
      currentProgress: (json['currentProgress'] as num?)?.toInt(),
      animated: json['animated'] as bool?,
      logDate: json['logDate'] as String?,
      children: kids == null
          ? null
          : [for (final k in kids) MediaChild.fromJson(Map<String, dynamic>.from(k as Map))],
    );
  }

  dynamic operator [](String key) => raw[key];

  /// The label list under [key] (fandoms, tags...), empty when absent.
  List<String> labels(String key) {
    final v = raw[key];
    return v is List ? [for (final e in v) e as String] : const [];
  }
}

/// The user's list filters. [minRating] is a double, `'unrated'` or null.
class MediaFilters {
  final String search;
  final Map<String, Set<String>> options;
  final Map<String, Set<String>> labels;
  final Object? minRating;
  final String animated; // all | animated | live

  const MediaFilters({
    this.search = '',
    this.options = const {},
    this.labels = const {},
    this.minRating,
    this.animated = 'all',
  });

  const MediaFilters.empty() : this();

  /// [minRating] can be reset to null by passing [clearMinRating].
  MediaFilters copyWith({
    String? search,
    Map<String, Set<String>>? options,
    Map<String, Set<String>>? labels,
    Object? minRating,
    bool clearMinRating = false,
    String? animated,
  }) =>
      MediaFilters(
        search: search ?? this.search,
        options: options ?? this.options,
        labels: labels ?? this.labels,
        minRating: clearMinRating ? null : (minRating ?? this.minRating),
        animated: animated ?? this.animated,
      );
}

/// The last media update run (`GET /media/update-runs/latest`).
class UpdateRun {
  /// none, requested, queued, in_progress or completed.
  final String status;
  final String? conclusion;

  /// 'ALL', a media type, or null for runs from before runs named their type.
  final String? type;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final String? url;

  const UpdateRun({
    required this.status,
    this.conclusion,
    this.type,
    this.startedAt,
    this.finishedAt,
    this.url,
  });

  factory UpdateRun.fromJson(Map<String, dynamic> j) => UpdateRun(
        status: j['status'] as String? ?? 'none',
        conclusion: j['conclusion'] as String?,
        type: j['type'] as String?,
        startedAt: DateTime.tryParse(j['startedAt'] as String? ?? ''),
        finishedAt: DateTime.tryParse(j['finishedAt'] as String? ?? ''),
        url: j['url'] as String?,
      );

  /// Still starting, queued or running, so worth polling.
  bool get isActive => status == 'requested' || status == 'queued' || status == 'in_progress';
}

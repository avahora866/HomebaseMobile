import 'project.dart';

/// A field's rules — what its topics may use. Mirrors the server's
/// `FieldCapabilities`, which enforces every one of these on write.
class FieldCapabilities {
  final bool allowsPrerequisites;
  final bool allowsSuggestedOrder;
  final bool allowsLogs;
  final bool allowsProjectLinks;

  /// null = unlimited, 0 = flat (topics can't have subtopics), n = n levels
  /// below a top-level topic.
  final int? maxNestingDepth;

  const FieldCapabilities({
    required this.allowsPrerequisites,
    required this.allowsSuggestedOrder,
    required this.allowsLogs,
    required this.allowsProjectLinks,
    required this.maxNestingDepth,
  });

  factory FieldCapabilities.fromJson(Map<String, dynamic> json) => FieldCapabilities(
        allowsPrerequisites: json['allowsPrerequisites'] as bool,
        allowsSuggestedOrder: json['allowsSuggestedOrder'] as bool,
        allowsLogs: json['allowsLogs'] as bool,
        allowsProjectLinks: json['allowsProjectLinks'] as bool,
        maxNestingDepth: json['maxNestingDepth'] as int?,
      );

  Map<String, dynamic> toJson() => {
        'allowsPrerequisites': allowsPrerequisites,
        'allowsSuggestedOrder': allowsSuggestedOrder,
        'allowsLogs': allowsLogs,
        'allowsProjectLinks': allowsProjectLinks,
        'maxNestingDepth': maxNestingDepth,
      };

  /// The tags shown on a field's card.
  List<String> get labels => [
        if (allowsPrerequisites) 'prerequisites',
        if (allowsSuggestedOrder) 'suggested order',
        if (allowsLogs) 'logs',
        if (allowsProjectLinks) 'project links',
        maxNestingDepth == null
            ? 'nesting: unlimited'
            : maxNestingDepth == 0
                ? 'nesting: flat'
                : 'nesting: $maxNestingDepth',
      ];
}

class SpecialisationSummary {
  final int id;
  final String name;
  final bool basic;

  /// Decimal average of the top-level topics; null = nothing rated yet.
  final double? rollupRating;
  final int ratedLeafCount;
  final int leafCount;

  const SpecialisationSummary({
    required this.id,
    required this.name,
    required this.basic,
    required this.rollupRating,
    required this.ratedLeafCount,
    required this.leafCount,
  });

  factory SpecialisationSummary.fromJson(Map<String, dynamic> json) => SpecialisationSummary(
        id: json['id'] as int,
        name: json['name'] as String,
        basic: json['basic'] as bool,
        rollupRating: (json['rollupRating'] as num?)?.toDouble(),
        ratedLeafCount: json['ratedLeafCount'] as int,
        leafCount: json['leafCount'] as int,
      );
}

class LearningField {
  final int id;
  final String name;
  final FieldCapabilities capabilities;
  final List<SpecialisationSummary> specialisations;

  /// In Progress resources and linked projects anywhere in the field, in
  /// display order. Derived by the server from statuses — never stored.
  final List<ActiveItem> active;

  const LearningField({
    required this.id,
    required this.name,
    required this.capabilities,
    required this.specialisations,
    this.active = const [],
  });

  factory LearningField.fromJson(Map<String, dynamic> json) => LearningField(
        id: json['id'] as int,
        name: json['name'] as String,
        capabilities: FieldCapabilities.fromJson(json['capabilities'] as Map<String, dynamic>),
        specialisations: (json['specialisations'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map(SpecialisationSummary.fromJson)
            .toList(),
        active: ((json['active'] as List<dynamic>?) ?? const [])
            .cast<Map<String, dynamic>>()
            .map(ActiveItem.fromJson)
            .toList(),
      );

  LearningField copyWith({List<SpecialisationSummary>? specialisations}) => LearningField(
        id: id,
        name: name,
        capabilities: capabilities,
        specialisations: specialisations ?? this.specialisations,
        active: active,
      );
}

enum ActiveItemKind { resource, project }

/// Something In Progress in a field: a resource, or a linked project whose
/// own status is In Progress.
class ActiveItem {
  final ActiveItemKind kind;

  /// Resource id, or project id for a project.
  final int id;
  final String title;

  /// null for a project.
  final ResourceType? resourceType;
  final int specialisationId;
  final String specialisationName;

  /// null when it sits on the specialisation itself.
  final int? topicId;
  final String? topicName;
  final int? progressCurrent;
  final int? progressTotal;

  const ActiveItem({
    required this.kind,
    required this.id,
    required this.title,
    required this.resourceType,
    required this.specialisationId,
    required this.specialisationName,
    required this.topicId,
    required this.topicName,
    required this.progressCurrent,
    required this.progressTotal,
  });

  factory ActiveItem.fromJson(Map<String, dynamic> json) => ActiveItem(
        kind: json['kind'] == 'PROJECT' ? ActiveItemKind.project : ActiveItemKind.resource,
        id: json['id'] as int,
        title: json['title'] as String,
        resourceType: json['resourceType'] == null ? null : ResourceType.fromJson(json['resourceType'] as String),
        specialisationId: json['specialisationId'] as int,
        specialisationName: json['specialisationName'] as String,
        topicId: json['topicId'] as int?,
        topicName: json['topicName'] as String?,
        progressCurrent: json['progressCurrent'] as int?,
        progressTotal: json['progressTotal'] as int?,
      );

  /// "Book", "Course", … for a resource; "Project" for a linked project.
  String get kindLabel =>
      kind == ActiveItemKind.project || resourceType == null ? 'Project' : resourceType!.label;

  /// "Seasoning · Basic", or just the specialisation when it sits on it directly.
  String get where => topicName == null ? specialisationName : '$topicName · $specialisationName';

  /// "4 of 12", or null when no progress is set.
  String? get progressLabel =>
      progressCurrent != null && progressTotal != null ? '$progressCurrent of $progressTotal' : null;
}

/// A project-tracker project placed under a topic or specialisation — a
/// link, not a copy, so status always comes from the project itself.
class ProjectLink {
  final int id;
  final int projectId;
  final String projectName;
  final ProjectStatus projectStatus;

  const ProjectLink({
    required this.id,
    required this.projectId,
    required this.projectName,
    required this.projectStatus,
  });

  factory ProjectLink.fromJson(Map<String, dynamic> json) => ProjectLink(
        id: json['id'] as int,
        projectId: json['projectId'] as int,
        projectName: json['projectName'] as String,
        projectStatus: ProjectStatus.fromJson(json['projectStatus'] as String),
      );
}

enum ResourceType {
  course,
  book,
  video,
  article,
  other;

  static ResourceType fromJson(String value) =>
      ResourceType.values.firstWhere((t) => t.wireName == value, orElse: () => ResourceType.other);

  String get wireName => name.toUpperCase();

  String get label => '${name[0].toUpperCase()}${name.substring(1)}';
}

enum ResourceStatus {
  planned,
  inProgress,
  completed,
  dropped;

  static ResourceStatus fromJson(String value) =>
      ResourceStatus.values.firstWhere((s) => s.wireName == value, orElse: () => ResourceStatus.planned);

  String get wireName => this == ResourceStatus.inProgress ? 'IN_PROGRESS' : name.toUpperCase();

  String get label {
    switch (this) {
      case ResourceStatus.planned:
        return 'Planned';
      case ResourceStatus.inProgress:
        return 'In Progress';
      case ResourceStatus.completed:
        return 'Completed';
      case ResourceStatus.dropped:
        return 'Dropped';
    }
  }
}

/// Something you're learning *from* — a course, book, video or article —
/// attached to one topic or a specialisation. Informational only: it never
/// changes a topic's rating.
class LearningResource {
  final int id;
  final String title;
  final ResourceType type;
  final String? url;
  final ResourceStatus status;

  /// "4 of 12" — both null, or both set.
  final int? progressCurrent;
  final int? progressTotal;
  final String? notes;

  const LearningResource({
    required this.id,
    required this.title,
    required this.type,
    required this.url,
    required this.status,
    required this.progressCurrent,
    required this.progressTotal,
    required this.notes,
  });

  factory LearningResource.fromJson(Map<String, dynamic> json) => LearningResource(
        id: json['id'] as int,
        title: json['title'] as String,
        type: ResourceType.fromJson(json['type'] as String),
        url: json['url'] as String?,
        status: ResourceStatus.fromJson(json['status'] as String),
        progressCurrent: json['progressCurrent'] as int?,
        progressTotal: json['progressTotal'] as int?,
        notes: json['notes'] as String?,
      );

  /// "4 of 12", or null when no progress is set.
  String? get progressLabel =>
      progressCurrent != null && progressTotal != null ? '$progressCurrent of $progressTotal' : null;

  /// 0–1 for a progress bar.
  double get progressFraction =>
      progressCurrent != null && (progressTotal ?? 0) > 0 ? progressCurrent! / progressTotal! : 0;
}

class TopicLog {
  final int id;
  final DateTime createdAt;
  final String note;

  const TopicLog({required this.id, required this.createdAt, required this.note});

  factory TopicLog.fromJson(Map<String, dynamic> json) => TopicLog(
        id: json['id'] as int,
        createdAt: DateTime.parse(json['createdAt'] as String),
        note: json['note'] as String,
      );
}

class Topic {
  final int id;
  final int? parentTopicId;
  final String name;
  final String? description;
  final int? suggestedOrder;

  /// The stored 1–5 rating — only ever set on a leaf.
  final int? confidenceRating;

  /// What to display: a leaf's own rating, or the decimal average derived
  /// from its subtopics. null = unrated.
  final double? effectiveRating;

  /// Has subtopics, so the rating is read-only.
  final bool derived;
  final int depth;
  final List<int> prerequisiteIds;

  /// Newest first.
  final List<TopicLog> logs;
  final List<ProjectLink> projectLinks;

  /// Oldest first.
  final List<LearningResource> resources;
  final DateTime createdAt;

  const Topic({
    required this.id,
    required this.parentTopicId,
    required this.name,
    this.description,
    required this.suggestedOrder,
    required this.confidenceRating,
    required this.effectiveRating,
    required this.derived,
    required this.depth,
    required this.prerequisiteIds,
    required this.logs,
    required this.projectLinks,
    required this.resources,
    required this.createdAt,
  });

  factory Topic.fromJson(Map<String, dynamic> json) => Topic(
        id: json['id'] as int,
        parentTopicId: json['parentTopicId'] as int?,
        name: json['name'] as String,
        description: json['description'] as String?,
        suggestedOrder: json['suggestedOrder'] as int?,
        confidenceRating: json['confidenceRating'] as int?,
        effectiveRating: (json['effectiveRating'] as num?)?.toDouble(),
        derived: json['derived'] as bool,
        depth: json['depth'] as int,
        prerequisiteIds: (json['prerequisiteIds'] as List<dynamic>).cast<int>(),
        logs: (json['logs'] as List<dynamic>).cast<Map<String, dynamic>>().map(TopicLog.fromJson).toList(),
        projectLinks: (json['projectLinks'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map(ProjectLink.fromJson)
            .toList(),
        resources: _resources(json),
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

List<LearningResource> _resources(Map<String, dynamic> json) => (json['resources'] as List<dynamic>? ?? const [])
    .cast<Map<String, dynamic>>()
    .map(LearningResource.fromJson)
    .toList();

/// Everything the specialisation screen needs. Every topic-level write on
/// the server returns this whole payload, because a single rating change
/// moves every derived rating above it and the rollup too.
class SpecialisationDetail {
  final int id;
  final int fieldId;
  final String fieldName;
  final String name;
  final bool basic;
  final FieldCapabilities capabilities;
  final double? rollupRating;
  final int ratedLeafCount;
  final int leafCount;

  /// Depth-first, siblings in display order.
  final List<Topic> topics;

  /// Links on the specialisation itself — topic links are on each topic.
  final List<ProjectLink> projectLinks;

  /// Resources on the specialisation itself — topic resources are on each topic.
  final List<LearningResource> resources;

  const SpecialisationDetail({
    required this.id,
    required this.fieldId,
    required this.fieldName,
    required this.name,
    required this.basic,
    required this.capabilities,
    required this.rollupRating,
    required this.ratedLeafCount,
    required this.leafCount,
    required this.topics,
    required this.projectLinks,
    required this.resources,
  });

  factory SpecialisationDetail.fromJson(Map<String, dynamic> json) => SpecialisationDetail(
        id: json['id'] as int,
        fieldId: json['fieldId'] as int,
        fieldName: json['fieldName'] as String,
        name: json['name'] as String,
        basic: json['basic'] as bool,
        capabilities: FieldCapabilities.fromJson(json['capabilities'] as Map<String, dynamic>),
        rollupRating: (json['rollupRating'] as num?)?.toDouble(),
        ratedLeafCount: json['ratedLeafCount'] as int,
        leafCount: json['leafCount'] as int,
        topics: (json['topics'] as List<dynamic>).cast<Map<String, dynamic>>().map(Topic.fromJson).toList(),
        projectLinks: (json['projectLinks'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map(ProjectLink.fromJson)
            .toList(),
        resources: _resources(json),
      );

  Topic? topic(int id) {
    for (final t in topics) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Direct children of [parentId] (null = top level), in display order.
  List<Topic> childrenOf(int? parentId) => topics.where((t) => t.parentTopicId == parentId).toList();

  /// Root first, not including [topic] itself.
  List<Topic> ancestorsOf(Topic topic) {
    final out = <Topic>[];
    for (var id = topic.parentTopicId; id != null;) {
      final t = this.topic(id);
      if (t == null) break;
      out.insert(0, t);
      id = t.parentTopicId;
    }
    return out;
  }

  int descendantCount(int topicId) =>
      childrenOf(topicId).fold(0, (n, child) => n + 1 + descendantCount(child.id));

  /// Whether [topic] may take a subtopic under this field's nesting limit.
  bool canNestUnder(Topic topic) {
    final max = capabilities.maxNestingDepth;
    return max == null || topic.depth + 1 <= max;
  }
}

/// One decimal place (derived ratings are averages); an em dash for unrated.
String formatRating(double? value) {
  if (value == null) return '—';
  final rounded = (value * 10).round() / 10;
  return rounded == rounded.truncateToDouble() ? rounded.toInt().toString() : rounded.toString();
}

enum DotFill { full, partial, empty }

/// Five dots: full within a quarter of the dot's value, partial for anything
/// above the previous one.
List<DotFill> dotFills(double? value) => [
      for (var i = 1; i <= 5; i++)
        if (value == null)
          DotFill.empty
        else if (value >= i - 0.25)
          DotFill.full
        else if (value > i - 1)
          DotFill.partial
        else
          DotFill.empty,
    ];

/// Rollup with coverage, so one high rating on a barely-started
/// specialisation doesn't read as mastery. Coverage counts leaf topics —
/// the only ones rated by hand.
String rollupLabel(double? rating, int rated, int total, {String empty = 'no topics yet'}) =>
    total == 0 ? empty : '${formatRating(rating)} avg · $rated of $total rated';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// `12 Sep 2026` — hand-rolled like [formatMoney] rather than pulling in `intl`.
String formatLogDate(DateTime date) => '${date.day} ${_months[date.month - 1]} ${date.year}';

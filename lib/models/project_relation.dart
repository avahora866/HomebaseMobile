import 'project.dart';

/// The fixed kinds of link between two projects (not user-configurable).
enum RelationType {
  upgrade,
  relates,
  blocks;

  String get wireName => name.toUpperCase();

  static RelationType fromJson(String value) =>
      RelationType.values.firstWhere((t) => t.wireName == value, orElse: () => RelationType.relates);
}

/// Which end of a link the current project is on: [outgoing] means it is the source.
enum RelationDirection {
  outgoing,
  incoming;

  String get wireName => name.toUpperCase();

  static RelationDirection fromJson(String value) =>
      RelationDirection.values.firstWhere((d) => d.wireName == value, orElse: () => RelationDirection.outgoing);
}

/// A link to another project as seen from the project it was fetched for;
/// [label] is the server's wording for this side ("Blocked by", "Upgrade of", …).
class ProjectRelation {
  final int id;
  final RelationType type;
  final RelationDirection direction;
  final String label;
  final int otherProjectId;
  final String otherProjectName;
  final ProjectStatus otherProjectStatus;

  ProjectRelation({
    required this.id,
    required this.type,
    required this.direction,
    required this.label,
    required this.otherProjectId,
    required this.otherProjectName,
    required this.otherProjectStatus,
  });

  factory ProjectRelation.fromJson(Map<String, dynamic> json) => ProjectRelation(
        id: json['id'] as int,
        type: RelationType.fromJson(json['type'] as String),
        direction: RelationDirection.fromJson(json['direction'] as String),
        label: json['label'] as String,
        otherProjectId: json['otherProjectId'] as int,
        otherProjectName: json['otherProjectName'] as String,
        otherProjectStatus: ProjectStatus.fromJson(json['otherProjectStatus'] as String),
      );
}

/// One way a link can read from the current project, for the add picker.
class RelationOption {
  final String label;
  final RelationType type;
  final RelationDirection direction;
  const RelationOption(this.label, this.type, this.direction);
}

/// The same five labels, in the same order, as the server and the web app.
const relationOptions = [
  RelationOption('Blocked by', RelationType.blocks, RelationDirection.incoming),
  RelationOption('Blocks', RelationType.blocks, RelationDirection.outgoing),
  RelationOption('Upgrade of', RelationType.upgrade, RelationDirection.outgoing),
  RelationOption('Upgraded by', RelationType.upgrade, RelationDirection.incoming),
  RelationOption('Relates to', RelationType.relates, RelationDirection.outgoing),
];

/// Projects the current one can be linked to: every other project, by name.
List<Project> relationCandidates(List<Project> all, int currentId) =>
    all.where((p) => p.id != currentId).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

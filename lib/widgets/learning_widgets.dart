import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/learning.dart';
import '../providers/learning_provider.dart';
import '../providers/project_provider.dart';
import '../screens/project_detail_screen.dart';
import '../theme/app_theme.dart';
import 'atoms.dart';
import 'searchable_picker_sheet.dart';
import 'slide_route.dart';

/// A section kicker with an optional accent action on the right — the same
/// pattern as the project detail screen's "TASKS … + Add Task".
class LearningSectionHeader extends StatelessWidget {
  final String label;
  final String? actionLabel;
  final VoidCallback? onAction;
  const LearningSectionHeader(this.label, {super.key, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          SectionKicker(label),
          if (actionLabel != null)
            GestureDetector(
              onTap: onAction,
              child: Text(actionLabel!,
                  style: AppTypography.heading(12, weight: FontWeight.w700, color: AppColors.accent)),
            ),
        ],
      ),
    );
  }
}

/// A linked project: name, its live project-tracker status, and an unlink
/// button. Tapping the row opens the project; unlinking never touches it.
class ProjectLinkRow extends StatelessWidget {
  final ProjectLink link;
  final VoidCallback onOpen;
  final VoidCallback onUnlink;
  const ProjectLinkRow({super.key, required this.link, required this.onOpen, required this.onUnlink});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onOpen,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.field),
          border: Border.all(color: AppColors.divider),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(link.projectName,
                  style: AppTypography.body(13, weight: FontWeight.w600, color: AppColors.accent),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
            OutlineTag(link.projectStatus.label),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onUnlink,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Icon(Icons.close_rounded, size: 16, color: AppColors.ink(0.5)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens a linked project's page in the project tracker. That screen reads
/// from [ProjectProvider], so its list is loaded first when the project isn't
/// in it (e.g. the tracker hasn't been opened this session). The
/// specialisation is reloaded on the way back, so a renamed, re-statused or
/// deleted project shows up correctly.
Future<void> openLinkedProject(BuildContext context, ProjectLink link, int specialisationId) async {
  final projects = context.read<ProjectProvider>();
  final learning = context.read<LearningProvider>();
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  bool known() => projects.projects.any((p) => p.id == link.projectId);
  if (!known()) await projects.load();
  if (!known()) {
    messenger.showSnackBar(SnackBar(
        content: Text(projects.status == ProjectTrackerStatus.error
            ? (projects.errorMessage ?? "Couldn't load projects")
            : "That project no longer exists")));
    return;
  }
  await navigator.push(slideRoute(ProjectDetailScreen(projectId: link.projectId)));
  await learning.loadSpecialisation(specialisationId);
}

/// Lets the user pick one of [ids] from the shared searchable picker, which
/// keys options by display string — so labels are made unique (an id is
/// appended only when two would otherwise collide) and mapped back.
Future<int?> _pickById(
  BuildContext context, {
  required String title,
  required List<int> ids,
  required String Function(int id) label,
}) async {
  final counts = <String, int>{};
  for (final id in ids) {
    counts.update(label(id), (n) => n + 1, ifAbsent: () => 1);
  }
  final byLabel = <String, int>{
    for (final id in ids) (counts[label(id)]! > 1 ? '${label(id)} (#$id)' : label(id)): id,
  };
  int? picked;
  await showSearchablePickerSheet(
    context: context,
    title: title,
    options: byLabel.keys.toList(),
    selectedValues: const [],
    multiSelect: false,
    onToggle: (value) => picked = byLabel[value],
  );
  return picked;
}

/// A topic of [detail] for [topic] to build on — every other topic not
/// already one of its prerequisites, labelled with its path.
Future<int?> pickPrerequisite(BuildContext context, SpecialisationDetail detail, Topic topic) {
  final candidates = detail.topics
      .where((t) => t.id != topic.id && !topic.prerequisiteIds.contains(t.id))
      .map((t) => t.id)
      .toList();
  return _pickById(
    context,
    title: 'Builds on…',
    ids: candidates,
    label: (id) {
      final t = detail.topic(id)!;
      return [...detail.ancestorsOf(t).map((a) => a.name), t.name].join(' › ');
    },
  );
}

/// A project-tracker project not in [alreadyLinked]. Shows a snackbar and
/// resolves null if the projects can't be loaded.
Future<int?> pickProject(BuildContext context, LearningProvider provider, Iterable<int> alreadyLinked) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final projects = await provider.loadProjects();
    if (!context.mounted) return null;
    final names = {for (final p in projects) p.id: p.name};
    final ids = projects.map((p) => p.id).where((id) => !alreadyLinked.contains(id)).toList();
    if (ids.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('No other projects to link')));
      return null;
    }
    return await _pickById(context, title: 'Link a project', ids: ids, label: (id) => names[id]!);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    return null;
  }
}

/// Shows [error] in a snackbar when a write failed; does nothing on success.
void showWriteError(BuildContext context, String? error) {
  if (error != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }
}

/// Marks a rating as calculated from subtopics rather than set by hand.
class DerivedBadge extends StatelessWidget {
  final String label;
  const DerivedBadge({super.key, this.label = 'DERIVED'});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.divider),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(label,
          style: AppTypography.heading(8.5, weight: FontWeight.w700, color: AppColors.ink(0.55))
              .copyWith(letterSpacing: 0.6)),
    );
  }
}

/// A course, book, video or article: title (with an open-link button when it
/// has one), status, type, "4 of 12" progress and notes. Tapping it edits it.
class ResourceCard extends StatelessWidget {
  final LearningResource resource;
  final VoidCallback onTap;
  const ResourceCard({super.key, required this.resource, required this.onTap});

  /// Same fallback as the media cards: copy the link if it can't be opened.
  Future<void> _open(BuildContext context) async {
    final url = resource.url!;
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      await Clipboard.setData(ClipboardData(text: url));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't open link — copied to clipboard")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = resource;
    final dropped = r.status == ResourceStatus.dropped;
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: dropped ? 0.6 : 1,
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.field),
            border: Border.all(color: AppColors.divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      r.title,
                      style: AppTypography.body(13, weight: FontWeight.w600)
                          .copyWith(decoration: dropped ? TextDecoration.lineThrough : null),
                    ),
                  ),
                  if (r.url != null)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _open(context),
                      child: const Padding(
                        padding: EdgeInsets.fromLTRB(8, 0, 6, 0),
                        child: Icon(Icons.open_in_new_rounded, size: 16, color: AppColors.accent),
                      ),
                    ),
                  const SizedBox(width: 4),
                  ResourceStatusTag(status: r.status),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(r.type.label.toUpperCase(),
                      style: AppTypography.heading(9.5, weight: FontWeight.w700, color: AppColors.ink(0.5))
                          .copyWith(letterSpacing: 0.8)),
                  if (r.progressLabel != null) ...[
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 70,
                      height: 4,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: r.progressFraction,
                          backgroundColor: AppColors.ink(0.15),
                          color: AppColors.accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(r.progressLabel!, style: AppTypography.body(11, color: AppColors.ink(0.65))),
                  ],
                ],
              ),
              if (r.notes != null) ...[
                const SizedBox(height: 6),
                Text(r.notes!, style: AppTypography.body(12, color: AppColors.ink(0.65)).copyWith(height: 1.4)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// In progress is filled accent, completed a pale accent, planned and dropped outlined.
class ResourceStatusTag extends StatelessWidget {
  final ResourceStatus status;
  const ResourceStatusTag({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, Color border) = switch (status) {
      ResourceStatus.inProgress => (AppColors.accent, AppColors.bg, AppColors.accent),
      ResourceStatus.completed => (AppColors.accent100, AppColors.accent800, AppColors.accent100),
      ResourceStatus.planned || ResourceStatus.dropped => (Colors.transparent, AppColors.ink(0.65), AppColors.divider),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(AppRadius.tag),
      ),
      child: Text(status.label, style: AppTypography.heading(10, weight: FontWeight.w600, color: fg)),
    );
  }
}

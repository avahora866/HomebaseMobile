import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/project_relation.dart';
import '../providers/project_provider.dart';
import '../theme/app_theme.dart';
import 'atoms.dart';

/// Add-link bottom sheet: how the projects are linked (from this project's
/// side), then which project.
Future<void> showRelationFormSheet(BuildContext context, {required int projectId}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    useSafeArea: true,
    builder: (_) => _RelationFormSheet(projectId: projectId),
  );
}

class _RelationFormSheet extends StatefulWidget {
  final int projectId;
  const _RelationFormSheet({required this.projectId});

  @override
  State<_RelationFormSheet> createState() => _RelationFormSheetState();
}

class _RelationFormSheetState extends State<_RelationFormSheet> {
  RelationOption? _option;
  int? _otherId;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    final option = _option;
    final otherId = _otherId;
    if (option == null || otherId == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await context.read<ProjectProvider>().createRelation(widget.projectId,
        type: option.type, direction: option.direction, otherProjectId: otherId);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProjectProvider>();
    final candidates = relationCandidates(provider.projects, widget.projectId);
    final canSave = _option != null && _otherId != null && !_saving;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
        border: const Border(top: BorderSide(color: AppColors.divider, width: 2)),
      ),
      clipBehavior: Clip.antiAlias,
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 24 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(child: Container(width: 36, height: 3, color: AppColors.divider)),
            const SizedBox(height: 16),
            Text('Add Link', style: AppTypography.heading(17)),
            const SizedBox(height: 16),
            _label('This project…'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final o in relationOptions)
                  SelectPill(label: o.label, selected: _option == o, onTap: () => setState(() => _option = o)),
              ],
            ),
            const SizedBox(height: 14),
            _label('Project'),
            if (candidates.isEmpty)
              Text('No other projects yet.', style: AppTypography.body(13, color: AppColors.ink(0.5)))
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final p in candidates)
                    SelectPill(label: p.name, selected: _otherId == p.id, onTap: () => setState(() => _otherId = p.id)),
                ],
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: AppTypography.body(12.5, color: AppColors.neutral900)),
            ],
            const SizedBox(height: 20),
            GestureDetector(
              onTap: canSave ? _save : null,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 13),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: canSave || _saving ? AppColors.accent : AppColors.ink(0.25),
                  borderRadius: BorderRadius.circular(AppRadius.field),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.bg))
                    : Text('Save', style: AppTypography.heading(14, weight: FontWeight.w700, color: AppColors.bg)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: AppTypography.body(11, color: AppColors.ink(0.6))),
      );
}

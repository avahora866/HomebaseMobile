import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/media.dart';
import '../providers/media_provider.dart';
import '../theme/app_theme.dart';

const _addByLabels = {'link': 'Link', 'isbn': 'ISBN', 'name': 'Name'};

/// Bottom sheet to add an item by its type's `addBy` field. Resolves with
/// the created item, or null when dismissed.
Future<MediaItem?> showMediaAddSheet(BuildContext context, MediaTypeInfo info) {
  return showModalBottomSheet<MediaItem>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    useSafeArea: true,
    enableDrag: false,
    builder: (_) => _MediaAddSheet(info: info),
  );
}

class _MediaAddSheet extends StatefulWidget {
  final MediaTypeInfo info;
  const _MediaAddSheet({required this.info});

  @override
  State<_MediaAddSheet> createState() => _MediaAddSheetState();
}

class _MediaAddSheetState extends State<_MediaAddSheet> {
  final _ctrl = TextEditingController();
  late String _status = widget.info.todoStatus;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final value = _ctrl.text.trim();
    if (value.isEmpty || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final (item, error) = await context.read<MediaProvider>().create(
      widget.info.type,
      {widget.info.addBy: value, 'status': _status},
    );
    if (!mounted) return;
    if (item != null) {
      Navigator.pop(context, item);
    } else {
      setState(() {
        _saving = false;
        _error = error ?? 'Failed to add';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    final label = _addByLabels[info.addBy] ?? info.addBy;
    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
          decoration: const BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Add ${info.label}', style: AppTypography.heading(17)),
              const SizedBox(height: 16),
              Text(label, style: AppTypography.body(12, weight: FontWeight.w600, color: AppColors.ink(0.6))),
              const SizedBox(height: 6),
              TextField(
                controller: _ctrl,
                autofocus: true,
                enabled: !_saving,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppColors.surface,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.field),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text('Status', style: AppTypography.body(12, weight: FontWeight.w600, color: AppColors.ink(0.6))),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in info.statuses)
                    ChoiceChip(
                      label: Text(s),
                      selected: _status == s,
                      onSelected: _saving ? null : (_) => setState(() => _status = s),
                    ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: AppTypography.body(13, color: AppColors.ink(0.8))),
              ],
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _saving || _ctrl.text.trim().isEmpty ? null : _save,
                    child: Text(_saving ? 'Adding…' : 'Add'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

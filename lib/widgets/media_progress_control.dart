import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../utils/media_logic.dart';

/// `−` / number / `+` for a progress count. Calls [onChanged] only with a
/// value that differs from the current one (never below 0, no upper cap).
/// Tapping the number lets the user type one.
class MediaProgressControl extends StatelessWidget {
  final int? value;
  final int? total;
  final bool enabled;
  final ValueChanged<int> onChanged;

  const MediaProgressControl({
    super.key,
    required this.value,
    required this.onChanged,
    this.total,
    this.enabled = true,
  });

  void _set(int next) {
    if (next != (value ?? 0)) onChanged(next);
  }

  Future<void> _type(BuildContext context) async {
    final ctrl = TextEditingController(text: '${value ?? 0}');
    final typed = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Progress'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onSubmitted: (s) => Navigator.pop(ctx, int.tryParse(s)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text)), child: const Text('Set')),
        ],
      ),
    );
    ctrl.dispose();
    if (typed != null) _set(typed);
  }

  @override
  Widget build(BuildContext context) {
    final button = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(56, 56)),
      backgroundColor: WidgetStatePropertyAll(enabled ? AppColors.surface : AppColors.surface.withValues(alpha: 0.5)),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: const Key('progress-minus'),
          tooltip: 'Decrease progress',
          style: button,
          icon: const Icon(Icons.remove),
          onPressed: enabled ? () => _set(nextProgress(value, -1)) : null,
        ),
        InkWell(
          key: const Key('progress-value'),
          onTap: enabled ? () => _type(context) : null,
          child: Container(
            constraints: const BoxConstraints(minWidth: 72, minHeight: 56),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              total == null ? '${value ?? 0}' : '${value ?? 0} / $total',
              style: AppTypography.heading(20),
            ),
          ),
        ),
        IconButton(
          key: const Key('progress-plus'),
          tooltip: 'Increase progress',
          style: button,
          icon: const Icon(Icons.add),
          onPressed: enabled ? () => _set(nextProgress(value, 1)) : null,
        ),
      ],
    );
  }
}

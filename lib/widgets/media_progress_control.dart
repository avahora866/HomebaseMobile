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
    final typed = await showDialog<int>(
      context: context,
      builder: (_) => _ProgressDialog(initial: value ?? 0),
    );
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

/// The tap-to-type dialog. Owns its controller so it is disposed only once
/// the dialog (and its exit animation) is gone. Pops with the number, or
/// null on Cancel / barrier dismiss; empty input keeps it open with a message.
class _ProgressDialog extends StatefulWidget {
  final int initial;
  const _ProgressDialog({required this.initial});

  @override
  State<_ProgressDialog> createState() => _ProgressDialogState();
}

class _ProgressDialogState extends State<_ProgressDialog> {
  late final _ctrl = TextEditingController(text: '${widget.initial}');
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final n = int.tryParse(_ctrl.text);
    if (n == null) {
      setState(() => _error = 'Enter a whole number');
      return;
    }
    Navigator.pop(context, n);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Progress'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
        decoration: InputDecoration(errorText: _error),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: _submit, child: const Text('Set')),
      ],
    );
  }
}

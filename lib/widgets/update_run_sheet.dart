import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/media.dart';
import '../providers/media_provider.dart';
import '../theme/app_theme.dart';
import '../utils/media_logic.dart';

/// How often the sheet re-reads the run while it is starting, queued or running.
const updateRunPollInterval = Duration(seconds: 15);

/// Starts the weekly media update now for one type or all, and shows how the
/// last run went. While the sheet is open it polls a running update, and when
/// it finishes reloads the lists it covered.
Future<void> showUpdateRunSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    useSafeArea: true,
    builder: (_) => const UpdateRunSheet(),
  );
}

class UpdateRunSheet extends StatefulWidget {
  const UpdateRunSheet({super.key});

  @override
  State<UpdateRunSheet> createState() => _UpdateRunSheetState();
}

class _UpdateRunSheetState extends State<UpdateRunSheet> {
  late String _choice;
  UpdateRun? _run;
  String? _error;
  bool _starting = false;
  bool _loading = true;
  Timer? _timer;

  MediaProvider get _provider => context.read<MediaProvider>();

  @override
  void initState() {
    super.initState();
    _choice = context.read<MediaProvider>().selectedType ?? 'ALL';
    _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = mounted && (_run?.isActive ?? false) ? Timer(updateRunPollInterval, _refresh) : null;
  }

  /// [keepError]: a failed start's explanation stays visible after this refresh.
  Future<void> _refresh({bool keepError = false}) async {
    final wasActive = _run?.isActive ?? false;
    final (run, error) = await _provider.latestUpdateRun();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (run != null) _run = run;
      if (!keepError) _error = error;
    });
    if (wasActive && run?.status == 'completed') {
      unawaited(_provider.reloadAfterRun(run!.type));
      unawaited(_provider.loadReadyCounts());
    }
    _schedule();
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    final (run, error) = await _provider.startUpdateRun(_choice == 'ALL' ? null : _choice);
    if (!mounted) return;
    setState(() {
      _starting = false;
      if (run != null) _run = run;
      _error = error;
    });
    // A refusal usually means a run is already going: show it.
    if (error != null) {
      await _refresh(keepError: true);
    } else {
      _schedule();
    }
  }

  @override
  Widget build(BuildContext context) {
    final types = context.watch<MediaProvider>().types;
    final labels = {for (final t in types) t.type: t.label};
    final run = _run;
    final active = run?.isActive ?? false;
    final failed = run != null && run.status == 'completed' && run.conclusion != null && run.conclusion != 'success';

    return Material(
      color: AppColors.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 12, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Update from sources', style: AppTypography.heading(16))),
                TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Checks each item for new chapters and details now, instead of waiting for Monday.',
              style: AppTypography.body(13, color: AppColors.ink(0.6)),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              key: const Key('update-run-type'),
              initialValue: _choice,
              decoration: const InputDecoration(labelText: 'Media type', isDense: true),
              items: [
                const DropdownMenuItem(value: 'ALL', child: Text('All types')),
                for (final t in types) DropdownMenuItem(value: t.type, child: Text(t.label)),
              ],
              onChanged: (v) => setState(() => _choice = v ?? 'ALL'),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _starting || active || _loading ? null : _start,
              icon: const Icon(Icons.sync_rounded, size: 18),
              label: Text(_starting ? 'Starting…' : 'Run update'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.accent, foregroundColor: AppColors.bg),
            ),
            const SizedBox(height: 14),
            if (_loading)
              Text('Checking the last run…', style: AppTypography.body(13, color: AppColors.ink(0.55)))
            else if (run != null)
              Row(
                children: [
                  if (active) ...[
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accent),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      'Last run: ${runSummary(run, labels)}',
                      style: AppTypography.body(
                        14,
                        weight: failed ? FontWeight.w600 : FontWeight.w400,
                        color: active ? AppColors.accent : AppColors.ink(failed ? 0.9 : 0.7),
                      ),
                    ),
                  ),
                  if (run.url != null)
                    TextButton(
                      onPressed: () => launchUrl(Uri.parse(run.url!), mode: LaunchMode.externalApplication),
                      child: const Text('GitHub'),
                    ),
                ],
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: AppTypography.body(13, color: AppColors.ink(0.85))),
            ],
          ],
        ),
      ),
    );
  }
}

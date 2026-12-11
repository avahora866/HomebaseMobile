import 'package:flutter/material.dart';
import '../models/media.dart';
import '../theme/app_theme.dart';
import '../utils/media_logic.dart';
import '../widgets/slide_route.dart';

/// Opens the detail screen for [item]; [notice] is shown at its top (used
/// after adding, to say the rest is filled in by the weekly update).
///
/// The single entry point to the detail screen — currently a placeholder.
void openMediaDetail(BuildContext context, MediaItem item, {String? notice}) {
  Navigator.of(context).push(slideRoute(_MediaDetailPlaceholder(item: item, notice: notice)));
}

class _MediaDetailPlaceholder extends StatelessWidget {
  final MediaItem item;
  final String? notice;
  const _MediaDetailPlaceholder({required this.item, this.notice});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: Text(displayName(item) ?? 'Untitled')),
      body: Padding(
        padding: const EdgeInsets.all(18),
        child: notice == null ? null : Text(notice!, style: AppTypography.body(14, color: AppColors.ink(0.65))),
      ),
    );
  }
}

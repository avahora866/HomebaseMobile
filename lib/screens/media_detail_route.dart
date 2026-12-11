import 'package:flutter/material.dart';
import '../models/media.dart';
import '../widgets/slide_route.dart';
import 'media_detail_screen.dart';

/// Opens the detail screen for [item]; [notice] is shown at its top (used
/// after adding, to say the rest is filled in by the weekly update).
///
/// The single entry point to the detail screen.
void openMediaDetail(BuildContext context, MediaItem item, {String? notice}) {
  Navigator.of(context).push(slideRoute(MediaDetailScreen(item: item, notice: notice)));
}

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';

/// The back-arrow header the YouTube screens share, styled like the Media screen's.
class YouTubeHeader extends StatelessWidget {
  final String title;
  final List<Widget> actions;
  const YouTubeHeader({super.key, required this.title, this.actions = const []});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(18, 18, 8, 14),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider, width: 2))),
        child: Row(
          children: [
            GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: AppColors.text),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.heading(17)),
            ),
            ...actions,
          ],
        ),
      );
}

/// A thumbnail that falls back to a plain box when there is no image or it fails to load.
class YouTubeThumb extends StatelessWidget {
  final String? url;
  final double width;
  final IconData placeholder;
  const YouTubeThumb({super.key, required this.url, required this.width, this.placeholder = Icons.play_arrow_rounded});

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: width,
      height: width * 9 / 16,
      color: AppColors.surface,
      alignment: Alignment.center,
      child: Icon(placeholder, color: AppColors.ink(0.4)),
    );
    if (url == null) return box;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.network(url!, width: width, height: width * 9 / 16, fit: BoxFit.cover,
          errorBuilder: (context, error, stack) => box),
    );
  }
}

/// Opens [url] in the YouTube app when installed, else the browser; tells the user if neither works.
Future<void> openVideoUrl(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok) messenger.showSnackBar(const SnackBar(content: Text("Couldn't open YouTube")));
}

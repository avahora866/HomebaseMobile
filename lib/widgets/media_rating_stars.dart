import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import '../theme/app_theme.dart';

String _starsText(double v) => v == v.truncate() ? '${v.toInt()}' : '$v';

/// Five tappable stars. Tapping the left half of a star picks the half
/// rating (unless [wholeStarsOnly]), the right half the whole one; tapping
/// the current value clears it (`onChanged(null)`).
class MediaRatingStars extends StatelessWidget {
  final double? value;
  final bool wholeStarsOnly;
  final bool enabled;
  final ValueChanged<double?> onChanged;

  const MediaRatingStars({
    super.key,
    required this.value,
    required this.wholeStarsOnly,
    required this.onChanged,
    this.enabled = true,
  });

  void _pick(double picked) => onChanged(picked == value ? null : picked);

  @override
  Widget build(BuildContext context) {
    final v = value ?? 0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var n = 1; n <= 5; n++)
          Semantics(
            label: wholeStarsOnly ? 'Rate $n stars' : 'Rate $n stars, or ${n - 0.5} with a tap on the left half',
            button: true,
            enabled: enabled,
            onTap: enabled ? () => _pick(n.toDouble()) : null,
            customSemanticsActions: {
              if (enabled && !wholeStarsOnly)
                CustomSemanticsAction(label: 'Rate ${_starsText(n - 0.5)} stars'): () => _pick(n - 0.5),
            },
            child: ExcludeSemantics(
              child: GestureDetector(
                key: Key('star-$n'),
                behavior: HitTestBehavior.opaque,
                onTapUp: enabled
                    ? (d) => _pick(!wholeStarsOnly && d.localPosition.dx < 20 ? n - 0.5 : n.toDouble())
                    : null,
                child: SizedBox(
                  width: 40,
                  height: 44,
                  child: Icon(
                    v >= n
                        ? Icons.star
                        : (v >= n - 0.5 ? Icons.star_half : Icons.star_border),
                    size: 32,
                    color: enabled ? AppColors.accent : AppColors.ink(0.3),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

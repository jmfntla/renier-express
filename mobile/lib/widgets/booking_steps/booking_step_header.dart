import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';

/// Shared progress header for member and admin booking flows. [step] is zero based.
class BookingStepHeader extends StatelessWidget {
  const BookingStepHeader({
    super.key,
    required this.step,
    required this.titles,
    required this.indicatorKey,
  });

  final int step;
  final List<String> titles;
  final Key indicatorKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TestKeys.semantics(
          indicatorKey,
          Text(
            key: indicatorKey,
            'Step ${step + 1} of ${titles.length}: ${titles[step]}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 8),
        // One segment per step, filled up to and including the current one.
        // The Semantics wrapper is the one LinearProgressIndicator built, so
        // screen readers still hear the same progress value as before.
        Semantics(
          role: SemanticsRole.progressBar,
          minValue: '0',
          maxValue: '100',
          value: '${((step + 1) / titles.length * 100).round()}',
          child: Row(
            children: [
              for (var i = 0; i < titles.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= step ? AppColors.primary : AppColors.border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            for (var i = 0; i < titles.length; i++)
              Text(
                '${i + 1}. ${titles[i]}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: i == step
                      ? AppColors.primary
                      : AppColors.textSecondary,
                  fontWeight: i == step ? FontWeight.w700 : FontWeight.normal,
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

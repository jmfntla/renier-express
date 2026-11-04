import 'package:flutter/material.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';

/// A read-only group with an accessible link back to its editable stage.
class BookingReviewSection extends StatelessWidget {
  const BookingReviewSection({
    super.key,
    required this.title,
    required this.editLabel,
    required this.editKey,
    required this.onEdit,
    required this.children,
  });

  final String title;
  final String editLabel;
  final Key editKey;
  final VoidCallback onEdit;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TestKeys.semantics(
                  editKey,
                  TextButton(
                    key: editKey,
                    onPressed: onEdit,
                    child: Text(editLabel),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: DefaultTextStyle.merge(
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

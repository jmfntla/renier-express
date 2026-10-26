import 'package:flutter/material.dart';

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
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          Align(
            alignment: Alignment.centerLeft,
            child: TestKeys.semantics(
              editKey,
              TextButton(
                key: editKey,
                onPressed: onEdit,
                child: Text(editLabel),
              ),
            ),
          ),
          ...children,
        ],
      ),
    ),
  );
}

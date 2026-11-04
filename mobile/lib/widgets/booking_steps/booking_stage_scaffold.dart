import 'package:flutter/material.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';

/// Keeps stage content scrollable independently of its persistent navigation bar.
/// The caller owns forms, validation, scroll positions and back navigation.
class BookingStageScaffold extends StatelessWidget {
  const BookingStageScaffold({
    super.key,
    required this.header,
    required this.child,
  });

  final Widget header;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      header,
      Expanded(child: child),
    ],
  );
}

/// Lives in Scaffold.bottomNavigationBar so feedback appears above the controls.
class BookingStageNavigation extends StatelessWidget {
  const BookingStageNavigation({
    super.key,
    required this.nextKey,
    required this.nextLabel,
    required this.onNext,
    required this.backKey,
    this.onBack,
  });

  final Key nextKey;
  final String nextLabel;
  final VoidCallback? onNext;
  final Key backKey;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppColors.surface,
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    child: SafeArea(
      top: false,
      minimum: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Row(
          children: [
            if (onBack != null) ...[
              // Both themed buttons have an infinite minimum width, so each
              // needs a finite share of the row before it can lay out.
              Expanded(
                child: TestKeys.semantics(
                  backKey,
                  OutlinedButton(
                    key: backKey,
                    onPressed: onBack,
                    child: const Text('Back'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: TestKeys.semantics(
                nextKey,
                ElevatedButton(
                  key: nextKey,
                  onPressed: onNext,
                  child: Text(nextLabel, textAlign: TextAlign.center),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

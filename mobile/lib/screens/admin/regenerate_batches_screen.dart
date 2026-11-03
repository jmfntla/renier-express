import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/form_screen.dart';

/// The stop-count bounds a batch run uses. 0 means "Auto": no bound is sent
/// and the optimizer decides.
class BatchConstraints {
  const BatchConstraints({
    required this.maxStopsPerBatch,
    required this.minStopsPerBatch,
  });

  final int maxStopsPerBatch;
  final int minStopsPerBatch;
}

/// True when both bounds are explicit (0 means "Auto") and Min is not below
/// Max. Neither stepper rewrites the other any more, so the caller both shows
/// the warning and refuses to submit while this holds.
bool batchConstraintsConflict(int maxStops, int minStops) =>
    maxStops > 0 && minStops > 0 && minStops >= maxStops;

/// Full-screen settings for regenerating the draft batches of one date.
///
/// This used to be a bottom sheet that closed *before* the request went out:
/// a failed regeneration came back as a snackbar over the review, the chosen
/// bounds were gone, and because the drafts had already been discarded the
/// review kept showing batches that no longer existed. Here [onSubmit] runs
/// while the screen is still open; a failure shows in the save bar with every
/// setting intact, and the screen pops with the result only once it succeeds.
class RegenerateBatchesScreen extends ConsumerStatefulWidget {
  const RegenerateBatchesScreen({
    required this.date,
    required this.initialConstraints,
    required this.draftBatchCount,
    required this.availableRiderCount,
    required this.excludedStopCount,
    required this.onSubmit,
    super.key,
  });

  final DateTime date;
  final BatchConstraints initialConstraints;

  /// The drafts the run replaces.
  final int draftBatchCount;

  /// Riders confirmed available before generation; 0 means every rider who
  /// can receive batches is considered.
  final int availableRiderCount;

  /// Stops removed from a batch during review, which the run keeps away from
  /// the batch they came out of.
  final int excludedStopCount;

  /// Discards the drafts and generates again. Throwing keeps the screen open
  /// with the settings intact.
  final Future<BatchGenerationResult> Function(BatchConstraints constraints)
  onSubmit;

  @override
  ConsumerState<RegenerateBatchesScreen> createState() =>
      _RegenerateBatchesScreenState();
}

class _RegenerateBatchesScreenState
    extends ConsumerState<RegenerateBatchesScreen> {
  late int _maxStops;
  late int _minStops;
  bool _busy = false;
  String? _error;

  bool get _hasConflict => batchConstraintsConflict(_maxStops, _minStops);

  bool get _isDirty =>
      _maxStops != widget.initialConstraints.maxStopsPerBatch ||
      _minStops != widget.initialConstraints.minStopsPerBatch;

  @override
  void initState() {
    super.initState();
    _maxStops = widget.initialConstraints.maxStopsPerBatch;
    _minStops = widget.initialConstraints.minStopsPerBatch;
  }

  Future<void> _submit() async {
    if (_busy || _hasConflict) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.onSubmit(
        BatchConstraints(
          maxStopsPerBatch: _maxStops,
          minStopsPerBatch: _minStops,
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = describeError(
          ref,
          error,
          fallback:
              'Could not regenerate the batches. Check your connection and try again.',
        );
      });
    }
  }

  Future<void> _leave() async {
    if (_busy) return;
    if (!_isDirty) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await confirmDiscardChanges(
      context,
      title: 'Discard these settings?',
      message: 'The batch sizes you changed will not be applied.',
    );
    if (discard && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final drafts = widget.draftBatchCount;
    final excluded = widget.excludedStopCount;
    final riders = widget.availableRiderCount;

    return PopScope(
      canPop: !_busy && !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AppShell(
        child: Column(
          children: [
            CenteredTitleBar(
              title: 'Regenerate Batches',
              leading: TestKeys.semantics(
                TestKeys.adminFlowRegenCancel,
                IconButton(
                  key: TestKeys.adminFlowRegenCancel,
                  tooltip: 'Cancel',
                  onPressed: _busy ? null : _leave,
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.lg,
                ),
                children: [
                  Text(
                    drafts == 0
                        ? 'There are no draft batches left, so the stops that '
                              'still need a batch are grouped from scratch.'
                        : 'The $drafts current draft batch${drafts == 1 ? ' is' : 'es are'} '
                              'discarded and the stops are grouped again. Riders '
                              'picked on them are replaced by fresh suggestions.',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FormSection(
                    icon: Icons.tune_rounded,
                    title: 'Stops per batch',
                    children: [
                      BatchConstraintStepper(
                        keyPrefix: 'batch_constraints.max',
                        label: 'Max Stops per Batch',
                        subtitle:
                            'Caps the stops one rider gets. Auto sets no cap.',
                        value: _maxStops,
                        onChanged: _busy
                            ? null
                            : (v) => setState(() => _maxStops = v),
                        min: 0,
                        max: 40,
                        zeroLabel: 'Auto',
                      ),
                      const Divider(height: 22),
                      BatchConstraintStepper(
                        keyPrefix: 'batch_constraints.min',
                        label: 'Min Stops per Batch',
                        subtitle:
                            'Smaller batches merge into a neighbour. Auto keeps them.',
                        value: _minStops,
                        onChanged: _busy
                            ? null
                            : (v) => setState(() => _minStops = v),
                        min: 0,
                        max: 39,
                        zeroLabel: 'Auto',
                        warningText: _hasConflict
                            ? 'Min must be less than Max'
                            : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FormSection(
                    icon: Icons.info_outline_rounded,
                    title: 'Also applied',
                    children: [
                      _AppliedRow(
                        label: 'Batch date',
                        value: formatPhilippineCalendarDate(
                          widget.date,
                          'MMMM d, yyyy',
                        ),
                        helper:
                            'Only stops scheduled on this date are grouped.',
                      ),
                      const Divider(height: 22),
                      _AppliedRow(
                        label: 'Riders',
                        value: riders > 0
                            ? '$riders available'
                            : 'All eligible',
                        helper: riders > 0
                            ? 'Suggestions use the riders you confirmed as available.'
                            : 'Suggestions consider every rider who can take batches.',
                      ),
                      const Divider(height: 22),
                      _AppliedRow(
                        label: 'Removed stops',
                        value: excluded > 0 ? '$excluded' : 'None',
                        helper: excluded > 0
                            ? 'Steered away from the batch they were removed from.'
                            : 'Stops taken out of a batch are steered away from it.',
                      ),
                    ],
                  ),
                ],
              ),
            ),
            FormSaveBar(
              buttonKey: TestKeys.adminFlowRegenConfirm,
              saving: _busy,
              error: _error,
              label: 'Regenerate',
              onPressed: _hasConflict ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

/// A read-only setting the run carries over from the review.
class _AppliedRow extends StatelessWidget {
  const _AppliedRow({
    required this.label,
    required this.value,
    required this.helper,
  });

  final String label;
  final String value;
  final String helper;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                helper,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

/// One stop-count bound with "-" / "+" buttons. Shared by the select-date step
/// of the generate flow and [RegenerateBatchesScreen]; the value pill carries
/// `TestKeys.batchConstraintValue(keyPrefix)` and the buttons
/// `<keyPrefix>.decrement` / `.increment`.
class BatchConstraintStepper extends StatelessWidget {
  const BatchConstraintStepper({
    required this.keyPrefix,
    required this.label,
    this.subtitle,
    required this.value,
    required this.onChanged,
    required this.min,
    required this.max,
    required this.zeroLabel,
    this.warningText,
    super.key,
  });

  final String keyPrefix;
  final String label;
  final String? subtitle;
  final int value;

  /// Null disables both buttons (for example while a request runs).
  final ValueChanged<int>? onChanged;
  final int min;
  final int max;
  final String zeroLabel;
  final String? warningText;

  // Keep a subtitle only when the label does not explain the control behavior.
  bool get _hasSubtitle => subtitle != null;

  @override
  Widget build(BuildContext context) {
    final displayValue = value == 0 ? zeroLabel : '$value';
    final change = onChanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (_hasSubtitle) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _StepperButton(
                  key: ValueKey('$keyPrefix.decrement'),
                  icon: Icons.remove_rounded,
                  onPressed: change != null && value > min
                      ? () => change(value - 1)
                      : null,
                ),
                const SizedBox(width: 4),
                TestKeys.semantics(
                  TestKeys.batchConstraintValue(keyPrefix),
                  Container(
                    key: TestKeys.batchConstraintValue(keyPrefix),
                    width: 52,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: value == 0
                          ? AppColors.surfaceAlt
                          : AppColors.primaryTint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      displayValue,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: value == 0
                            ? AppColors.textSecondary
                            : AppColors.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                _StepperButton(
                  key: ValueKey('$keyPrefix.increment'),
                  icon: Icons.add_rounded,
                  onPressed: change != null && value < max
                      ? () => change(value + 1)
                      : null,
                ),
              ],
            ),
          ],
        ),
        if (warningText != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 13,
                color: AppColors.amber,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  warningText!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppStatusColors.warning,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({required this.icon, this.onPressed, super.key});

  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final isEnabled = onPressed != null;
    final button = InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          // A no-op control has to look like one. surfaceAlt and background sit
          // two shades apart against a white card and the border was shared, so
          // the "-" at the "Auto" bound read as pressable next to its "+".
          color: isEnabled ? AppColors.surfaceAlt : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isEnabled ? AppColors.borderStrong : AppColors.border,
          ),
        ),
        child: Icon(
          icon,
          size: 18,
          color: isEnabled ? AppColors.textPrimary : AppColors.textTertiary,
        ),
      ),
    );

    final buttonKey = key;
    return buttonKey is ValueKey<String>
        ? TestKeys.semantics(buttonKey, button)
        : button;
  }
}

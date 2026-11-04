import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../services/backend_repository.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../utils/validators.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/form_screen.dart';

/// What [MemberReviewScreen] pops with once the decision was saved.
enum MemberReviewOutcome { approved, rejected }

/// Full-screen review of one pending member registration.
///
/// This used to be a bottom sheet with a second sheet stacked on it for the
/// rejection reason. Both closed *before* the request went out, so a failed
/// approve or reject surfaced as a snackbar over the list and the admin had to
/// reopen the review and pick the reason again. The decision now runs here,
/// while the screen is open; it pops only once the server accepted it. The
/// reason picker is a step on this screen rather than another sheet, and
/// Confirm Rejection is still a separate tap from Reject Registration.
class MemberReviewScreen extends ConsumerStatefulWidget {
  const MemberReviewScreen({
    required this.member,
    required this.repository,
    required this.accessToken,
    super.key,
  });

  final AdminMemberSummary member;
  final BackendRepository repository;
  final String accessToken;

  @override
  ConsumerState<MemberReviewScreen> createState() => _MemberReviewScreenState();
}

enum _Decision { approve, reject }

class _MemberReviewScreenState extends ConsumerState<MemberReviewScreen> {
  static const _presetReasons = [
    'ID photo is blurry or unreadable',
    'ID photo does not match registration details',
    'ID document appears expired',
    'Suspected fraudulent or altered document',
    'Incomplete ID — photo cut off or partially covered',
  ];

  final _rejectionSectionKey = GlobalKey();
  final _customController = TextEditingController();

  String? _photoUrl;
  bool _loadingPhoto = true;
  bool _photoExpanded = false;

  /// True once Reject Registration opened the reason step.
  bool _rejecting = false;
  String? _selectedPreset;
  bool _useCustom = false;

  /// Only shown once the admin has typed, so choosing "Other reason" does not
  /// open on an error.
  bool _customEdited = false;

  _Decision? _busy;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchPhoto();
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  Future<void> _fetchPhoto() async {
    final path = widget.member.dcphIdPhotoPath;
    if (path == null || path.isEmpty) {
      setState(() => _loadingPhoto = false);
      return;
    }
    setState(() => _loadingPhoto = true);
    String? url;
    try {
      url = await widget.repository.getMemberDcphPhotoUrl(
        widget.accessToken,
        widget.member.id,
      );
    } catch (_) {
      url = null;
    }
    if (mounted) {
      setState(() {
        _photoUrl = url;
        _loadingPhoto = false;
      });
    }
  }

  String? get _customError {
    if (!_useCustom || !_customEdited) return null;
    return Validators.rejectionReason(_customController.text);
  }

  String? get _effectiveReason {
    if (_useCustom) {
      final text = _customController.text.trim();
      if (Validators.rejectionReason(text) != null) return null;
      return text;
    }
    return _selectedPreset;
  }

  /// True when leaving would throw away a reason the admin picked or typed.
  bool get _isDirty =>
      _rejecting &&
      (_selectedPreset != null || _customController.text.trim().isNotEmpty);

  void _startRejection() {
    setState(() {
      _rejecting = true;
      _error = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final sectionContext = _rejectionSectionKey.currentContext;
      if (sectionContext == null) return;
      Scrollable.ensureVisible(
        sectionContext,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _cancelRejection() {
    FocusScope.of(context).unfocus();
    setState(() {
      _rejecting = false;
      _selectedPreset = null;
      _useCustom = false;
      _customEdited = false;
      _customController.clear();
      _error = null;
    });
  }

  Future<void> _decide(_Decision decision) async {
    if (_busy != null) return;
    final reason = _effectiveReason;
    if (decision == _Decision.reject && reason == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = decision;
      _error = null;
    });
    try {
      if (decision == _Decision.approve) {
        await widget.repository.approveMember(
          widget.accessToken,
          widget.member.id,
        );
      } else {
        await widget.repository.rejectMember(
          widget.accessToken,
          widget.member.id,
          rejectionReason: reason!,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(
        decision == _Decision.approve
            ? MemberReviewOutcome.approved
            : MemberReviewOutcome.rejected,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = null;
        _error = describeError(
          ref,
          error,
          fallback: decision == _Decision.approve
              ? 'Could not approve this registration. Check your connection and try again.'
              : 'Could not reject this registration. Check your connection and try again.',
        );
      });
    }
  }

  Future<void> _leave() async {
    if (_busy != null) return;
    if (!_isDirty) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await confirmDiscardChanges(
      context,
      title: 'Discard this rejection?',
      message: 'The reason you picked will not be sent.',
    );
    if (discard && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final member = widget.member;
    final textTheme = Theme.of(context).textTheme;
    final regDate = DateTime.tryParse(member.createdAt) == null
        ? '-'
        : formatPhilippineRaw(member.createdAt, 'MMM d, yyyy', fallback: '-');

    return PopScope(
      canPop: _busy == null && !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AppShell(
        child: Column(
          children: [
            CenteredTitleBar(
              title: 'Review Registration',
              leading: TestKeys.semantics(
                TestKeys.adminMemberReviewClose,
                IconButton(
                  key: TestKeys.adminMemberReviewClose,
                  tooltip: 'Close',
                  onPressed: _busy != null ? null : _leave,
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  20,
                  AppSpacing.md,
                  20,
                  AppSpacing.lg,
                ),
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: AppStatusColors.warningTint,
                        foregroundColor: AppStatusColors.warning,
                        child: Text(_initials(member.fullName)),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              member.fullName,
                              style: textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Registered $regDate',
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppStatusColors.warningTint,
                        borderRadius: const BorderRadius.all(AppRadii.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.badge_rounded,
                            size: 15,
                            color: AppStatusColors.warning,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Verification method: Diecast Philippines (DCPH) ID photo',
                              style: textTheme.bodySmall?.copyWith(
                                color: AppStatusColors.warning,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FormSection(
                    icon: Icons.badge_rounded,
                    title: 'DCPH ID photo',
                    children: [_buildPhotoSection(context)],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FormSection(
                    icon: Icons.person_outline_rounded,
                    title: 'Applicant Details',
                    children: [
                      _InfoLine(
                        icon: Icons.phone_rounded,
                        text: member.contactNumber,
                      ),
                      const SizedBox(height: 6),
                      _InfoLine(
                        icon: Icons.mail_outline_rounded,
                        text: member.email,
                      ),
                    ],
                  ),
                  if (_rejecting) ...[
                    const SizedBox(height: AppSpacing.md),
                    KeyedSubtree(
                      key: _rejectionSectionKey,
                      child: _buildRejectionSection(context),
                    ),
                  ],
                ],
              ),
            ),
            _rejecting ? _buildRejectBar() : _buildReviewBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewBar() {
    final busy = _busy != null;
    return _DecisionBar(
      error: _error,
      children: [
        TestKeys.semantics(
          TestKeys.adminMemberApproveConfirm,
          FilledButton(
            key: TestKeys.adminMemberApproveConfirm,
            onPressed: busy ? null : () => _decide(_Decision.approve),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              minimumSize: const Size.fromHeight(52),
            ),
            child: _busy == _Decision.approve
                ? const _ButtonSpinner()
                : const Text('Approve Registration'),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        TestKeys.semantics(
          TestKeys.adminMemberRejectConfirm,
          OutlinedButton(
            key: TestKeys.adminMemberRejectConfirm,
            onPressed: busy ? null : _startRejection,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              minimumSize: const Size.fromHeight(52),
            ),
            child: const Text('Reject Registration'),
          ),
        ),
      ],
    );
  }

  Widget _buildRejectBar() {
    final busy = _busy != null;
    final canSubmit = !busy && _effectiveReason != null;
    return _DecisionBar(
      error: _error,
      children: [
        TestKeys.semantics(
          TestKeys.adminConfirmRejection,
          FilledButton(
            key: TestKeys.adminConfirmRejection,
            onPressed: canSubmit ? () => _decide(_Decision.reject) : null,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              minimumSize: const Size.fromHeight(52),
            ),
            child: _busy == _Decision.reject
                ? const _ButtonSpinner()
                : const Text('Confirm Rejection'),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        TestKeys.semantics(
          TestKeys.adminRejectionBack,
          TextButton(
            key: TestKeys.adminRejectionBack,
            onPressed: busy ? null : _cancelRejection,
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(44)),
            child: const Text('Back to review'),
          ),
        ),
      ],
    );
  }

  Widget _buildRejectionSection(BuildContext context) {
    final busy = _busy != null;
    return FormSection(
      icon: Icons.block_rounded,
      title: 'Reject ${widget.member.fullName}?',
      children: [
        Text('Reason sent to applicant', style: fieldLabelStyle(context)),
        const SizedBox(height: AppSpacing.sm),
        for (final reason in _presetReasons)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: TestKeys.semantics(
              TestKeys.adminRejectReason(reason),
              _ReasonOption(
                key: TestKeys.adminRejectReason(reason),
                label: reason,
                selected: _selectedPreset == reason && !_useCustom,
                onTap: busy
                    ? null
                    : () => setState(() {
                        _selectedPreset = reason;
                        _useCustom = false;
                      }),
              ),
            ),
          ),
        TestKeys.semantics(
          TestKeys.adminRejectReasonOther,
          _ReasonOption(
            key: TestKeys.adminRejectReasonOther,
            label: 'Other reason…',
            muted: true,
            selected: _useCustom,
            onTap: busy
                ? null
                : () => setState(() {
                    _useCustom = true;
                    _selectedPreset = null;
                  }),
          ),
        ),
        if (_useCustom) ...[
          const SizedBox(height: 10),
          TestKeys.semantics(
            TestKeys.adminRejectionReasonField,
            TextField(
              key: TestKeys.adminRejectionReasonField,
              controller: _customController,
              enabled: !busy,
              maxLines: 3,
              autofocus: true,
              maxLength: InputRules.rejectionReasonMaxLength,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() => _customEdited = true),
              decoration: InputDecoration(
                hintText: 'Describe the reason for rejection…',
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(AppRadii.sm),
                  borderSide: BorderSide(color: AppColors.border),
                ),
                errorText: _customError,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPhotoSection(BuildContext context) {
    if (_loadingPhoto) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: const BorderRadius.all(AppRadii.md),
        ),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_photoUrl == null) {
      final hasPhoto = widget.member.dcphIdPhotoPath?.isNotEmpty ?? false;
      return Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: const BorderRadius.all(AppRadii.md),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.image_not_supported_rounded,
              size: 32,
              color: AppColors.textTertiary,
            ),
            const SizedBox(height: 8),
            Text(
              hasPhoto
                  ? 'Photo not available'
                  : 'No ID photo submitted. Go back to the member list.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            // The old sheet said "pull to refresh", which it never supported.
            if (hasPhoto) ...[
              Text(
                "We couldn't load the ID photo. Tap Try again.",
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textTertiary),
              ),
              TextButton.icon(
                onPressed: _fetchPhoto,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try again'),
              ),
            ],
          ],
        ),
      );
    }

    return TestKeys.semantics(
      TestKeys.adminMemberReviewPhoto,
      GestureDetector(
        key: TestKeys.adminMemberReviewPhoto,
        onTap: () => setState(() => _photoExpanded = !_photoExpanded),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
          height: _photoExpanded ? 340 : 200,
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.all(AppRadii.md),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.network(
                _photoUrl!,
                fit: BoxFit.cover,
                loadingBuilder: (_, child, progress) {
                  if (progress == null) return child;
                  return Container(
                    color: AppColors.surfaceAlt,
                    child: const Center(child: CircularProgressIndicator()),
                  );
                },
                errorBuilder: (context, error, stack) => Container(
                  color: AppColors.surfaceAlt,
                  child: Center(
                    child: Text(
                      "We couldn't load the ID photo. Go back and open it again.",
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.ink.withValues(alpha: 0.72),
                    borderRadius: const BorderRadius.all(AppRadii.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _photoExpanded
                            ? Icons.zoom_out_rounded
                            : Icons.zoom_in_rounded,
                        size: 14,
                        color: AppColors.surface,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _photoExpanded ? 'Tap to shrink' : 'Tap to expand',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.surface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The pinned decision buttons. [FormSaveBar] holds one button; a review has
/// two (approve or reject, then confirm or back), so this mirrors its frame.
class _DecisionBar extends StatelessWidget {
  const _DecisionBar({required this.error, required this.children});

  final String? error;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, AppSpacing.md, 20, AppSpacing.md),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error != null) ...[
              FormErrorBanner(message: error!),
              const SizedBox(height: AppSpacing.sm),
            ],
            ...children,
          ],
        ),
      ),
    );
  }
}

class _ButtonSpinner extends StatelessWidget {
  const _ButtonSpinner();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
  }
}

class _ReasonOption extends StatelessWidget {
  const _ReasonOption({
    required this.label,
    required this.selected,
    required this.onTap,
    this.muted = false,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  /// "Other reason" reads as a prompt rather than a reason.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.all(AppRadii.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.primaryTint : AppColors.surfaceAlt,
          borderRadius: const BorderRadius.all(AppRadii.sm),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 18,
              color: selected ? AppColors.primary : AppColors.textTertiary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: muted ? AppColors.textSecondary : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.textTertiary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
}

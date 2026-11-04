import '../../config/test_keys.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../utils/simulated_clock.dart';
import '../../widgets/app_ui.dart';

/// Every invite code the admins have generated, live and expired, with whether
/// it was used and by whom. The backend decides the status at read time, so a
/// code that simply ran out its 20 minutes shows as expired here without
/// anything having written to it.
class AdminInviteCodesScreen extends ConsumerStatefulWidget {
  const AdminInviteCodesScreen({super.key});

  @override
  ConsumerState<AdminInviteCodesScreen> createState() =>
      _AdminInviteCodesScreenState();
}

enum _InviteFilter { all, active, used, expired }

class _AdminInviteCodesScreenState
    extends ConsumerState<AdminInviteCodesScreen> {
  late Future<List<InviteCodeSummary>> _future;
  _InviteFilter _filter = _InviteFilter.all;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _future = _load();
    // Active codes expire on a 20-minute clock. Re-render once a second so the
    // countdown ticks down and a code flips to "Expired" without a manual pull.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  // `async` so a missing token surfaces as a failed Future the
  // FutureBuilder can render, rather than throwing synchronously out of
  // initState/setState.
  Future<List<InviteCodeSummary>> _load({bool forceRefresh = false}) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      throw StateError('Your session has expired. Please sign in again.');
    }
    return ref
        .read(backendRepositoryProvider)
        .inviteCodes(token, forceRefresh: forceRefresh);
  }

  Future<void> _refresh() async {
    // Block body, not `=> _future = ...`: an arrow closure returns
    // the assignment's value, and setState rejects a callback that
    // returns a Future.
    setState(() {
      _future = _load(forceRefresh: true);
    });
    await _future;
  }

  void _copy(String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Invite code copied to clipboard')),
    );
  }

  /// A code the backend called active can still run out its clock while this
  /// screen is open, so the expiry is re-checked locally on every tick.
  bool _isLive(InviteCodeSummary invite) {
    if (!invite.isActive) {
      return false;
    }
    final expiresAt = DateTime.tryParse(invite.expiresAt);
    return expiresAt == null || expiresAt.isAfter(SimulatedClock.now());
  }

  List<InviteCodeSummary> _visible(List<InviteCodeSummary> all) {
    return switch (_filter) {
      _InviteFilter.all => all,
      _InviteFilter.active => all.where(_isLive).toList(),
      _InviteFilter.used => all.where((item) => item.isUsed).toList(),
      _InviteFilter.expired =>
        all
            .where(
              (item) => item.isExpired || (item.isActive && !_isLive(item)),
            )
            .toList(),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Invite Codes')),
      body: SafeArea(
        top: false,
        child: FutureBuilder<List<InviteCodeSummary>>(
          future: _future,
          builder: (context, snapshot) {
            final all = snapshot.data ?? const <InviteCodeSummary>[];
            final visible = _visible(all);

            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                children: [
                  if (snapshot.connectionState == ConnectionState.waiting)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 64),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (snapshot.hasError)
                    TestKeys.semantics(
                      TestKeys.adminInviteError,
                      EmptyStateCard(
                        key: TestKeys.adminInviteError,
                        icon: Icons.error_outline_rounded,
                        title:
                            "We couldn't load invite codes. Go back and open this screen again.",
                        message: describeError(ref, snapshot.error),
                      ),
                    )
                  else ...[
                    _SummaryRow(
                      live: all.where(_isLive).length,
                      used: all.where((item) => item.isUsed).length,
                      expired: all
                          .where(
                            (item) =>
                                item.isExpired ||
                                (item.isActive && !_isLive(item)),
                          )
                          .length,
                    ),
                    const SizedBox(height: 14),
                    _FilterBar(
                      selected: _filter,
                      onChanged: (value) => setState(() => _filter = value),
                    ),
                    const SizedBox(height: 14),
                    if (visible.isEmpty)
                      TestKeys.semantics(
                        TestKeys.adminInviteEmpty,
                        EmptyStateCard(
                          key: TestKeys.adminInviteEmpty,
                          icon: Icons.person_add_alt_1_rounded,
                          title: all.isEmpty
                              ? 'No invite codes yet'
                              : 'Nothing in this filter',
                          message: all.isEmpty
                              ? 'Create a code from Home to invite a member without a Diecast Philippines (DCPH) ID.'
                              : 'No invite codes match the selected status. Choose a different status.',
                        ),
                      )
                    else
                      ...visible.map(
                        (invite) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _InviteCodeCard(
                            invite: invite,
                            isLive: _isLive(invite),
                            onCopy: () => _copy(invite.code),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.live,
    required this.used,
    required this.expired,
  });

  final int live;
  final int used;
  final int expired;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TestKeys.semantics(
            TestKeys.adminInviteStatPending,
            StatTile(
              key: TestKeys.adminInviteStatPending,
              label: 'Live',
              value: '$live',
              icon: Icons.timer_rounded,
              accent: AppStatusColors.success,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TestKeys.semantics(
            TestKeys.adminInviteStatUsed,
            StatTile(
              key: TestKeys.adminInviteStatUsed,
              label: 'Used',
              value: '$used',
              icon: Icons.how_to_reg_rounded,
              accent: AppStatusColors.confirmed,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TestKeys.semantics(
            TestKeys.adminInviteStatExpired,
            StatTile(
              key: TestKeys.adminInviteStatExpired,
              label: 'Expired',
              value: '$expired',
              icon: Icons.timer_off_rounded,
              accent: AppStatusColors.neutral,
            ),
          ),
        ),
      ],
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.selected, required this.onChanged});

  final _InviteFilter selected;
  final ValueChanged<_InviteFilter> onChanged;

  static const _labels = {
    _InviteFilter.all: 'All',
    _InviteFilter.active: 'Live',
    _InviteFilter.used: 'Used',
    _InviteFilter.expired: 'Expired',
  };

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final entry in _labels.entries) ...[
            TestKeys.semantics(
              TestKeys.adminInviteFilter(entry.value),
              ChoiceChip(
                key: TestKeys.adminInviteFilter(entry.value),
                label: Text(entry.value),
                backgroundColor: AppColors.surface,
                selectedColor: AppColors.primaryTint,
                checkmarkColor: AppColors.primary,
                side: const BorderSide(color: AppColors.border),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(AppRadii.pill),
                ),
                labelStyle: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
                selected: selected == entry.key,
                onSelected: (_) => onChanged(entry.key),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _InviteCodeCard extends StatelessWidget {
  const _InviteCodeCard({
    required this.invite,
    required this.isLive,
    required this.onCopy,
  });

  final InviteCodeSummary invite;
  final bool isLive;
  final VoidCallback onCopy;

  String get _remainingLabel {
    final expiresAt = DateTime.tryParse(invite.expiresAt);
    if (expiresAt == null) {
      return 'Live';
    }
    final remaining = expiresAt.difference(SimulatedClock.now());
    if (remaining.isNegative) {
      return 'Expired';
    }
    final minutes = remaining.inMinutes;
    final seconds = remaining.inSeconds % 60;
    return 'Expires in $minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final used = invite.isUsed;
    final struckThrough = !used && !isLive;

    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  invite.code,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontFamily: 'monospace',
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w700,
                    color: struckThrough ? AppColors.textTertiary : null,
                    decoration: struckThrough
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (used)
                const InfoPill(
                  label: 'Used',
                  icon: Icons.how_to_reg_rounded,
                  backgroundColor: AppStatusColors.confirmedTint,
                  foregroundColor: AppStatusColors.confirmed,
                )
              else if (isLive)
                const InfoPill(
                  label: 'Live',
                  icon: Icons.timer_rounded,
                  backgroundColor: AppStatusColors.successTint,
                  foregroundColor: AppStatusColors.success,
                )
              else
                const InfoPill(
                  label: 'Expired',
                  icon: Icons.timer_off_rounded,
                  backgroundColor: AppStatusColors.neutralTint,
                  foregroundColor: AppStatusColors.neutral,
                ),
              if (isLive)
                TestKeys.semantics(
                  TestKeys.adminInviteCopy(invite.id),
                  IconButton(
                    key: TestKeys.adminInviteCopy(invite.id),
                    onPressed: onCopy,
                    tooltip: 'Copy code',
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _DetailLine(
            icon: Icons.event_available_rounded,
            text:
                'Created ${formatPhilippineRaw(invite.createdAt, 'MMM d, y h:mm a', fallback: 'recently')}'
                '${invite.createdByName != null ? ' by ${invite.createdByName}' : ''}',
          ),
          if (used) ...[
            const SizedBox(height: 4),
            _DetailLine(
              icon: Icons.person_outline_rounded,
              text:
                  'Used by ${invite.usedByName ?? 'a new member'} on '
                  '${formatPhilippineRaw(invite.usedAt, 'MMM d, y h:mm a', fallback: 'an unknown date')}',
            ),
          ] else ...[
            const SizedBox(height: 4),
            _DetailLine(
              icon: isLive ? Icons.timer_rounded : Icons.timer_off_rounded,
              text: isLive
                  ? '$_remainingLabel — unused'
                  : 'Expired ${formatPhilippineRaw(invite.expiresAt, 'MMM d, y h:mm a', fallback: '')} — never used',
              accent: isLive ? AppStatusColors.success : AppColors.textTertiary,
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({
    required this.icon,
    required this.text,
    this.accent = AppColors.textSecondary,
  });

  final IconData icon;
  final String text;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: accent),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: accent),
          ),
        ),
      ],
    );
  }
}

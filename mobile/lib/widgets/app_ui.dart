import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:google_fonts/google_fonts.dart';

import '../config/design_tokens.dart';
import '../config/test_keys.dart';

class AppShell extends StatelessWidget {
  const AppShell({
    required this.child,
    super.key,
    this.bottomNavigationBar,
    this.floatingActionButton,
  });

  final Widget child;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: bottomNavigationBar,
      body: SafeArea(child: child),
    );
  }
}

class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.tint,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: tint ?? AppColors.surface,
        borderRadius: const BorderRadius.all(AppRadii.md),
        border: Border.all(color: borderColor ?? AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 12,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class DashboardBrandBar extends StatelessWidget {
  const DashboardBrandBar({
    super.key,
    this.trailing,
    this.title = 'Renier Express',
  });

  final Widget? trailing;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      color: AppColors.background,
      child: Row(
        children: [
          Text(
            title,
            style: GoogleFonts.geist(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
          const Spacer(),
          trailing ?? const SizedBox.shrink(),
        ],
      ),
    );
  }
}

class NotificationBellButton extends StatelessWidget {
  const NotificationBellButton({
    super.key,
    this.onPressed,
    this.hasUnread = false,
  });

  final VoidCallback? onPressed;
  final bool hasUnread;

  @override
  Widget build(BuildContext context) {
    return TestKeys.semantics(
      const ValueKey('notifications.bell'),
      IconButton(
        key: const ValueKey('notifications.bell'),
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: AppColors.surface,
          side: const BorderSide(color: AppColors.border),
          minimumSize: const Size(40, 40),
          maximumSize: const Size(40, 40),
          padding: EdgeInsets.zero,
        ),
        icon: Stack(
          clipBehavior: Clip.none,
          children: [
            const Icon(
              LucideIcons.bell,
              size: 20,
              color: AppColors.textPrimary,
            ),
            if (hasUnread)
              const Positioned(
                right: -1,
                top: -1,
                child: CircleAvatar(
                  radius: 4,
                  backgroundColor: AppColors.primary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class BrandHeader extends StatelessWidget {
  const BrandHeader({
    required this.subtitle,
    super.key,
    this.title = 'Renier Express',
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const WordmarkLogo(),
        const SizedBox(height: AppSpacing.md),
        Text(
          title,
          style: GoogleFonts.geist(
            fontSize: 18,
            height: 1.1,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

class WordmarkLogo extends StatelessWidget {
  const WordmarkLogo({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.electric_moped_rounded,
          size: compact ? 28 : 44,
          color: AppColors.primary,
        ),
        const SizedBox(width: 8),
        Text(
          'Renier\nExpress',
          style: GoogleFonts.geist(
            height: 0.9,
            fontSize: compact ? 18 : 22,
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        ),
      ],
    );
  }
}

class AuthHeader extends StatelessWidget {
  const AuthHeader({
    required this.subtitle,
    super.key,
    this.footer,
    this.useCircleMark = false,
  });

  final String subtitle;
  final String? footer;
  final bool useCircleMark;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (useCircleMark)
          Container(
            width: 78,
            height: 78,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              'RE',
              style: GoogleFonts.geist(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
          )
        else
          const WordmarkLogo(),
        const SizedBox(height: 14),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
        ),
        if (footer != null) ...[
          const SizedBox(height: 6),
          Text(
            footer!,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textTertiary),
          ),
        ],
      ],
    );
  }
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.small = false});

  final bool small;

  @override
  Widget build(BuildContext context) {
    final size = small ? 48.0 : 72.0;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(small ? 16 : 22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primaryPressed],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33D33F49),
            blurRadius: 20,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: small ? 11 : 16,
            top: small ? 14 : 20,
            child: Container(
              width: small ? 16 : 22,
              height: small ? 16 : 22,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
          Positioned(
            right: small ? 11 : 16,
            top: small ? 14 : 20,
            child: Container(
              width: small ? 14 : 18,
              height: small ? 28 : 36,
              decoration: BoxDecoration(
                color: const Color(0xFFFEE6E7),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          Positioned(
            bottom: small ? 11 : 16,
            child: Container(
              width: small ? 24 : 34,
              height: small ? 8 : 10,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F2),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AppTopBar extends StatelessWidget {
  const AppTopBar({
    required this.title,
    super.key,
    this.subtitle,
    this.leading,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: leading == null
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.geist(
                    fontSize: 20,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class CenteredTitleBar extends StatelessWidget {
  const CenteredTitleBar({
    required this.title,
    super.key,
    this.leading,
    this.trailing,
    this.leadingWidth = 56,
    this.trailingWidth,
    this.edgePadding = 4,
    this.titleGap = 12,
  });

  final String title;
  final Widget? leading;
  final Widget? trailing;
  final double leadingWidth;
  final double? trailingWidth;
  final double edgePadding;
  final double titleGap;

  @override
  Widget build(BuildContext context) {
    final resolvedLeadingWidth = leading == null ? 0.0 : leadingWidth;
    final resolvedTrailingWidth = trailing == null
        ? 0.0
        : (trailingWidth ?? 56.0);
    final reservedSideWidth = math.max(
      resolvedLeadingWidth,
      resolvedTrailingWidth,
    );

    return Container(
      width: double.infinity,
      height: 56,
      padding: EdgeInsets.symmetric(horizontal: edgePadding + 12),
      color: AppColors.background,
      // Back/close/action icons in the bar render as white circles, whichever
      // screen supplied them.
      child: IconButtonTheme(
        data: IconButtonThemeData(
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.textPrimary,
            side: const BorderSide(color: AppColors.border),
            minimumSize: const Size(40, 40),
            maximumSize: const Size(40, 40),
            padding: EdgeInsets.zero,
            iconSize: 20,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: reservedSideWidth + titleGap,
              ),
              child: Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.geist(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Positioned.fill(
              child: Row(
                children: [
                  if (leading != null)
                    SizedBox(
                      width: resolvedLeadingWidth,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: leading,
                      ),
                    ),
                  const Spacer(),
                  if (trailing != null)
                    SizedBox(
                      width: resolvedTrailingWidth,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: trailing,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StopCountSummary extends StatelessWidget {
  const StopCountSummary({
    required this.totalStops,
    required this.pickupCount,
    required this.deliveryCount,
    required this.accentColor,
    super.key,
    this.inlineBreakdown = false,
    this.showBreakdownLabels = true,
  });

  final int totalStops;
  final int pickupCount;
  final int deliveryCount;
  final Color accentColor;
  final bool inlineBreakdown;
  final bool showBreakdownLabels;

  @override
  Widget build(BuildContext context) {
    final hasBreakdown = pickupCount > 0 || deliveryCount > 0;
    final totalText = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          '$totalStops',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            color: accentColor,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(width: 6),
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Text(
            'stops',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      ],
    );

    final compactBreakdown = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (pickupCount > 0)
          Text(
            '$pickupCount',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: AppColors.accent,
              fontWeight: FontWeight.w700,
            ),
          ),
        if (pickupCount > 0 && deliveryCount > 0)
          Text(
            '  |  ',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: AppColors.textTertiary,
              fontWeight: FontWeight.w600,
            ),
          ),
        if (deliveryCount > 0)
          Text(
            '$deliveryCount',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );

    final breakdown = showBreakdownLabels
        ? Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              if (pickupCount > 0)
                InfoPill(
                  label: '$pickupCount ${_pluralize(pickupCount, 'pickup')}',
                  backgroundColor: AppColors.accentTint,
                  foregroundColor: AppColors.accent,
                ),
              if (deliveryCount > 0)
                InfoPill(
                  label:
                      '$deliveryCount ${_pluralize(deliveryCount, 'delivery')}',
                  backgroundColor: AppColors.primaryTint,
                  foregroundColor: AppColors.primary,
                ),
            ],
          )
        : compactBreakdown;

    if (inlineBreakdown && hasBreakdown) {
      return Wrap(
        spacing: 18,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.end,
        children: [totalText, breakdown],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!hasBreakdown || constraints.maxWidth < 340) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              totalText,
              if (hasBreakdown) ...[const SizedBox(height: 10), breakdown],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: totalText),
            const SizedBox(width: 12),
            Flexible(
              child: Align(alignment: Alignment.centerRight, child: breakdown),
            ),
          ],
        );
      },
    );
  }
}

String _pluralize(int count, String singular) {
  return count == 1 ? singular : '${singular}s';
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    required this.title,
    super.key,
    this.actionLabel,
    this.onActionTap,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onActionTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.geist(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        if (actionLabel != null && onActionTap != null)
          TextButton(onPressed: onActionTap, child: Text(actionLabel!)),
      ],
    );
  }
}

class InfoPill extends StatelessWidget {
  const InfoPill({
    required this.label,
    super.key,
    this.backgroundColor = AppColors.primaryTint,
    this.foregroundColor = AppColors.primary,
    this.icon,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: const BorderRadius.all(AppRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foregroundColor),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: foregroundColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Feedback snackbars in the status vocabulary rather than the default dark
/// slab, which said the same thing whether a booking was created or a save had
/// failed. Colour plus an icon, so the outcome is readable without either one
/// on its own.
///
/// Both take the messenger rather than reading it here when the caller already
/// captured one before an await -- most of the call sites do, because the
/// context can be gone by the time the request comes back.
void showErrorSnackBar(BuildContext context, String message) {
  showErrorSnackBarOn(ScaffoldMessenger.of(context), message);
}

void showSuccessSnackBar(BuildContext context, String message) {
  showSuccessSnackBarOn(ScaffoldMessenger.of(context), message);
}

void showErrorSnackBarOn(ScaffoldMessengerState messenger, String message) {
  messenger.showSnackBar(
    _statusSnackBar(
      message,
      LucideIcons.octagonAlert,
      AppStatusColors.error,
      AppStatusColors.errorTint,
    ),
  );
}

void showSuccessSnackBarOn(ScaffoldMessengerState messenger, String message) {
  messenger.showSnackBar(
    _statusSnackBar(
      message,
      LucideIcons.circleCheck,
      AppStatusColors.success,
      AppStatusColors.successTint,
    ),
  );
}

SnackBar _statusSnackBar(
  String message,
  IconData icon,
  Color foreground,
  Color background,
) {
  return SnackBar(
    backgroundColor: background,
    behavior: SnackBarBehavior.floating,
    // The tint is pale, so the default elevation shadow is what separates it
    // from the surface underneath.
    content: Row(
      children: [
        Icon(icon, size: 20, color: foreground),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            message,
            style: GoogleFonts.geist(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: foreground,
            ),
          ),
        ),
      ],
    ),
  );
}

class StatTile extends StatelessWidget {
  const StatTile({
    required this.label,
    required this.value,
    required this.icon,
    super.key,
    this.accent = AppColors.primary,
    this.subLabel,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final String? subLabel;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(
            icon: icon,
            color: accent,
            background: accent.withValues(alpha: 0.12),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: GoogleFonts.geist(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          if (subLabel != null) ...[
            const SizedBox(height: 4),
            Text(
              subLabel!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

class EmptyStateCard extends StatelessWidget {
  const EmptyStateCard({
    required this.icon,
    required this.title,
    required this.message,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        // Fill the parent's width. Inside a Column that aligns its children to
        // the start, the card would otherwise shrink to the width of its own
        // text and sit narrower than the cards stacked above it.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: IconTile(icon: icon, size: 52)),
          const SizedBox(height: AppSpacing.sm),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.geist(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class AppNavBar extends StatelessWidget {
  const AppNavBar({
    required this.items,
    required this.currentIndex,
    required this.onTap,
    super.key,
  });

  final List<AppNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    // The app draws edge to edge, so the bar's own 12px of breathing room has to
    // clear the gesture/navigation bar as well or the labels sit underneath it.
    // `padding` (not `viewPadding`) so the inset drops to zero when the keyboard
    // covers the system bar.
    final systemBottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(8, 8, 8, 12 + systemBottomInset),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          for (var index = 0; index < items.length; index++)
            Expanded(
              child: TestKeys.semantics(
                TestKeys.navItem(items[index].label),
                InkWell(
                  key: TestKeys.navItem(items[index].label),
                  onTap: () => onTap(index),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 4),
                        Icon(
                          items[index].icon,
                          color: index == currentIndex
                              ? AppColors.primary
                              : AppColors.textSecondary,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          items[index].label,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: index == currentIndex
                                    ? AppColors.primary
                                    : AppColors.textSecondary,
                                fontWeight: index == currentIndex
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class AppNavItem {
  const AppNavItem({required this.icon, required this.label});

  final IconData icon;
  final String label;
}

Future<bool> showAppConfirmationDialog({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AppConfirmationDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
    ),
  );
  return result ?? false;
}

class AppConfirmationDialog extends StatelessWidget {
  const AppConfirmationDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    super.key,
    this.cancelLabel = 'Cancel',
    this.destructive = false,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(title),
      content: Text(message),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 22),
      // One bottom action row: cancel, then confirm, clustered at the trailing
      // edge the way a Material dialog reads. `actions` is laid out by
      // AlertDialog's own OverflowBar, so a pair of labels too wide for one
      // line (e.g. "Cancel" + "Mark All as Arrived at Hub") stacks instead of
      // overflowing; `VerticalDirection.up` puts the confirm button on top when
      // it does. Both buttons need a finite `minimumSize` width — the theme's
      // `Size.fromHeight` defaults are infinitely wide and cannot be measured
      // inside the row.
      actionsAlignment: MainAxisAlignment.end,
      actionsOverflowAlignment: OverflowBarAlignment.end,
      actionsOverflowDirection: VerticalDirection.up,
      actionsOverflowButtonSpacing: 8,
      actions: [
        TestKeys.semantics(
          const ValueKey('dialog.cancel'),
          TextButton(
            key: const ValueKey('dialog.cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            style: TextButton.styleFrom(
              minimumSize: const Size(88, 48),
              foregroundColor: AppColors.textSecondary,
            ),
            child: Text(cancelLabel),
          ),
        ),
        TestKeys.semantics(
          const ValueKey('dialog.confirm'),
          ElevatedButton(
            key: const ValueKey('dialog.confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(88, 48),
              // The palette has no danger colour distinct from the brand red,
              // so a destructive confirm pins the primary red explicitly and a
              // non-destructive one takes the ordinary theme button. They
              // resolve to the same fill today; the flag stays meaningful so a
              // dedicated danger token only has to be swapped in here.
              backgroundColor: destructive ? AppColors.primary : null,
            ),
            child: Text(confirmLabel),
          ),
        ),
      ],
    );
  }
}

class MapControlButton extends StatelessWidget {
  const MapControlButton({
    required this.icon,
    required this.onTap,
    super.key,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? '',
      child: SizedBox.square(
        dimension: 40,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: const [
              BoxShadow(
                color: Color(0x26000000),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Center(
                child: Icon(icon, size: 20, color: AppColors.textPrimary),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A rounded square holding one icon: the design's marker for an action or a
/// list row. Brand red on its tint by default; pass [color]/[background] for a
/// neutral or status tone.
class IconTile extends StatelessWidget {
  const IconTile({
    required this.icon,
    super.key,
    this.color = AppColors.primary,
    this.background = AppColors.primaryTint,
    this.size = 40,
  });

  /// Neutral tile for list rows: ink icon on the light grey tile.
  const IconTile.neutral({required this.icon, super.key, this.size = 40})
    : color = AppColors.textPrimary,
      background = AppColors.surfaceAlt;

  final IconData icon;
  final Color color;
  final Color background;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(size / 4),
      ),
      child: Icon(icon, color: color, size: size * 0.5),
    );
  }
}

/// White circular back button used at the top of pushed screens.
class CircleBackButton extends StatelessWidget {
  const CircleBackButton({
    required this.onPressed,
    super.key,
    this.icon = LucideIcons.arrowLeft,
    this.tooltip = 'Back',
  });

  final VoidCallback? onPressed;
  final IconData icon;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      style: IconButton.styleFrom(
        backgroundColor: AppColors.surface,
        side: const BorderSide(color: AppColors.border),
        minimumSize: const Size(40, 40),
        maximumSize: const Size(40, 40),
        padding: EdgeInsets.zero,
      ),
      icon: Icon(icon, size: 20, color: AppColors.textPrimary),
    );
  }
}

/// Small bold label above a value or block ("PICKUP", "STEP 1 OF 4"). The text
/// is shown as given -- callers keep their existing wording and case.
class EyebrowText extends StatelessWidget {
  const EyebrowText(
    this.text, {
    super.key,
    this.color = AppColors.textSecondary,
  });

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.geist(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.4,
        color: color,
      ),
    );
  }
}

/// Section heading inside a form ("Pickup Details"): brand red, so a long form
/// reads as named chunks.
class FormSectionTitle extends StatelessWidget {
  const FormSectionTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: GoogleFonts.geist(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: AppColors.primary,
      ),
    );
  }
}

/// A white row card: leading tile, title and subtitle, optional trailing.
class ListRowCard extends StatelessWidget {
  const ListRowCard({
    required this.title,
    super.key,
    this.leading,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: padding,
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                DefaultTextStyle.merge(
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                  child: title,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  DefaultTextStyle.merge(
                    style: Theme.of(context).textTheme.bodySmall,
                    child: subtitle!,
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
    return Material(
      color: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(AppRadii.md),
        side: BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

/// Square-ish action card: icon tile, bold title, one-line subtitle.
class QuickActionTile extends StatelessWidget {
  const QuickActionTile({
    required this.icon,
    required this.title,
    required this.onTap,
    super.key,
    this.subtitle,
    this.iconColor = AppColors.primary,
    this.iconBackground = AppColors.primaryTint,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color iconColor;
  final Color iconBackground;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(AppRadii.md),
        side: BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconTile(
                icon: icon,
                size: 36,
                color: iconColor,
                background: iconBackground,
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: GoogleFonts.geist(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum AlertTone { error, warning, info, success }

/// Tinted callout with a matching border: special instructions, warnings,
/// inline errors.
class AlertCard extends StatelessWidget {
  const AlertCard({
    required this.child,
    super.key,
    this.tone = AlertTone.error,
    this.title,
    this.icon,
  });

  final Widget child;
  final AlertTone tone;
  final String? title;
  final IconData? icon;

  (Color, Color) get _colors => switch (tone) {
    AlertTone.error => (AppColors.primary, AppColors.primaryTint),
    AlertTone.warning => (AppStatusColors.warning, AppStatusColors.warningTint),
    AlertTone.info => (
      AppStatusColors.confirmed,
      AppStatusColors.confirmedTint,
    ),
    AlertTone.success => (AppStatusColors.success, AppStatusColors.successTint),
  };

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = _colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.all(AppRadii.sm),
        border: Border.all(color: fg.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  EyebrowText(title!, color: fg),
                  const SizedBox(height: 4),
                ],
                DefaultTextStyle.merge(
                  style: TextStyle(color: fg, height: 1.35),
                  child: child,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Deep navy card for the one figure a screen is about (rider's run).
class HeroCard extends StatelessWidget {
  const HeroCard({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.all(18),
    this.color = AppColors.ink,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.all(AppRadii.md),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: IconTheme.merge(
          data: const IconThemeData(color: Colors.white),
          child: child,
        ),
      ),
    );
  }
}

/// Numbered circle for a stop's position in a route.
class SequenceBadge extends StatelessWidget {
  const SequenceBadge({
    required this.label,
    super.key,
    this.color = AppColors.ink,
    this.size = 30,
  });

  final String label;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(
        label,
        style: GoogleFonts.geist(
          fontSize: size * 0.42,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// White bar pinned under a screen's content for its primary action(s).
class BottomActionBar extends StatelessWidget {
  const BottomActionBar({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: child,
    );
  }
}

/// Initials in a tinted circle. Never fetches a photo: headers use this so a
/// reskin adds no network calls.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({required this.name, super.key, this.size = 40});

  final String name;
  final double size;

  String get _initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final last = parts.length > 1 ? parts.last[0] : '';
    return (first + last).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    // Decoration only: the name is already read out beside it, and the
    // screens it replaced announced no avatar.
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: AppColors.primaryTint,
          shape: BoxShape.circle,
        ),
        child: Text(
          _initials,
          style: GoogleFonts.geist(
            fontSize: size * 0.38,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}

/// Coloured dot + label + value lines: one end of a pickup/delivery pair.
class TimelineStop extends StatelessWidget {
  const TimelineStop({
    required this.label,
    required this.children,
    super.key,
    this.dotColor = AppColors.primary,
  });

  final String label;
  final List<Widget> children;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EyebrowText(label),
              const SizedBox(height: 4),
              ...children,
            ],
          ),
        ),
      ],
    );
  }
}

/// Top of a home tab: initials avatar, the greeting, an optional subtitle and
/// a trailing action (the bell). Sits on the canvas -- no bar behind it.
class GreetingHeader extends StatelessWidget {
  const GreetingHeader({
    required this.name,
    required this.greeting,
    super.key,
    this.eyebrow,
    this.subtitle,
    this.trailing,
    this.avatar,
  });

  /// Replaces the monogram, e.g. with a profile photo that falls back to it.
  final Widget? avatar;

  /// Small brand line above the greeting ("Renier Express"). The bar this
  /// header replaced showed the wordmark, so the homes keep it here.
  final String? eyebrow;

  /// Full name, used only for the avatar's initials.
  final String name;
  final String greeting;
  final Widget? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    // Avatar, title block and bell share one row centred on each other; the
    // subtitle runs underneath, aligned with the text and under the bell, so
    // a long date line never squeezes beside the bell.
    const avatarSize = 44.0;
    const gap = 12.0;
    return Container(
      color: AppColors.background,
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              avatar ?? InitialsAvatar(name: name, size: avatarSize),
              const SizedBox(width: gap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (eyebrow != null)
                      Text(
                        eyebrow!,
                        style: GoogleFonts.geist(
                          fontSize: 12,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                          color: AppColors.primary,
                        ),
                      ),
                    Text(
                      greeting,
                      style: GoogleFonts.geist(
                        fontSize: 19,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: gap), trailing!],
            ],
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(left: avatarSize + gap, top: 4),
              child: DefaultTextStyle.merge(
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
                child: subtitle!,
              ),
            ),
        ],
      ),
    );
  }
}

/// Label above a form field: small, semibold, secondary ink.
TextStyle? fieldLabelStyle(BuildContext context) =>
    Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      color: AppColors.textSecondary,
    );

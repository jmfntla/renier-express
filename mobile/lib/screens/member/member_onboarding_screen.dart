import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';

class MemberOnboardingScreen extends ConsumerStatefulWidget {
  const MemberOnboardingScreen({super.key});

  @override
  ConsumerState<MemberOnboardingScreen> createState() =>
      _MemberOnboardingScreenState();
}

class _MemberOnboardingScreenState
    extends ConsumerState<MemberOnboardingScreen> {
  final _pageController = PageController();
  int _currentPage = 0;
  static const _totalPages = 3;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding() async {
    await ref.read(sessionProvider.notifier).completeOnboarding();
  }

  void _nextPage() {
    _pageController.nextPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _skip() async {
    await _completeOnboarding();
    if (mounted) context.go('/member');
  }

  Future<void> _bookDelivery() async {
    await _completeOnboarding();
    if (mounted) {
      context.go('/member');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.push('/member/bookings/new');
      });
    }
  }

  Future<void> _explore() async {
    await _completeOnboarding();
    if (mounted) context.go('/member');
  }

  bool get _isLastPage => _currentPage == _totalPages - 1;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider);
    final firstName = (user?.fullName ?? 'there').split(' ').first;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Skip button row — fixed height keeps layout stable across pages
            SizedBox(
              height: 48,
              child: Align(
                alignment: Alignment.centerRight,
                child: AnimatedOpacity(
                  opacity: _isLastPage ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 200),
                  child: TestKeys.semantics(
                    TestKeys.onboardingSkip,
                    TextButton(
                      key: TestKeys.onboardingSkip,
                      onPressed: _isLastPage ? null : _skip,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textSecondary,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                      ),
                      child: const Text('Skip'),
                    ),
                  ),
                ),
              ),
            ),
            // Page content
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _currentPage = i),
                children: [
                  _WelcomePage(firstName: firstName),
                  const _HowToBookPage(),
                  const _GoodToKnowPage(),
                ],
              ),
            ),
            // Bottom navigation
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                children: [
                  _DotIndicator(total: _totalPages, current: _currentPage),
                  const SizedBox(height: 24),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: _isLastPage
                        ? _LastPageActions(
                            key: const ValueKey('last'),
                            onBook: _bookDelivery,
                            onExplore: _explore,
                          )
                        : SizedBox(
                            key: const ValueKey('next'),
                            width: double.infinity,
                            child: TestKeys.semantics(
                              TestKeys.onboardingNext,
                              ElevatedButton(
                                key: TestKeys.onboardingNext,
                                onPressed: _nextPage,
                                child: const Text('Next'),
                              ),
                            ),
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

// ── Page 1 — Welcome ───────────────────────────────────────────────────────
// Uses WordmarkLogo (the actual app logo widget) + personalised greeting.
// Sets the emotional tone: you are now a verified member.

class _WelcomePage extends StatelessWidget {
  const _WelcomePage({required this.firstName});

  final String firstName;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const WordmarkLogo(),
          const SizedBox(height: 36),
          Text(
            "You're verified,\n$firstName.",
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Your DCPH membership is confirmed. '
            'You can now book collectible deliveries through Renier Express.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Page 2 — How to Book ───────────────────────────────────────────────────
// Reflects the four booking stages: Addresses, Parcel, Schedule, Review.
// Icon matches the "Book a delivery" hero card on the member home screen.

class _HowToBookPage extends StatelessWidget {
  const _HowToBookPage();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: AppColors.primaryTint,
                borderRadius: BorderRadius.all(AppRadii.md),
              ),
              child: const Icon(
                LucideIcons.package,
                size: 36,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'Booking in 4 steps',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 28),
          _BookingStep(
            number: '1',
            title: 'Addresses',
            description:
                'Pick your pickup and the recipient\'s delivery address on the map.',
          ),
          const SizedBox(height: 20),
          _BookingStep(
            number: '2',
            title: 'Parcel',
            description:
                'Describe what you\'re sending, its size (up to 100 x 100 x 100 cm) '
                'and weight (up to 2 kg).',
          ),
          const SizedBox(height: 20),
          _BookingStep(
            number: '3',
            title: 'Schedule',
            description:
                'Choose a date and a morning, afternoon or evening window.',
          ),
          const SizedBox(height: 20),
          _BookingStep(
            number: '4',
            title: 'Review',
            description: 'Check everything, see the current fee, and confirm.',
          ),
          const SizedBox(height: 20),
          const Text(
            'A flat delivery fee applies. The booking form shows the current fee before you confirm.',
          ),
        ],
      ),
    );
  }
}

// ── Page 3 — App features ─────────────────────────────────────────────────
// Five feature cards grounded in actual mobile code:
//   - Batch model       (electric_moped / primary)
//   - Saved addresses   (location_on / teal)
//   - Same-day pickup   (flash_on / amber)   — intraday SwitchListTile, 10-min window
//   - Delivery window   (access_time / primary) — timeWindowPreference + history timestamps
//   - Live rider map    (location_searching / teal) — _LiveTrackingSection, out_for_delivery only
// Icon: checklist in teal — distinct from page 2's red package icon.

class _GoodToKnowPage extends StatelessWidget {
  const _GoodToKnowPage();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.all(AppRadii.md),
              ),
              child: const Icon(
                LucideIcons.listChecks,
                size: 36,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'App features',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 28),
          _InfoRow(
            icon: LucideIcons.motorbike,
            iconColor: AppColors.primary,
            iconBg: AppColors.primaryTint,
            title: 'Batch deliveries',
            description: 'We batch your order together with other orders.',
          ),
          const SizedBox(height: 20),
          _InfoRow(
            icon: LucideIcons.mapPin,
            iconColor: AppColors.accent,
            iconBg: AppColors.accentTint,
            title: 'Save your addresses',
            description:
                'Store pickup and delivery spots in your Saved Addresses. '
                'You can choose from your saved addresses or add a new address when making a booking',
          ),
          const SizedBox(height: 20),
          _InfoRow(
            icon: LucideIcons.zap,
            iconColor: AppColors.amber,
            iconBg: AppColors.amberTint,
            title: 'Same-day pickup available',
            description:
                'Need it today? Toggle "Request same-day pickup" in the '
                'booking form. A nearby rider must accept within 10 minutes.',
          ),
          const SizedBox(height: 20),
          _InfoRow(
            icon: LucideIcons.clock,
            iconColor: AppColors.primary,
            iconBg: AppColors.primaryTint,
            title: 'Delivery window estimate',
            description:
                'Your chosen date and time preference (morning, afternoon, '
                'or evening) set your expected delivery window. Each status '
                'change is logged with a timestamp in your booking detail.',
          ),
          const SizedBox(height: 20),
          _InfoRow(
            icon: LucideIcons.locate,
            iconColor: AppColors.accent,
            iconBg: AppColors.accentTint,
            title: 'Live map when out for delivery',
            description:
                'Once your order is out for delivery, a live map appears '
                'in your booking detail showing your rider\'s current GPS position.',
          ),
        ],
      ),
    );
  }
}

// ── Shared components ──────────────────────────────────────────────────────

class _BookingStep extends StatelessWidget {
  const _BookingStep({
    required this.number,
    required this.title,
    required this.description,
  });

  final String number;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: AppColors.ink,
            shape: BoxShape.circle,
          ),
          child: Text(
            number,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.surface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconTile(icon: icon, color: iconColor, background: iconBg, size: 36),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DotIndicator extends StatelessWidget {
  const _DotIndicator({required this.total, required this.current});

  final int total;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(total, (i) {
        final isActive = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: isActive ? 28.0 : 8.0,
          height: 8,
          decoration: BoxDecoration(
            color: isActive ? AppColors.primary : AppColors.primaryTint,
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }),
    );
  }
}

class _LastPageActions extends StatelessWidget {
  const _LastPageActions({
    super.key,
    required this.onBook,
    required this.onExplore,
  });

  final VoidCallback onBook;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: TestKeys.semantics(
            TestKeys.onboardingBookDelivery,
            ElevatedButton(
              key: TestKeys.onboardingBookDelivery,
              onPressed: onBook,
              child: const Text('Book a delivery'),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: TestKeys.semantics(
            TestKeys.onboardingExploreFirst,
            TextButton(
              key: TestKeys.onboardingExploreFirst,
              onPressed: onExplore,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
              ),
              child: const Text('Explore first'),
            ),
          ),
        ),
      ],
    );
  }
}

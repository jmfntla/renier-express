import '../../config/test_keys.dart';
import 'package:flutter/material.dart';

import '../../config/design_tokens.dart';
import '../../widgets/app_ui.dart';

class TermsOfServiceScreen extends StatelessWidget {
  const TermsOfServiceScreen({super.key});

  static const _sections = [
    _TosSection(
      number: 1,
      heading: 'Acceptance of Terms',
      blocks: [
        _TosParagraph(
          'By using Renier Express through this app, you agree to be bound by these Terms of Service. If you do not agree to these terms, stop using the service.',
        ),
      ],
    ),
    _TosSection(
      number: 2,
      heading: 'Eligibility',
      blocks: [
        _TosParagraph(
          'Renier Express is a delivery service for DCPH (Diecast Philippines) members and their approved contacts. A valid, administrator-approved account is required to place bookings. New accounts go through an approval process that typically takes 1-2 business days.',
        ),
      ],
    ),
    _TosSection(
      number: 3,
      heading: 'Booking Policy',
      blocks: [
        _TosParagraph(
          'All bookings are subject to daily capacity limits and delivery area coverage.',
        ),
        _TosBulletList([
          'Bookings for next-day delivery must be placed before the daily cutoff time shown on the booking form (Philippine time).',
          'Same-day bookings are accepted subject to rider availability.',
          'Bookings outside our service area will not be accepted.',
          'Once a booking is assigned to a batch or picked up by a rider, cancellation is no longer possible.',
        ]),
      ],
    ),
    _TosSection(
      number: 4,
      heading: 'Payments & Fees',
      blocks: [
        _TosParagraph(
          'A flat delivery fee applies to each booking regardless of distance within the service area. The booking form shows the current fee before you confirm.',
        ),
        _TosParagraph(
          'For cash on delivery (COD) orders, the recipient pays the declared item amount plus the delivery fee on receipt. Renier Express is not responsible for incorrect item amounts entered by the sender. Disputes about COD collection must be raised within 24 hours of delivery.',
        ),
      ],
    ),
    _TosSection(
      number: 5,
      heading: 'Sender Responsibilities',
      blocks: [
        _TosParagraph('As a sender, you are responsible for:'),
        _TosBulletList([
          'Making sure the item is properly packaged and within our size and weight limits: at most 100 cm on each side and 2 kg.',
          'Giving accurate pickup and delivery addresses, and making sure someone is available.',
          'Not sending prohibited items (see the Delivery Guidelines).',
          'Making sure the recipient\'s contact details are correct.',
        ]),
      ],
    ),
    _TosSection(
      number: 6,
      heading: 'Limitation of Liability',
      blocks: [
        _TosParagraph('Renier Express is not liable for:'),
        _TosBulletList([
          'Loss or damage resulting from inaccurate address or contact information given by the sender.',
          'Items that are prohibited, improperly packaged or over our size and weight limits (100 cm on each side, 2 kg).',
          'Delays caused by force majeure events (weather, traffic, emergencies).',
        ]),
        _TosParagraph(
          'Renier Express is not liable for claims for lost or damaged goods raised later than 24 hours after the expected delivery date. Raise claims through the Contact Support screen in this app.',
        ),
      ],
    ),
    _TosSection(
      number: 7,
      heading: 'Account Suspension & Termination',
      blocks: [
        _TosParagraph(
          'Renier Express may suspend or permanently close accounts that:',
        ),
        _TosBulletList([
          'Violate these Terms of Service.',
          'Engage in fraudulent activity.',
          'Abuse the platform or harass staff or riders.',
          'Repeatedly give false information in bookings.',
        ]),
      ],
    ),
    _TosSection(
      number: 8,
      heading: 'Changes to Terms',
      blocks: [
        _TosParagraph(
          'Renier Express may update these Terms of Service at any time. Continued use of the service after a change means you accept the revised terms. Significant changes will be announced in a notification.',
        ),
      ],
    ),
    _TosSection(
      number: 9,
      heading: 'Contact',
      blocks: [
        _TosParagraph(
          'For questions about these Terms of Service, see:',
        ),
        _TosContactRow(label: 'Support', value: 'Contact Support in this app'),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: Column(
        children: [
          CenteredTitleBar(
            title: 'Terms of Service',
            leading: TestKeys.semantics(
              TestKeys.termsBack,
              IconButton(
                key: TestKeys.termsBack,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                20,
                AppSpacing.md,
                20,
                AppSpacing.xl,
              ),
              itemCount: _sections.length,
              itemBuilder: (context, index) => _sections[index],
              separatorBuilder: (context, index) => const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Divider(height: 1, color: AppColors.border),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TosSection extends StatelessWidget {
  const _TosSection({
    required this.number,
    required this.heading,
    required this.blocks,
  });

  final int number;
  final String heading;
  final List<Widget> blocks;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        Semantics(
          header: true,
          child: Text(
            '$number. $heading',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        ...blocks,
      ],
    );
  }
}

class _TosParagraph extends StatelessWidget {
  const _TosParagraph(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.left,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: AppColors.textSecondary,
        height: 1.6,
      ),
    );
  }
}

class _TosBulletList extends StatelessWidget {
  const _TosBulletList(this.items);

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      spacing: AppSpacing.xs,
      children: [
        for (final item in items)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _TosParagraph('•'),
              const SizedBox(width: AppSpacing.xs),
              Expanded(child: _TosParagraph(item)),
            ],
          ),
      ],
    );
  }
}

class _TosContactRow extends StatelessWidget {
  const _TosContactRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label:',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
            height: 1.6,
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(child: _TosParagraph(value)),
      ],
    );
  }
}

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
          'By downloading, installing, or using the Renier Express app, you agree to be bound by these Terms of Service. If you do not agree to these terms, please discontinue use of the app immediately.',
        ),
      ],
    ),
    _TosSection(
      number: 2,
      heading: 'Eligibility',
      blocks: [
        _TosParagraph(
          'Renier Express is a delivery service intended for DCPH (Diecast Philippines) members and their approved contacts. A valid, admin-approved account is required to place bookings. New accounts are subject to an approval process that typically takes 1–2 business days.',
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
          'Bookings for next-day delivery must be placed before the daily cutoff shown on the booking form.',
          'Same-day (intraday) bookings are accepted subject to rider availability.',
          'Bookings outside our covered service area will not be accepted.',
          'Once a booking is assigned to a batch or picked up by a rider, cancellation is no longer possible.',
        ]),
      ],
    ),
    _TosSection(
      number: 4,
      heading: 'Payments & Fees',
      blocks: [
        _TosParagraph(
          'A flat delivery fee applies. The booking form shows the current fee before you confirm.',
        ),
        _TosParagraph(
          'For Cash on Delivery (COD) orders, the recipient pays the declared item amount plus the delivery fee upon receipt. Renier Express is not responsible for incorrect item amounts entered by the sender. Disputes regarding COD collection must be raised within 24 hours of delivery.',
        ),
      ],
    ),
    _TosSection(
      number: 5,
      heading: 'Sender Responsibilities',
      blocks: [
        _TosParagraph('As a sender, you are responsible for:'),
        _TosBulletList([
          'Ensuring the item is properly packaged and within our size and weight limits.',
          'Providing accurate pickup and delivery addresses, and ensuring someone is available.',
          'Not sending prohibited items (see Delivery Guidelines).',
          'Ensuring recipient contact details are correct.',
        ]),
      ],
    ),
    _TosSection(
      number: 6,
      heading: 'Limitation of Liability',
      blocks: [
        _TosParagraph('Renier Express shall not be liable for:'),
        _TosBulletList([
          'Loss or damage resulting from inaccurate address or contact information provided by the sender.',
          'Items that are prohibited, improperly packaged, or exceed our size/weight limits.',
          'Delays caused by force majeure events (weather, traffic, emergencies).',
        ]),
        _TosParagraph(
          'Claims for lost or damaged goods must be raised within 24 hours of the expected delivery date by contacting support@renierexpress.com.',
        ),
      ],
    ),
    _TosSection(
      number: 7,
      heading: 'Account Suspension & Termination',
      blocks: [
        _TosParagraph(
          'Renier Express reserves the right to suspend or permanently terminate accounts that:',
        ),
        _TosBulletList([
          'Violate these Terms of Service.',
          'Engage in fraudulent activity.',
          'Abuse the platform or harass staff or riders.',
          'Consistently provide false information in bookings.',
        ]),
      ],
    ),
    _TosSection(
      number: 8,
      heading: 'Changes to Terms',
      blocks: [
        _TosParagraph(
          'Renier Express may update these Terms of Service at any time. Continued use of the app after a change constitutes acceptance of the revised terms. Significant changes will be communicated through an in-app notification.',
        ),
      ],
    ),
    _TosSection(
      number: 9,
      heading: 'Contact',
      blocks: [
        _TosParagraph(
          'For questions about these Terms of Service, contact us at:',
        ),
        _TosContactRow(label: 'Email', value: 'support@renierexpress.com'),
        _TosContactRow(label: 'Phone', value: '+63 2 8700 0000'),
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
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.xl,
              ),
              itemCount: _sections.length,
              itemBuilder: (context, index) => _sections[index],
              separatorBuilder: (context, index) => const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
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

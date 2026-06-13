import 'package:flutter/material.dart';

import '../../config/design_tokens.dart';
import '../../widgets/app_ui.dart';

class TermsOfServiceScreen extends StatelessWidget {
  const TermsOfServiceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: Column(
        children: [
          CenteredTitleBar(
            title: 'Terms of Service',
            leading: IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                _TosCard(
                  heading: 'Acceptance of Terms',
                  body:
                      'By downloading, installing, or using the Renier Express app, you agree to be bound by these Terms of Service. If you do not agree to these terms, please discontinue use of the app immediately.',
                ),
                const SizedBox(height: 12),
                _TosCard(
                  heading: 'Eligibility',
                  body:
                      'Renier Express is a delivery service intended for DCPH (Dachshund Club of the Philippines) members and their approved contacts. '
                      'A valid, admin-approved account is required to place bookings. New accounts are subject to an approval process that typically takes 1–2 business days.',
                ),
                const SizedBox(height: 12),
                _TosCard(
                  heading: 'Booking Policy',
                  body:
                      'All bookings are subject to daily capacity limits and delivery area coverage.\n\n'
                      '• Bookings for next-day delivery must be placed before the daily cutoff time of 8:00 PM (Philippine Time).\n'
                      '• Same-day (intraday) bookings are accepted subject to rider availability.\n'
                      '• Bookings outside our covered service area will not be accepted.\n'
                      '• Once a booking is assigned to a batch or picked up by a rider, cancellation is no longer possible.',
                ),
                const SizedBox(height: 12),
                _TosCard(
                  heading: 'Payments & Fees',
                  body:
                      'A flat delivery fee of PHP 100 applies to each booking regardless of distance within the coverage area.\n\n'
                      'For Cash on Delivery (COD) orders, the recipient pays the declared item amount plus the delivery fee upon receipt. '
                      'Renier Express is not responsible for incorrect item amounts entered by the sender. '
                      'Disputes regarding COD collection must be raised within 24 hours of delivery.',
                ),
                const SizedBox(height: 12),
                _TosCard(
                  heading: 'Sender Responsibilities',
                  body:
                      'As a sender, you are responsible for:\n\n'
                      '• Ensuring the item is properly packaged and within our size and weight limits.\n'
                      '• Providing accurate pickup and delivery addresses, and ensuring someone is available.\n'
                      '• Not sending prohibited items (see Delivery Guidelines).\n'
                      '• Ensuring recipient contact details are correct.',
                ),
                const SizedBox(height: 12),
                _TosCard(
                  heading: 'Limitation of Liability',
                  body:
                      'Renier Express shall not be liable for:\n\n'
                      '• Loss or damage resulting from inaccurate address or contact information provided by the sender.\n'
                      '• Items that are prohibited, improperly packaged, or exceed our size/weight limits.\n'
                      '• Delays caused by force majeure events (weather, traffic, emergencies).\n\n'
                      'Claims for lost or damaged goods must be raised within 24 hours of the expected delivery date by contacting support@renierexpress.com.',
                ),
                const SizedBox(height: 12),
                _TosCard(
                  heading: 'Account Suspension & Termination',
                  body:
                      'Renier Express reserves the right to suspend or permanently terminate accounts that:\n\n'
                      '• Violate these Terms of Service.\n'
                      '• Engage in fraudulent activity.\n'
                      '• Abuse the platform or harass staff or riders.\n'
                      '• Consistently provide false information in bookings.',
                ),
                const SizedBox(height: 12),
                _TosCard(
                  heading: 'Changes to Terms',
                  body:
                      'Renier Express may update these Terms of Service at any time. Continued use of the app after a change constitutes acceptance of the revised terms. '
                      'Significant changes will be communicated through an in-app notification.',
                ),
                const SizedBox(height: 12),
                _TosCard(
                  heading: 'Contact',
                  body:
                      'For questions about these Terms of Service, contact us at:\n\n'
                      'Email: support@renierexpress.com\n'
                      'Phone: +63 2 8700 0000\n\n'
                      'Last updated: June 2025.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TosCard extends StatelessWidget {
  const _TosCard({required this.heading, required this.body});

  final String heading;
  final String body;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

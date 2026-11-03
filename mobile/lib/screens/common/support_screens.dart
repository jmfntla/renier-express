import '../../config/test_keys.dart';
import 'package:flutter/material.dart';

import '../../config/design_tokens.dart';
import '../../utils/launcher_utils.dart';
import '../../widgets/app_ui.dart';

// ── Shared layout helpers ─────────────────────────────────────────────────────

class _InfoPage extends StatelessWidget {
  const _InfoPage({required this.title, required this.sections});

  final String title;
  final List<_Section> sections;

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: Column(
        children: [
          CenteredTitleBar(
            title: title,
            leading: TestKeys.semantics(
              TestKeys.supportBack,
              IconButton(
                key: TestKeys.supportBack,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                for (final section in sections) ...[
                  _SectionCard(section: section),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Section {
  const _Section({required this.heading, required this.entries});
  final String heading;
  final List<_Entry> entries;
}

class _Entry {
  const _Entry({required this.q, required this.a});
  final String q;
  final String a;
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.section});
  final _Section section;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            section.heading,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < section.entries.length; i++) ...[
            if (i > 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(height: 1, color: AppColors.border),
              ),
            _EntryRow(entry: section.entries[i]),
          ],
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});
  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          entry.q,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          entry.a,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

// ── Help & FAQs ───────────────────────────────────────────────────────────────

class HelpFaqsScreen extends StatelessWidget {
  const HelpFaqsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _InfoPage(
      title: 'Help & FAQs',
      sections: [
        _Section(
          heading: 'Getting Started',
          entries: [
            _Entry(
              q: 'How do I place a booking?',
              a: 'Select Book a delivery on Home. Enter your pickup address, delivery address, recipient details, and item details, choose a date, then review and confirm your booking.',
            ),
            _Entry(
              q: 'Why is my account pending?',
              a: 'New accounts require admin approval, which typically takes 1–2 business days. You will be notified via the app once your account is verified.',
            ),
            _Entry(
              q: 'Can I place a booking on the same day?',
              a: 'Yes. Request same-day pickup before the daily cutoff shown on the booking form, subject to rider availability. The rider has 10 minutes to accept. If the rider declines or does not answer, your pickup moves to the next day.',
            ),
          ],
        ),
        _Section(
          heading: 'Deliveries',
          entries: [
            _Entry(
              q: 'What areas do you serve?',
              a: 'We currently serve Metro Manila, Bulacan, Pampanga, Laguna, and Rizal. The booking form will alert you if your address is outside our coverage zone.',
            ),
            _Entry(
              q: 'How do I track my delivery?',
              a: 'Open your booking from the Orders tab to view real-time status updates and see which rider has been assigned to your package.',
            ),
            _Entry(
              q: 'What if nobody is home at delivery?',
              a: 'If nobody can receive the parcel, the rider brings it back and the order is marked as a failed attempt. Open the booking and reschedule it to a new delivery date, or contact support for help.',
            ),
            _Entry(
              q: 'Can I cancel a booking?',
              a: 'Bookings can be cancelled before they are assigned to a batch. Once a rider has picked up your package, cancellation is no longer possible.',
            ),
          ],
        ),
        _Section(
          heading: 'Payments & Fees',
          entries: [
            _Entry(
              q: 'What is the delivery fee?',
              a: 'A flat delivery fee applies. The booking form shows the current fee before you confirm.',
            ),
            _Entry(
              q: 'How does Cash on Delivery (COD) work?',
              a: 'If you select COD, your recipient pays the item amount plus the flat delivery fee upon receipt. The booking form shows the current fee before you confirm. Enter the correct item amount when placing your booking.',
            ),
          ],
        ),
        _Section(
          heading: 'Account & Security',
          entries: [
            _Entry(
              q: 'How do I change my password or email?',
              a: 'Go to Profile → Change Password or Change Email. You will need your current password to make these changes.',
            ),
            _Entry(
              q: 'I forgot my password. What do I do?',
              a: 'Use the "Forgot Password" link on the login screen. We email a 6-digit code to your account email. Enter it with your new password within 10 minutes. If you still have trouble, contact support.',
            ),
          ],
        ),
      ],
    );
  }
}

// ── Delivery Guidelines ───────────────────────────────────────────────────────

class DeliveryGuidelinesScreen extends StatelessWidget {
  const DeliveryGuidelinesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _InfoPage(
      title: 'Delivery Guidelines',
      sections: [
        _Section(
          heading: 'Packaging Requirements',
          entries: [
            _Entry(
              q: 'How should I package my item?',
              a: 'Items must be securely packaged to prevent damage in transit. Use a properly sized box — avoid overpacking that causes bulging or overhanging contents.',
            ),
            _Entry(
              q: 'Do I need special packaging for fragile items?',
              a: 'Yes. Fragile items must be clearly labelled "FRAGILE" and have adequate internal padding (bubble wrap, foam, etc.) to absorb impact.',
            ),
            _Entry(
              q: 'What can I send?',
              a: 'Toy collectibles only: diecast cars, Hot Wheels, Tomica, figures, and similar items. We do not carry general parcels.',
            ),
          ],
        ),
        _Section(
          heading: 'Size & Weight Limits',
          entries: [
            _Entry(
              q: 'What is the maximum parcel weight?',
              a: 'Parcels must not exceed 30 kg. Heavier items may be declined or require a separate arrangement.',
            ),
            _Entry(
              q: 'What are the maximum dimensions?',
              a: 'Maximum parcel dimensions are 60 cm × 60 cm × 60 cm. Oversized items may be declined at the rider\'s discretion.',
            ),
          ],
        ),
        _Section(
          heading: 'Prohibited Items',
          entries: [
            _Entry(
              q: 'What items are NOT accepted?',
              a: 'We do not accept hazardous materials (flammable, explosive, corrosive), illegal or controlled substances, firearms or ammunition, cash in envelopes, and food or other perishables.',
            ),
          ],
        ),
        _Section(
          heading: 'Pickup Preparation',
          entries: [
            _Entry(
              q: 'What should I prepare for pickup?',
              a: 'Have your package sealed, labelled, and ready at the pickup address before the rider arrives. Ensure your contact number is reachable so the rider can coordinate.',
            ),
            _Entry(
              q: 'What if my rider does not arrive?',
              a: 'Check your booking status in the app. If your pickup is past the expected window, contact support immediately with your booking reference number.',
            ),
          ],
        ),
      ],
    );
  }
}

// ── Privacy Policy ────────────────────────────────────────────────────────────

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _InfoPage(
      title: 'Privacy Policy',
      sections: [
        _Section(
          heading: 'Information We Collect',
          entries: [
            _Entry(
              q: 'Account information',
              a: 'We collect the name, email address, and contact number you provide at registration and when updating your profile.',
            ),
            _Entry(
              q: 'Booking and order data',
              a: 'We store pickup addresses, delivery addresses, recipient details, and order history to fulfil and manage your deliveries.',
            ),
            _Entry(
              q: 'Device and usage data',
              a: 'We collect device identifiers and usage logs to improve app performance and diagnose issues.',
            ),
            _Entry(
              q: 'Location data',
              a: 'Rider accounts share real-time location during active deliveries to enable route tracking. Member accounts do not have background location access.',
            ),
          ],
        ),
        _Section(
          heading: 'How We Use Your Data',
          entries: [
            _Entry(
              q: 'Service delivery',
              a: 'Your data is used to process bookings, assign riders, and notify you of status updates via push notifications.',
            ),
            _Entry(
              q: 'Service improvement',
              a: 'Aggregated, anonymised usage data helps us improve routing algorithms and app features.',
            ),
            _Entry(
              q: 'Legal compliance',
              a: 'We may retain and share data as required to comply with applicable Philippine laws and regulations.',
            ),
          ],
        ),
        _Section(
          heading: 'Data Sharing',
          entries: [
            _Entry(
              q: 'Do you sell my data?',
              a: 'No. We do not sell, rent, or trade your personal data to any third party.',
            ),
            _Entry(
              q: 'Who can see my booking details?',
              a: 'Your assigned rider can see the pickup and delivery addresses for active deliveries only. Admin staff can access booking records for operational purposes.',
            ),
          ],
        ),
        _Section(
          heading: 'Your Rights',
          entries: [
            _Entry(
              q: 'Access and correction',
              a: 'You can view and update your profile information at any time in the app under Profile → Edit Profile.',
            ),
            _Entry(
              q: 'Account deletion',
              a: 'To request deletion of your account and associated data, contact us at privacy@renierexpress.com. We will process your request within 30 days.',
            ),
          ],
        ),
        _Section(
          heading: 'Security & Updates',
          entries: [
            _Entry(
              q: 'How is my data secured?',
              a: 'We use industry-standard encryption for data in transit (HTTPS) and at rest. Passwords are stored using one-way hashing and are never visible to staff.',
            ),
            _Entry(
              q: 'Policy updates',
              a: 'This Privacy Policy may be updated periodically. Significant changes will be communicated through an in-app notification.',
            ),
          ],
        ),
      ],
    );
  }
}

// ── Contact Support ───────────────────────────────────────────────────────────

class ContactSupportScreen extends StatelessWidget {
  const ContactSupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: Column(
        children: [
          CenteredTitleBar(
            title: 'Contact Support',
            leading: TestKeys.semantics(
              TestKeys.supportContactBack,
              IconButton(
                key: TestKeys.supportContactBack,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'We\'re here to help',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Reach us through any of the channels below. Our support team is available Monday–Saturday, 8:00 AM – 8:00 PM (Philippine Time).',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SurfaceCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      TestKeys.semantics(
                        TestKeys.supportContactRow('Email'),
                        _ContactRow(
                          key: TestKeys.supportContactRow('Email'),
                          icon: Icons.mail_outline_rounded,
                          iconBg: AppColors.primaryTint,
                          iconColor: AppColors.primary,
                          label: 'Email',
                          value: 'support@renierexpress.com',
                          onTap: () => launchEmail(
                            'support@renierexpress.com',
                            subject: 'Support Request',
                          ),
                        ),
                      ),
                      const Divider(height: 1, color: AppColors.border),
                      TestKeys.semantics(
                        TestKeys.supportContactRow('Phone'),
                        _ContactRow(
                          key: TestKeys.supportContactRow('Phone'),
                          icon: Icons.phone_outlined,
                          iconBg: AppColors.accentTint,
                          iconColor: AppColors.accent,
                          label: 'Phone',
                          value: '+63 2 8700 0000',
                          onTap: () => launchCall('+63280700000'),
                        ),
                      ),
                      const Divider(height: 1, color: AppColors.border),
                      TestKeys.semantics(
                        TestKeys.supportContactRow('SMS Viber'),
                        _ContactRow(
                          key: TestKeys.supportContactRow('SMS Viber'),
                          icon: Icons.chat_bubble_outline_rounded,
                          iconBg: AppColors.amberTint,
                          iconColor: AppColors.amber,
                          label: 'SMS / Viber',
                          value: '+63 917 000 0000',
                          onTap: () => launchSms(
                            '+639170000000',
                            body: 'Hi Renier Express Support,',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Business Hours',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _HoursRow(
                        day: 'Monday – Friday',
                        hours: '8:00 AM – 8:00 PM',
                      ),
                      const SizedBox(height: 6),
                      _HoursRow(day: 'Saturday', hours: '8:00 AM – 5:00 PM'),
                      const SizedBox(height: 6),
                      _HoursRow(day: 'Sunday & Holidays', hours: 'Closed'),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tips for faster support',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _TipRow(
                        icon: Icons.tag_rounded,
                        text: 'Include your booking reference number',
                      ),
                      const SizedBox(height: 6),
                      _TipRow(
                        icon: Icons.person_outline,
                        text: 'Provide your registered name or email',
                      ),
                      const SizedBox(height: 6),
                      _TipRow(
                        icon: Icons.description_outlined,
                        text: 'Describe the issue as clearly as possible',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    super.key,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.open_in_new_rounded,
              size: 16,
              color: AppColors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

class _HoursRow extends StatelessWidget {
  const _HoursRow({required this.day, required this.hours});
  final String day;
  final String hours;

  @override
  Widget build(BuildContext context) {
    // Both halves flex so a long day label or a scaled-up text size wraps
    // instead of pushing the hours past the card edge at phone width.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            day,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            hours,
            textAlign: TextAlign.end,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _TipRow extends StatelessWidget {
  const _TipRow({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.primary),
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

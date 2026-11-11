import '../../config/test_keys.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/design_tokens.dart';
import '../../widgets/app_ui.dart';

// ── Shared layout helpers ─────────────────────────────────────────────────────

class _InfoPage extends StatelessWidget {
  const _InfoPage({
    required this.title,
    required this.sections,
    this.version,
  });

  final String title;
  final String? version;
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
          if (version != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                version!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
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
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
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
              a: 'Select Book a delivery on Home. Enter the pickup address, delivery address and recipient details, review the fee, then confirm your booking.',
            ),
            _Entry(
              q: 'Why is my account pending?',
              a: 'New accounts need administrator approval, which typically takes 1-2 business days. You will get a notification when your account is approved. You can update your name and mobile number in the Profile tab while you wait.',
            ),
            _Entry(
              q: 'Can I book a same-day pickup?',
              a: 'Yes, before the daily cutoff shown on the booking form, when a rider on a route today is near your pickup address. The rider has 10 minutes to accept. If the rider declines or does not answer, your pickup moves to the next day.',
            ),
          ],
        ),
        _Section(
          heading: 'Deliveries',
          entries: [
            _Entry(
              q: 'What areas do you serve?',
              a: 'We currently serve Metro Manila and select nearby areas. The booking form tells you if an address is outside the service area.',
            ),
            _Entry(
              q: 'How do I track my delivery?',
              a: 'Open the order from the Orders tab to see its status updates. While it is out for delivery, the order shows your rider and their last recorded location.',
            ),
            _Entry(
              q: 'What if nobody is home at delivery?',
              a: 'Your rider will attempt delivery. If it is unsuccessful after the maximum attempts, the order is marked as failed. Please contact support to arrange a re-delivery.',
            ),
            _Entry(
              q: 'Can I cancel a booking?',
              a: 'Bookings can be cancelled before they are assigned to a batch. Once a rider has picked up your package, cancellation is no longer possible.',
            ),
            _Entry(
              q: 'Where are my orders?',
              a: 'Open the Orders tab and search by booking reference, recipient or delivery address.',
            ),
          ],
        ),
        _Section(
          heading: 'Payments & Fees',
          entries: [
            _Entry(
              q: 'What is the delivery fee?',
              a: 'A flat delivery fee applies to each booking, regardless of distance within the service area. The booking form shows the current fee before you confirm.',
            ),
            _Entry(
              q: 'How does cash on delivery (COD) work?',
              a: 'If you choose COD, your recipient pays the item amount plus the delivery fee on receipt. Enter the correct item amount when you book.',
            ),
          ],
        ),
        _Section(
          heading: 'Account & Security',
          entries: [
            _Entry(
              q: 'How do I change my account details?',
              a: 'Open the Profile tab to edit your name and mobile number, or change your email and password. You need your current password. A new email is confirmed with a 6-digit code sent to it. Changing your password signs out your other devices.',
            ),
            _Entry(
              q: 'I forgot my password.',
              a: 'Use the "Forgot Password" link on the login screen to request a password reset. We email a 6-digit code to your account email. Enter it with your new password within 10 minutes. If the code does not arrive, request a new one after a minute.',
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
              a: 'Parcels can weigh at most 2 kg. The booking form does not accept a heavier parcel.',
            ),
            _Entry(
              q: 'What are the maximum dimensions?',
              a: 'Each side (length, width and height) can be at most 100 cm. The booking form does not accept a larger parcel. A rider may decline a parcel at pickup if it is bigger or heavier than what was booked.',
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
      version: 'Version 11 November 2026',
      sections: [
        _Section(
          heading: 'Information We Collect',
          entries: [
            _Entry(
              q: 'Account information',
              a: 'We collect the name, email address and contact number you give at registration and when you update your profile.',
            ),
            _Entry(
              q: 'Booking and order data',
              a: 'We store pickup addresses, delivery addresses, recipient details and order history to carry out and manage your deliveries.',
            ),
            _Entry(
              q: 'Device and usage data',
              a: 'We collect device identifiers and usage logs to improve the service and diagnose problems.',
            ),
            _Entry(
              q: 'Photos and signatures',
              a: 'We store photos you or your rider take: your '
                  'DCPH ID photo (for account approval), profile '
                  'photo, item photos, pickup and delivery photos, '
                  'and the recipient\'s signature.',
            ),
            _Entry(
              q: 'Recipient details',
              a: 'When you book, you give us your recipient\'s '
                  'name, contact number and address. Please share '
                  'them only with your recipient\'s permission.',
            ),
            _Entry(
              q: 'Location data',
              a: 'Rider accounts share their location during '
                  'active deliveries so deliveries can be tracked. '
                  'Member accounts do not share background '
                  'location. Rider location history is deleted '
                  'after 48 hours.',
            ),
          ],
        ),
        _Section(
          heading: 'How We Use Your Data',
          entries: [
            _Entry(
              q: 'Service delivery',
              a: 'Your data is used to process bookings, assign riders and send you notifications about status updates.',
            ),
            _Entry(
              q: 'Service improvement',
              a: 'Aggregated, anonymised usage data helps us improve routing and service features.',
            ),
            _Entry(
              q: 'Legal compliance',
              a: 'We may keep and share data as required to comply with applicable Philippine laws and regulations.',
            ),
          ],
        ),
        _Section(
          heading: 'Data Sharing',
          entries: [
            _Entry(
              q: 'Do you sell my data?',
              a: 'No. We do not sell, rent or trade your personal data to any third party.',
            ),
            _Entry(
              q: 'Who can see my booking details?',
              a: 'Your assigned rider can see the pickup and delivery addresses for active deliveries only. Administrators can access booking records for operational purposes.',
            ),
          ],
        ),
        _Section(
          heading: 'Service Providers',
          entries: [
            _Entry(
              q: 'Who processes data for us',
              a: 'We use Railway (servers and database), '
                  'Cloudflare R2 (photo storage), Brevo (email), '
                  'Firebase Cloud Messaging (notifications) and '
                  'Google Maps Platform (address search and maps in '
                  'the app). Route lines may also be requested from '
                  'the public OSRM routing service. Some of these '
                  'providers store data outside the Philippines; we '
                  'use them only to run the service.',
            ),
          ],
        ),
        _Section(
          heading: 'How Long We Keep Data',
          entries: [
            _Entry(
              q: 'Retention',
              a: 'We keep personal data only as long as we need it '
                  'to deliver your bookings and to meet legal, tax '
                  'and accounting requirements. Booking and payment '
                  'records are kept as Philippine tax rules '
                  'require. When an older completed booking is '
                  'cleaned up, the recipient\'s name, contact '
                  'number, addresses, item description and notes '
                  'are removed from it and kept in an encrypted '
                  'archive with no end date, so we can handle '
                  'disputes and legal requests. Only administrators '
                  'can open the archive, one booking at a time, and '
                  'every opening is recorded. Delivery photos and '
                  'signatures are deleted, not archived. Rider '
                  'location history is deleted after 48 hours.',
            ),
          ],
        ),
        _Section(
          heading: 'Your Rights',
          entries: [
            _Entry(
              q: 'Access and correction',
              a: 'You can view and update your profile information at any time in the Profile tab.',
            ),
            _Entry(
              q: 'A copy of your data',
              a: 'Download a copy of your data at any time from '
                  'Download my data in your Profile.',
            ),
            _Entry(
              q: 'Questions and complaints',
              a: 'Contact our Data Protection Officer through '
                  'Contact Support in this app. You may also file a '
                  'complaint with the National Privacy Commission.',
            ),
            _Entry(
              q: 'Account deletion',
              a: 'You can ask for your account to be deleted from Delete account in your Profile. An administrator reviews each request within 30 days. Your personal details are then removed; booking records are kept as required by law.',
            ),
          ],
        ),
        _Section(
          heading: 'Security & Updates',
          entries: [
            _Entry(
              q: 'How is my data secured?',
              a: 'Data is encrypted in transit (HTTPS) and '
                  'passwords are stored with one-way hashing; staff '
                  'never see them. If a data breach puts your '
                  'information at risk, we will notify you and the '
                  'National Privacy Commission as the Data Privacy '
                  'Act requires.',
            ),
            _Entry(
              q: 'Policy updates',
              a: 'This Privacy Policy may be updated from time to '
                  'time. Significant changes will be shown in the '
                  'app for acceptance.',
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
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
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
                        TestKeys.supportContactRow('Renier Alvarez'),
                        _ContactRow(
                          key: TestKeys.supportContactRow('Renier Alvarez'),
                          icon: Icons.chat_bubble_outline_rounded,
                          iconBg: AppColors.primaryTint,
                          iconColor: AppColors.primary,
                          label: 'Facebook',
                          value: 'Renier Alvarez',
                          onTap: () => launchUrl(
                            Uri.parse('https://www.facebook.com/renier.alvarez.1'),
                            mode: LaunchMode.externalApplication,
                          ),
                        ),
                      ),
                      const Divider(height: 1, color: AppColors.border),
                      TestKeys.semantics(
                        TestKeys.supportContactRow('Nette Flores'),
                        _ContactRow(
                          key: TestKeys.supportContactRow('Nette Flores'),
                          icon: Icons.chat_bubble_outline_rounded,
                          iconBg: AppColors.primaryTint,
                          iconColor: AppColors.primary,
                          label: 'Facebook',
                          value: 'Nette Flores',
                          onTap: () => launchUrl(
                            Uri.parse('https://www.facebook.com/borjnethe'),
                            mode: LaunchMode.externalApplication,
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
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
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
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      _TipRow(
                        icon: Icons.tag_rounded,
                        text: 'Include your booking reference number',
                      ),
                      const SizedBox(height: 6),
                      _TipRow(
                        icon: Icons.person_outline_rounded,
                        text: 'Provide your registered name or email',
                      ),
                      const SizedBox(height: 6),
                      _TipRow(
                        icon: Icons.description_rounded,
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
            IconTile(
              icon: icon,
              background: iconBg,
              color: iconColor,
              size: 36,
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

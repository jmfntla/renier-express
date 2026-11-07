import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/legal.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/api_exception.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_ui.dart';

class TermsUpdateScreen extends ConsumerStatefulWidget {
  const TermsUpdateScreen({super.key});

  @override
  ConsumerState<TermsUpdateScreen> createState() => _TermsUpdateScreenState();
}

class _TermsUpdateScreenState extends ConsumerState<TermsUpdateScreen> {
  bool _busy = false;

  Future<void> _accept() async {
    setState(() => _busy = true);
    try {
      await ref.read(sessionProvider.notifier).acceptTerms();
      if (!mounted) {
        return;
      }
      final session = ref.read(sessionProvider);
      if (session == null) {
        context.go('/login');
        return;
      }
      context.go(switch (session.role) {
        UserRole.admin => '/admin',
        UserRole.rider => '/rider',
        UserRole.member => '/member',
      });
    } catch (error) {
      if (error is ApiException && error.statusCode == 409) {
        await ref.read(sessionProvider.notifier).refreshEmailState();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(describeError(ref, error))),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _getUpdate() async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(kAppDownloadUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      showErrorSnackBar(
        context,
        'Could not open the download page. Visit $kAppDownloadUrl',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final version = ref.watch(sessionProvider)?.currentTermsVersion;
    final needsUpdate = version != null && version != kCurrentTermsVersion;
    return AppShell(
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CenteredTitleBar(title: 'Updated terms'),
              if (needsUpdate)
                const Text(
                  'A newer version of the app is needed to review '
                  'the updated terms.',
                )
              else
                const Text(
                  'We have updated our Terms of Service and Privacy Policy. '
                  'Please read them and accept to keep using Renier Express.',
                ),
              if (!needsUpdate) ...[
                TestKeys.semantics(
                  TestKeys.termsUpdateTerms,
                  TextButton(
                    key: TestKeys.termsUpdateTerms,
                    onPressed: () => context.push('/terms-of-service'),
                    child: const Text('Terms of Service'),
                  ),
                ),
                TestKeys.semantics(
                  TestKeys.termsUpdatePrivacy,
                  TextButton(
                    key: TestKeys.termsUpdatePrivacy,
                    onPressed: () => context.push('/privacy-policy'),
                    child: const Text('Privacy Policy'),
                  ),
                ),
              ],
              if (needsUpdate)
                TestKeys.semantics(
                  TestKeys.termsUpdateDownload,
                  FilledButton(
                    key: TestKeys.termsUpdateDownload,
                    onPressed: _getUpdate,
                    child: const Text('Get the update'),
                  ),
                )
              else
                TestKeys.semantics(
                  TestKeys.termsUpdateAccept,
                  FilledButton(
                    key: TestKeys.termsUpdateAccept,
                    onPressed: _busy ? null : _accept,
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(),
                          )
                        : const Text('I accept'),
                  ),
                ),
              TestKeys.semantics(
                TestKeys.termsUpdateSignOut,
                TextButton(
                  key: TestKeys.termsUpdateSignOut,
                  onPressed: _busy
                      ? null
                      : () => ref.read(sessionProvider.notifier).logout(),
                  child: const Text('Sign out'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

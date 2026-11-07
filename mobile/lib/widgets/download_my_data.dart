import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/design_tokens.dart';
import '../config/test_keys.dart';
import '../providers/session_provider.dart';
import '../services/file_share.dart';
import '../utils/error_messages.dart';

mixin DownloadMyDataMixin<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  bool downloadingMyData = false;

  Future<void> downloadMyData() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (downloadingMyData || token == null) {
      return;
    }
    setState(() => downloadingMyData = true);
    try {
      final data = await ref
          .read(backendRepositoryProvider)
          .exportMyData(token);
      if (!mounted) {
        return;
      }
      setState(() => downloadingMyData = false);
      final date = DateTime.now().toIso8601String().substring(0, 10);
      await showDialog<void>(
        context: context,
        builder: (_) => _DataReadyDialog(
          contents: const JsonEncoder.withIndent('  ').convert(data),
          fileName: 'renier-my-data-$date.json',
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(describeError(ref, error))),
        );
      }
    } finally {
      if (mounted) {
        setState(() => downloadingMyData = false);
      }
    }
  }
}

class _DataReadyDialog extends ConsumerWidget {
  const _DataReadyDialog({required this.contents, required this.fileName});

  final String contents;
  final String fileName;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: contents));
    if (!context.mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    messenger?.showSnackBar(
      const SnackBar(content: Text('Data copied.')),
    );
  }

  Future<void> _share(BuildContext context, WidgetRef ref) async {
    try {
      final outcome = await ref.read(fileSharerProvider).shareText(
        fileName: fileName,
        contents: contents,
        mimeType: 'application/json',
      );
      if (!context.mounted) {
        return;
      }
      if (outcome == FileShareOutcome.shared) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('File shared.')),
        );
      } else if (outcome == FileShareOutcome.unavailable) {
        _unavailable(context);
      }
    } catch (_) {
      if (context.mounted) {
        _unavailable(context);
      }
    }
  }

  void _unavailable(BuildContext context) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text(
        "We couldn't open the share options. Try Copy data instead.",
      )),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AlertDialog(
      title: const Text('Your data is ready'),
      content: Text(
        'This file contains your profile, addresses, bookings '
        'and notifications.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AppColors.textSecondary,
        ),
      ),
      actionsOverflowDirection: VerticalDirection.up,
      actions: [
        TestKeys.semantics(
          TestKeys.dataExportClose,
          TextButton(
            key: TestKeys.dataExportClose,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ),
        TestKeys.semantics(
          TestKeys.dataExportCopy,
          TextButton(
            key: TestKeys.dataExportCopy,
            onPressed: () => _copy(context),
            child: const Text('Copy data'),
          ),
        ),
        TestKeys.semantics(
          TestKeys.dataExportShare,
          FilledButton(
            key: TestKeys.dataExportShare,
            onPressed: () => _share(context, ref),
            child: const Text('Share file'),
          ),
        ),
      ],
    );
  }
}

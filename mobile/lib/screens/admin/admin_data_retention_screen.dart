import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/test_keys.dart';
import '../../models/data_retention.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';

const _fields = [
  (
    'retention_orders_anonymize_after_days',
    'Anonymize finished bookings after (days)',
    365, 3650, TestKeys.adminRetentionOrders,
  ),
  (
    'retention_evidence_delete_after_days',
    'Delete delivery photos and signatures after (days)',
    30, 3650, TestKeys.adminRetentionEvidence,
  ),
  (
    'retention_notifications_delete_after_days',
    'Delete notifications after (days)',
    7, 3650, TestKeys.adminRetentionNotifications,
  ),
  (
    'retention_auth_codes_delete_after_hours',
    'Delete used sign-in codes after (hours)',
    1, 720, TestKeys.adminRetentionAuthCodes,
  ),
  (
    'retention_device_tokens_delete_after_days',
    'Forget unused devices after (days)',
    7, 3650, TestKeys.adminRetentionDeviceTokens,
  ),
];
const _classLabels = {
  'notifications': 'Notifications',
  'authCodes': 'Sign-in codes',
  'deviceTokens': 'Devices',
  'evidence': 'Delivery photos and signatures',
  'orders': 'Finished bookings',
};

class AdminDataRetentionScreen extends ConsumerStatefulWidget {
  const AdminDataRetentionScreen({super.key});

  @override
  ConsumerState<AdminDataRetentionScreen> createState() =>
      _AdminDataRetentionScreenState();
}

class _AdminDataRetentionScreenState
    extends ConsumerState<AdminDataRetentionScreen> {
  final _form = GlobalKey<FormState>();
  final _controllers = {
    for (final field in _fields) field.$1: TextEditingController(),
  };
  DataRetention? _data;
  RetentionPreview? _preview;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  String get _token => ref.read(sessionProvider)!.accessToken!;

  Future<void> _load() async {
    try {
      final data = await ref
          .read(backendRepositoryProvider)
          .adminRetention(_token);
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
        for (final field in _fields) {
          _controllers[field.$1]!.text = '${data.settings[field.$1]}';
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = describeError(ref, e));
    }
  }

  Future<void> _action(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = describeError(ref, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(bool enabled) async {
    if (enabled) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Turn on data retention?'),
          content: const Text(
            'Old data will be deleted or anonymized on the schedule below. '
            'This cannot be undone.',
          ),
          actions: [
            TestKeys.semantics(
              TestKeys.adminRetentionCancel,
              TextButton(
                key: TestKeys.adminRetentionCancel,
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
            ),
            TestKeys.semantics(
              TestKeys.adminRetentionConfirm,
              FilledButton(
                key: TestKeys.adminRetentionConfirm,
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Turn on'),
              ),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _action(() async {
      final data = await ref
          .read(backendRepositoryProvider)
          .updateAdminRetention(_token, enabled: enabled);
      if (mounted) {
        setState(() {
          _data = data;
          _error = null;
        });
      }
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    await _action(() async {
      final data = await ref
          .read(backendRepositoryProvider)
          .updateAdminRetention(
            _token,
            settings: {
              for (final field in _fields)
                field.$1: int.parse(_controllers[field.$1]!.text),
            },
          );
      if (!mounted) return;
      setState(() {
        _data = data;
        _preview = null;
        _error = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Settings saved')),
      );
    });
  }

  Future<void> _showPreview() => _action(() async {
    final preview = await ref
        .read(backendRepositoryProvider)
        .previewAdminRetention(_token);
    if (mounted) {
      setState(() {
        _preview = preview;
        _error = null;
      });
    }
  });

  String _reason(String reason) => switch (reason) {
    'disabled' => 'Switched off',
    'config_read_failed' => 'Paused: could not read the retention settings',
    'restore_point_open' => 'Paused during a simulation test',
    'storage_not_configured' => 'Photo storage is not set up',
    'restore_point_check_failed' =>
      'Paused: could not check for a simulation test',
    'archive_key_missing' => 'Paused: the archive key is not set up.',
    _ => reason,
  };

  String _classSummary(String name, Map<String, dynamic> values) {
    final count = values['deleted'] ?? values['anonymized'] ??
        values['rowsCleared'] ?? 0;
    return '${_classLabels[name] ?? name}: $count';
  }

  Widget _lastRun() {
    final run = _data!.lastRun;
    if (run == null) return const Text('Not run yet');
    final finished = run.finishedAt.toLocal();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(MaterialLocalizations.of(context).formatMediumDate(finished)),
        Text(TimeOfDay.fromDateTime(finished).format(context)),
        if (run.skippedReason != null) Text(_reason(run.skippedReason!)),
        for (final entry in run.classes.entries) ...[
          Text(_classSummary(entry.key, entry.value)),
          if (entry.value['objectsDeleted'] != null)
            Text('Objects deleted: ${entry.value['objectsDeleted']}'),
          if (entry.value['photosDeleted'] != null)
            Text('Item photos deleted: ${entry.value['photosDeleted']}'),
          if (entry.value['skippedReason'] != null)
            Text(_reason(entry.value['skippedReason'] as String)),
          if ((entry.value['failed'] != null &&
                  entry.value['failed'] != 0) ||
              entry.value['photoFailure'] != null)
            const Text(
              'Some data could not be processed. Try again later.',
            ),
        ],
      ],
    );
  }

  Widget _body() {
    if (_data == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  TestKeys.semantics(
                    TestKeys.adminRetentionRetry,
                    TextButton(
                      key: TestKeys.adminRetentionRetry,
                      onPressed: _load,
                      child: const Text('Retry'),
                    ),
                  ),
                ],
              ),
      );
    }
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (_error != null) Text(_error!),
          TestKeys.semantics(
            TestKeys.adminRetentionEnabled,
            SwitchListTile(
              key: TestKeys.adminRetentionEnabled,
              contentPadding: EdgeInsets.zero,
              title: const Text('Delete old data automatically'),
              value: _data!.enabled,
              onChanged: _busy ? null : _toggle,
            ),
          ),
          const Text(
            'Scheduled every 6 hours. '
            'Preview uses the currently saved settings.',
          ),
          const SizedBox(height: 16),
          for (final field in _fields)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: TestKeys.semantics(
                field.$5,
                TextFormField(
                  key: field.$5,
                  controller: _controllers[field.$1],
                  enabled: !_busy,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: field.$2),
                  validator: (value) {
                    final n = int.tryParse(value ?? '');
                    if (n == null || n < field.$3 || n > field.$4) {
                      return 'Enter a whole number from '
                          '${field.$3} to ${field.$4}.';
                    }
                    return null;
                  },
                ),
              ),
            ),
          TestKeys.semantics(
            TestKeys.adminRetentionSave,
            FilledButton(
              key: TestKeys.adminRetentionSave,
              onPressed: _busy ? null : _save,
              child: const Text('Save'),
            ),
          ),
          TestKeys.semantics(
            TestKeys.adminRetentionPreview,
            OutlinedButton(
              key: TestKeys.adminRetentionPreview,
              onPressed: _busy ? null : _showPreview,
              child: const Text('Preview'),
            ),
          ),
          if (_preview != null) ...[
            const Text('Preview'),
            for (final entry in _preview!.counts.entries)
              Text('${_classLabels[entry.key] ?? entry.key}: ${entry.value}'),
          ],
          const SizedBox(height: 20),
          Text('Last run', style: Theme.of(context).textTheme.titleMedium),
          _lastRun(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Data retention'),
      leading: TestKeys.semantics(
        TestKeys.adminRetentionBack,
        IconButton(
          key: TestKeys.adminRetentionBack,
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
    ),
    body: _body(),
  );
}

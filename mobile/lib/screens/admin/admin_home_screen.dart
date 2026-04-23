import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../models/app_models.dart';
import '../../providers/session_provider.dart';

class AdminHomeScreen extends ConsumerStatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  ConsumerState<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends ConsumerState<AdminHomeScreen> {
  late Future<_AdminDashboardData> _dashboardFuture;
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  bool _isGenerating = false;

  @override
  void initState() {
    super.initState();
    _dashboardFuture = _loadDashboard();
  }

  Future<_AdminDashboardData> _loadDashboard() async {
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return const _AdminDashboardData(pendingMembers: [], batches: []);
    }

    final repository = ref.read(backendRepositoryProvider);
    final date = DateFormat('yyyy-MM-dd').format(_selectedDate);

    final pendingMembers = await repository.pendingMembers(token);
    final batches = await repository.batches(token, date: date);
    return _AdminDashboardData(
      pendingMembers: pendingMembers,
      batches: batches,
    );
  }

  Future<void> _refresh() async {
    final future = _loadDashboard();
    setState(() => _dashboardFuture = future);
    await future;
  }

  @override
  Widget build(BuildContext context) {
    final selectedDateLabel = DateFormat('MMM d, yyyy').format(_selectedDate);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Home'),
        actions: [
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh admin data',
          ),
          TextButton(
            onPressed: () => ref.read(sessionProvider.notifier).logout(),
            child: const Text('Sign Out'),
          ),
        ],
      ),
      body: FutureBuilder<_AdminDashboardData>(
        future: _dashboardFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Failed to load admin data: ${snapshot.error}'),
              ),
            );
          }

          final dashboard =
              snapshot.data ??
              const _AdminDashboardData(pendingMembers: [], batches: []);

          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Sprint 2 admin workflow'),
                      const SizedBox(height: 8),
                      const Text(
                        'Pending approvals and batch generation now hit the live backend.',
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () async {
                              final pickedDate = await showDatePicker(
                                context: context,
                                firstDate: DateTime.now().subtract(
                                  const Duration(days: 30),
                                ),
                                lastDate: DateTime.now().add(
                                  const Duration(days: 365),
                                ),
                                initialDate: _selectedDate,
                              );
                              if (pickedDate != null) {
                                setState(() => _selectedDate = pickedDate);
                                await _refresh();
                              }
                            },
                            icon: const Icon(Icons.calendar_today),
                            label: Text(selectedDateLabel),
                          ),
                          FilledButton.icon(
                            onPressed: _isGenerating
                                ? null
                                : () async {
                                    final messenger = ScaffoldMessenger.of(
                                      context,
                                    );
                                    final session = ref.read(sessionProvider);
                                    final token = session?.accessToken;
                                    if (token == null || token.isEmpty) {
                                      return;
                                    }

                                    setState(() => _isGenerating = true);
                                    try {
                                      await ref
                                          .read(backendRepositoryProvider)
                                          .generateBatches(
                                            token,
                                            date: _selectedDate,
                                          );
                                      messenger.showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Batch generation finished.',
                                          ),
                                        ),
                                      );
                                      await _refresh();
                                    } catch (error) {
                                      messenger.showSnackBar(
                                        SnackBar(content: Text('$error')),
                                      );
                                    } finally {
                                      if (mounted) {
                                        setState(() => _isGenerating = false);
                                      }
                                    }
                                  },
                            icon: const Icon(Icons.hub),
                            label: Text(
                              _isGenerating
                                  ? 'Generating...'
                                  : 'Generate Batches',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Pending Members',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              if (dashboard.pendingMembers.isEmpty)
                const Card(
                  child: ListTile(
                    title: Text('No pending members'),
                    subtitle: Text('New registrations will appear here.'),
                  ),
                ),
              for (final member in dashboard.pendingMembers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: ListTile(
                      title: Text(member.fullName),
                      subtitle: Text(
                        '${member.email} - ${member.contactNumber}',
                      ),
                      trailing: FilledButton(
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final session = ref.read(sessionProvider);
                          final token = session?.accessToken;
                          if (token == null || token.isEmpty) {
                            return;
                          }

                          await ref
                              .read(backendRepositoryProvider)
                              .approveMember(token, member.id);
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text('${member.fullName} approved'),
                            ),
                          );
                          await _refresh();
                        },
                        child: const Text('Approve'),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Text(
                'Batches for $selectedDateLabel',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              if (dashboard.batches.isEmpty)
                const Card(
                  child: ListTile(
                    title: Text('No batches yet'),
                    subtitle: Text(
                      'Generate batches after bookings exist for the selected date.',
                    ),
                  ),
                ),
              for (final batch in dashboard.batches)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: ListTile(
                      title: Text(batch.id),
                      subtitle: Text('${batch.hub} - ${batch.stopCount} stops'),
                      trailing: Text(batch.status),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AdminDashboardData {
  const _AdminDashboardData({
    required this.pendingMembers,
    required this.batches,
  });

  final List<PendingMember> pendingMembers;
  final List<BatchSummary> batches;
}

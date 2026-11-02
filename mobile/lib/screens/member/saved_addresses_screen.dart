import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';
import 'address_form_screen.dart';

class SavedAddressesScreen extends ConsumerStatefulWidget {
  const SavedAddressesScreen({super.key});

  @override
  ConsumerState<SavedAddressesScreen> createState() =>
      _SavedAddressesScreenState();
}

class _SavedAddressesScreenState extends ConsumerState<SavedAddressesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  List<SavedAddress> _senderAddresses = [];
  List<SavedAddress> _recipientAddresses = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String? get _token => ref.read(sessionProvider)?.accessToken;

  Future<void> _load({bool forceRefresh = false}) async {
    final token = _token;
    if (token == null || token.isEmpty) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final repo = ref.read(backendRepositoryProvider);
      final sender = await repo.savedAddresses(
        token,
        isSender: true,
        forceRefresh: forceRefresh,
      );
      final recipient = await repo.savedAddresses(
        token,
        isSender: false,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _senderAddresses = sender;
        _recipientAddresses = recipient;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load addresses. Pull to refresh.';
      });
    }
  }

  Future<void> _delete(SavedAddress address) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AppConfirmationDialog(
        title: 'Delete ${address.label.trim()}?',
        message: 'This removes the saved address. Bookings already made '
            'with it are not affected.',
        confirmLabel: 'Delete',
        destructive: true,
      ),
    );
    if (confirmed != true || !mounted) return;

    final token = _token;
    if (token == null) return;
    try {
      await ref
          .read(backendRepositoryProvider)
          .deleteSavedAddress(token, address.id);
      await _load(forceRefresh: true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to delete address.')),
      );
    }
  }

  /// Opens the full-screen form. The request runs while the form is still
  /// open, so a failed save leaves the member's input on screen to retry.
  Future<void> _openForm({
    required bool isSender,
    SavedAddress? existing,
  }) async {
    // A "saved" snackbar from the last edit would otherwise float over the
    // form's pinned Save button and swallow the tap.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final saved = await Navigator.of(context).push<SavedAddress>(
      MaterialPageRoute(
        builder: (_) => AddressFormScreen(
          isSender: isSender,
          existing: existing,
          addresses: isSender ? _senderAddresses : _recipientAddresses,
          onSubmit: (address) async {
            final token = _token;
            if (token == null) throw StateError('Signed out');
            final repo = ref.read(backendRepositoryProvider);
            if (existing == null) {
              await repo.createSavedAddress(
                token,
                address: address,
                isSender: isSender,
              );
            } else {
              await repo.updateSavedAddress(
                token,
                id: existing.id,
                address: address,
                isSender: isSender,
              );
            }
          },
        ),
      ),
    );
    if (saved == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          existing == null
              ? '${saved.label} saved.'
              : '${saved.label} updated.',
        ),
      ),
    );
    await _load(forceRefresh: true);
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: Column(
        children: [
          CenteredTitleBar(
            title: 'Saved Addresses',
            leading: TestKeys.semantics(
              TestKeys.savedAddressesBack,
              IconButton(
                key: TestKeys.savedAddressesBack,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              ),
            ),
          ),
          Container(
            color: AppColors.surface,
            child: TabBar(
              controller: _tabController,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.textSecondary,
              indicatorColor: AppColors.primary,
              tabs: const [
                Tab(text: 'Pickup Locations'),
                Tab(text: 'Recipients'),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: AppColors.textSecondary),
                          ),
                          const SizedBox(height: 16),
                          TestKeys.semantics(
                            TestKeys.savedAddressesRetry,
                            OutlinedButton(
                              key: TestKeys.savedAddressesRetry,
                              onPressed: () => _load(forceRefresh: true),
                              child: const Text('Retry'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: () => _load(forceRefresh: true),
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _AddressTab(
                          addresses: _senderAddresses,
                          isSender: true,
                          emptyMessage:
                              'No pickup locations saved yet.\nTap + to add one.',
                          onDelete: (a) => _delete(a),
                          onEdit: (a) => _openForm(isSender: true, existing: a),
                          onAdd: () => _openForm(isSender: true),
                        ),
                        _AddressTab(
                          addresses: _recipientAddresses,
                          isSender: false,
                          emptyMessage:
                              'No recipients saved yet.\nTap + to add one.',
                          onDelete: (a) => _delete(a),
                          onEdit: (a) => _openForm(isSender: false, existing: a),
                          onAdd: () => _openForm(isSender: false),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Tab content ───────────────────────────────────────────────────────────────

class _AddressTab extends StatelessWidget {
  const _AddressTab({
    required this.addresses,
    required this.isSender,
    required this.emptyMessage,
    required this.onDelete,
    required this.onEdit,
    required this.onAdd,
  });

  final List<SavedAddress> addresses;
  final bool isSender;
  final String emptyMessage;
  final ValueChanged<SavedAddress> onDelete;
  final ValueChanged<SavedAddress> onEdit;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        addresses.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: TestKeys.semantics(
                    TestKeys.savedAddressesEmpty,
                    EmptyStateCard(
                      key: TestKeys.savedAddressesEmpty,
                      icon: Icons.location_on_outlined,
                      title: isSender
                          ? 'No pickup locations'
                          : 'No saved recipients',
                      message: emptyMessage,
                    ),
                  ),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                itemCount: addresses.length,
                separatorBuilder: (_, i) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final addr = addresses[index];
                  return _AddressCard(
                    address: addr,
                    isSender: isSender,
                    onEdit: () => onEdit(addr),
                    onDelete: () => onDelete(addr),
                  );
                },
              ),
        Positioned(
          bottom: 20,
          right: 16,
          child: TestKeys.semantics(
            TestKeys.savedAddressesAdd,
            FloatingActionButton(
              key: TestKeys.savedAddressesAdd,
              heroTag: isSender ? 'fab_sender' : 'fab_recipient',
              onPressed: onAdd,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              child: const Icon(Icons.add),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Address card ──────────────────────────────────────────────────────────────

class _AddressCard extends StatelessWidget {
  const _AddressCard({
    required this.address,
    required this.isSender,
    required this.onEdit,
    required this.onDelete,
  });

  final SavedAddress address;
  final bool isSender;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    // The label is the member's own nickname for the entry ("Home", "Office").
    // The booking flow falls back to the person's name when the member leaves
    // that field blank, so the same string can arrive as both label and
    // personName — in which case the contact row would just repeat the title.
    final personName = address.personName.trim();
    final showPersonName =
        personName.isNotEmpty &&
        personName.toLowerCase() != address.label.trim().toLowerCase();

    return SurfaceCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: AppColors.primaryTint,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.location_on_outlined,
              size: 18,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  address.label,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  address.address,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                if (showPersonName) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(
                        Icons.person_outline,
                        size: 13,
                        color: AppColors.textTertiary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        personName,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ],
                if (address.contactNumber.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(
                        Icons.phone_outlined,
                        size: 13,
                        color: AppColors.textTertiary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        address.contactNumber,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ],
                if (address.remarks != null && address.remarks!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    address.remarks!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textTertiary,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Column(
            children: [
              TestKeys.semantics(
                TestKeys.savedAddressEdit(address.id),
                IconButton(
                  key: TestKeys.savedAddressEdit(address.id),
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                  onPressed: onEdit,
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(),
                ),
              ),
              const SizedBox(height: 4),
              TestKeys.semantics(
                TestKeys.savedAddressDelete(address.id),
                IconButton(
                  key: TestKeys.savedAddressDelete(address.id),
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  onPressed: onDelete,
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

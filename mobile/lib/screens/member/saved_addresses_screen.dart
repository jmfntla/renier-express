import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/maps_config.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../services/places_service.dart';
import '../../utils/validators.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/form_scroll.dart';
import 'address_picker_screen.dart';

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

  Future<void> _showAddDialog({required bool isSender}) async {
    final result = await showDialog<SavedAddress>(
      context: context,
      builder: (ctx) => _AddressFormDialog(
        isSender: isSender,
        addresses: isSender ? _senderAddresses : _recipientAddresses,
      ),
    );
    if (result == null) return;

    final token = _token;
    if (token == null) return;

    try {
      await ref
          .read(backendRepositoryProvider)
          .createSavedAddress(token, address: result, isSender: isSender);
      await _load(forceRefresh: true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to save address.')));
    }
  }

  Future<void> _showEditDialog(
    SavedAddress address, {
    required bool isSender,
  }) async {
    final result = await showDialog<SavedAddress>(
      context: context,
      builder: (ctx) => _AddressFormDialog(
        isSender: isSender,
        existing: address,
        addresses: isSender ? _senderAddresses : _recipientAddresses,
      ),
    );
    if (result == null) return;

    final token = _token;
    if (token == null) return;

    try {
      await ref
          .read(backendRepositoryProvider)
          .updateSavedAddress(
            token,
            id: address.id,
            address: result,
            isSender: isSender,
          );
      await _load(forceRefresh: true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to update address.')),
      );
    }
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
                          onEdit: (a) => _showEditDialog(a, isSender: true),
                          onAdd: () => _showAddDialog(isSender: true),
                        ),
                        _AddressTab(
                          addresses: _recipientAddresses,
                          isSender: false,
                          emptyMessage:
                              'No recipients saved yet.\nTap + to add one.',
                          onDelete: (a) => _delete(a),
                          onEdit: (a) => _showEditDialog(a, isSender: false),
                          onAdd: () => _showAddDialog(isSender: false),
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

// ── Add / Edit form dialog ────────────────────────────────────────────────────

class _AddressFormDialog extends StatefulWidget {
  const _AddressFormDialog({
    required this.isSender,
    required this.addresses,
    this.existing,
  });

  final bool isSender;
  final SavedAddress? existing;
  final List<SavedAddress> addresses;

  @override
  State<_AddressFormDialog> createState() => _AddressFormDialogState();
}

class _AddressFormDialogState extends State<_AddressFormDialog> {
  /// A nickname, not a sentence. Capped by a formatter rather than an error,
  /// since there is nothing useful to say to someone typing a 60th character
  /// into "Home".
  static const _labelMaxLength = 40;

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _contactCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _remarksCtrl;
  double? _latitude;
  double? _longitude;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _labelCtrl = TextEditingController(text: e?.label ?? '');
    _nameCtrl = TextEditingController(text: e?.personName ?? '');
    _contactCtrl = TextEditingController(text: e?.contactNumber ?? '');
    _addressCtrl = TextEditingController(text: e?.address ?? '');
    _remarksCtrl = TextEditingController(text: e?.remarks ?? '');
    _latitude = e?.lat;
    _longitude = e?.lng;
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _nameCtrl.dispose();
    _contactCtrl.dispose();
    _addressCtrl.dispose();
    _remarksCtrl.dispose();
    super.dispose();
  }

  bool get _hasCoordinates {
    final lat = _latitude;
    final lng = _longitude;
    return lat != null &&
        lng != null &&
        lat.isFinite &&
        lng.isFinite &&
        lat.abs() <= 90 &&
        lng.abs() <= 180 &&
        (lat != 0 || lng != 0);
  }

  String? _validateLabel(String? value) {
    final required = Validators.required(value, label: 'Label');
    if (required != null) return required;
    final label = value!.trim();
    for (final address in widget.addresses) {
      if (address.id != widget.existing?.id &&
          address.label.trim().toLowerCase() == label.toLowerCase()) {
        return 'You already have an address called ${address.label.trim()}. '
            'Use a different name, such as ${address.label.trim()}, Malolos.';
      }
    }
    return null;
  }

  Future<void> _pickAddress() async {
    final fallback = widget.isSender
        ? MapsConfig.fallbackPickup
        : MapsConfig.fallbackDropoff;
    final selection = await Navigator.of(context).push<AddressSelection>(
      MaterialPageRoute(
        builder: (_) => AddressPickerScreen(
          title: widget.isSender ? 'Pickup Address' : 'Delivery Address',
          initialAddress: _hasCoordinates ? _addressCtrl.text : '',
          initialLatitude: _hasCoordinates ? _latitude! : fallback.latitude,
          initialLongitude: _hasCoordinates ? _longitude! : fallback.longitude,
        ),
      ),
    );
    if (selection == null || !mounted) return;
    setState(() {
      _addressCtrl.text = selection.address;
      _latitude = selection.latitude;
      _longitude = selection.longitude;
    });
    _formKey.currentState?.validate();
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;
    final title = isEditing
        ? 'Edit Address'
        : widget.isSender
        ? 'Add Pickup Location'
        : 'Add Recipient';

    return AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('* Required'),
              const SizedBox(height: 12),
              TestKeys.semantics(
                TestKeys.savedAddressesDialogLabel,
                TextFormField(
                  key: TestKeys.savedAddressesDialogLabel,
                  controller: _labelCtrl,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: InputFormatters.maxLength(_labelMaxLength),
                  decoration: const InputDecoration(
                    labelText: 'Label *',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    hintText: 'Each name must be different',
                    errorMaxLines: 5,
                  ),
                  validator: _validateLabel,
                ),
              ),
              const SizedBox(height: 12),
              TestKeys.semantics(
                TestKeys.savedAddressesDialogAddress,
                TextFormField(
                  key: TestKeys.savedAddressesDialogAddress,
                  controller: _addressCtrl,
                  readOnly: true,
                  onTap: _pickAddress,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  maxLines: 2,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: InputFormatters.maxLength(
                    InputRules.addressMaxLength,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Address *',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    hintText: 'Tap to pick on the map',
                    suffixIcon: Icon(Icons.map_outlined),
                    errorMaxLines: 3,
                  ),
                  validator: (v) =>
                      !_hasCoordinates ||
                          v == null ||
                          v.trim().isEmpty ||
                          looksLikeCoordinatePair(v)
                      ? 'Pick this address on the map before saving.'
                      : Validators.address(v, label: 'Address'),
                ),
              ),
              const SizedBox(height: 12),
              TestKeys.semantics(
                TestKeys.savedAddressesDialogName,
                TextFormField(
                  key: TestKeys.savedAddressesDialogName,
                  controller: _nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: InputFormatters.personName(),
                  decoration: InputDecoration(
                    labelText: widget.isSender
                        ? 'Your name *'
                        : 'Recipient name *',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    hintText: widget.isSender
                        ? 'Juan Dela Cruz'
                        : 'Maria Santos',
                  ),
                  validator: (v) => Validators.personName(
                    v,
                    label: widget.isSender ? 'Your name' : 'Recipient name',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TestKeys.semantics(
                TestKeys.savedAddressesDialogContact,
                TextFormField(
                  key: TestKeys.savedAddressesDialogContact,
                  controller: _contactCtrl,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: InputFormatters.phone(),
                  decoration: InputDecoration(
                    labelText: widget.isSender
                        ? 'Your contact *'
                        : 'Recipient contact *',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    hintText: widget.isSender ? '09171234567' : '09281234567',
                  ),
                  // "At least 7 characters" let "1234567" through, and the whole
                  // point of saving a contact is that a rider can ring it.
                  validator: (v) => Validators.philippineMobile(
                    v,
                    label: widget.isSender
                        ? 'Your contact'
                        : 'Recipient contact',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TestKeys.semantics(
                TestKeys.savedAddressesDialogNotes,
                TextFormField(
                  key: TestKeys.savedAddressesDialogNotes,
                  controller: _remarksCtrl,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  maxLines: 2,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: InputFormatters.maxLength(
                    InputRules.notesMaxLength,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    hintText:
                        'Green gate beside the sari-sari store, ring twice',
                  ),
                  validator: (v) => Validators.notes(v, label: 'Notes'),
                ),
              ),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 22),
      actions: [
        TestKeys.semantics(
          TestKeys.savedAddressesDialogCancel,
          TextButton(
            key: TestKeys.savedAddressesDialogCancel,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
        ),
        TestKeys.semantics(
          TestKeys.savedAddressesDialogSave,
          FilledButton(
            key: TestKeys.savedAddressesDialogSave,
            onPressed: () {
              if (!_formKey.currentState!.validate()) {
                scrollToFirstFormError(_formKey.currentContext);
                return;
              }
              final address = SavedAddress(
                id:
                    widget.existing?.id ??
                    DateTime.now().millisecondsSinceEpoch.toString(),
                label: _labelCtrl.text.trim(),
                personName: _nameCtrl.text.trim(),
                contactNumber: _contactCtrl.text.trim(),
                address: _addressCtrl.text.trim(),
                lat: _latitude!,
                lng: _longitude!,
                remarks: _remarksCtrl.text.trim().isNotEmpty
                    ? _remarksCtrl.text.trim()
                    : null,
              );
              Navigator.of(context).pop(address);
            },
            child: Text(isEditing ? 'Save' : 'Add'),
          ),
        ),
      ],
    );
  }
}

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hand_signature/signature.dart';
import 'package:image_picker/image_picker.dart';

import '../../config/design_tokens.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';

class RiderRouteScreen extends ConsumerStatefulWidget {
  const RiderRouteScreen({super.key});

  @override
  ConsumerState<RiderRouteScreen> createState() => _RiderRouteScreenState();
}

class _RiderRouteScreenState extends ConsumerState<RiderRouteScreen> {
  late Future<List<RouteStop>> _routeFuture;

  @override
  void initState() {
    super.initState();
    _routeFuture = _load();
  }

  Future<List<RouteStop>> _load() {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(const []);
    }
    return ref.read(backendRepositoryProvider).riderTodayRoute(token);
  }

  Future<void> _refresh() async {
    final future = _load();
    setState(() => _routeFuture = future);
    await future;
  }

  Future<void> _openActions(RouteStop stop) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    final detail = await ref
        .read(backendRepositoryProvider)
        .bookingDetail(token, stop.orderId);
    if (!mounted) {
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final navigator = Navigator.of(sheetContext);
        final messenger = ScaffoldMessenger.of(context);
        return _RiderActionSheet(
          detail: detail,
          stop: stop,
          onStatusUpdate: (toStatus, remarks) async {
            await ref
                .read(backendRepositoryProvider)
                .updateOrderStatus(
                  token,
                  detail.id,
                  toStatus: toStatus,
                  remarks: remarks,
                );
            if (!mounted) {
              return;
            }
            navigator.pop();
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  'Updated ${detail.referenceCode} to ${formatStatusLabel(toStatus)}.',
                ),
              ),
            );
            await _refresh();
          },
          onSubmitPod: (paymentStatus, remarks, photo, signatureBytes) async {
            final photoPath = await ref
                .read(uploadServiceProvider)
                .uploadImage(
                  accessToken: token,
                  bucket: 'pod-photos',
                  file: photo,
                  orderId: detail.id,
                  stopId: stop.stopId,
                );
            final signaturePath = await ref
                .read(uploadServiceProvider)
                .uploadSignature(
                  accessToken: token,
                  pngBytes: signatureBytes,
                  orderId: detail.id,
                  stopId: stop.stopId,
                );

            await ref
                .read(backendRepositoryProvider)
                .submitPod(
                  token,
                  detail.id,
                  stopId: stop.stopId,
                  photoPath: photoPath,
                  signaturePath: signaturePath,
                  paymentStatus: paymentStatus,
                  remarks: remarks,
                );
            if (!mounted) {
              return;
            }
            navigator.pop();
            messenger.showSnackBar(
              SnackBar(
                content: Text('POD submitted for ${detail.referenceCode}.'),
              ),
            );
            await _refresh();
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: FutureBuilder<List<RouteStop>>(
        future: _routeFuture,
        builder: (context, snapshot) {
          final stops = snapshot.data ?? const <RouteStop>[];
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                CenteredTitleBar(
                  title: 'Today\'s Route',
                  leading: IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: snapshot.connectionState == ConnectionState.waiting
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : snapshot.hasError
                      ? EmptyStateCard(
                          icon: Icons.error_outline_rounded,
                          title: 'Unable to load route',
                          message: '${snapshot.error}',
                        )
                      : stops.isEmpty
                      ? const EmptyStateCard(
                          icon: Icons.route_rounded,
                          title: 'No assigned route today',
                          message:
                              'Optimized rider batches will appear here once assigned.',
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Stops in sequence',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 12),
                            ...stops.map(
                              (stop) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: SurfaceCard(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 16,
                                            child: Text('${stop.sequence}'),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${stop.type} - ${stop.contactName}',
                                                  style: Theme.of(
                                                    context,
                                                  ).textTheme.titleMedium,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(stop.address),
                                              ],
                                            ),
                                          ),
                                          InfoPill(
                                            label: stop.status,
                                            backgroundColor: stop.isCompleted
                                                ? const Color(0xFFE8FFF2)
                                                : const Color(0xFFFFF4E8),
                                            foregroundColor: stop.isCompleted
                                                ? const Color(0xFF0E9F6E)
                                                : const Color(0xFFD97706),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Batch ${stop.batchId} - ${stop.scheduledDate}',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                      const SizedBox(height: 12),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: OutlinedButton(
                                          onPressed: () => _openActions(stop),
                                          child: const Text('Manage Stop'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

typedef _SubmitPodCallback =
    Future<void> Function(
      String paymentStatus,
      String? remarks,
      XFile photo,
      Uint8List signatureBytes,
    );

class _RiderActionSheet extends StatefulWidget {
  const _RiderActionSheet({
    required this.detail,
    required this.stop,
    required this.onStatusUpdate,
    required this.onSubmitPod,
  });

  final BookingDetail detail;
  final RouteStop stop;
  final Future<void> Function(String toStatus, String? remarks) onStatusUpdate;
  final _SubmitPodCallback onSubmitPod;

  @override
  State<_RiderActionSheet> createState() => _RiderActionSheetState();
}

class _RiderActionSheetState extends State<_RiderActionSheet> {
  final _remarksController = TextEditingController();
  final _imagePicker = ImagePicker();
  late final HandSignatureControl _signatureControl;
  XFile? _podPhoto;
  String _paymentStatus = 'paid';
  bool _hasSignature = false;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _signatureControl = HandSignatureControl();
    _signatureControl.addListener(_syncSignatureState);
  }

  @override
  void dispose() {
    _signatureControl.removeListener(_syncSignatureState);
    _signatureControl.dispose();
    _remarksController.dispose();
    super.dispose();
  }

  void _syncSignatureState() {
    final hasSignature = _signatureControl.isFilled;
    if (mounted && hasSignature != _hasSignature) {
      setState(() => _hasSignature = hasSignature);
    }
  }

  @override
  Widget build(BuildContext context) {
    final actions = _actionsForStatus(widget.detail.status, widget.stop.type);
    final showsPodCapture = actions.contains('submit_pod');
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.detail.referenceCode,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(
              widget.stop.contactName,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text('Current status: ${formatStatusLabel(widget.detail.status)}'),
            const SizedBox(height: 12),
            TextField(
              controller: _remarksController,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'Remarks for this stop',
              ),
            ),
            if (showsPodCapture) ...[
              const SizedBox(height: 16),
              _buildPodCapture(context),
            ],
            const SizedBox(height: 16),
            if (actions.isEmpty)
              const Text('No available actions for this stop right now.')
            else
              ...actions.map(
                (action) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: action == 'submit_pod'
                      ? ElevatedButton.icon(
                          onPressed: _isBusy
                              ? null
                              : () => _submitPod(
                                  context,
                                  _remarksController.text,
                                ),
                          icon: const Icon(Icons.verified_rounded),
                          label: Text(
                            _isBusy ? 'Submitting POD...' : 'Submit POD',
                          ),
                        )
                      : OutlinedButton(
                          onPressed: _isBusy
                              ? null
                              : () => _runStatusAction(
                                  action,
                                  _remarksController.text,
                                ),
                          child: Text(_labelForAction(action)),
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPodCapture(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Proof of delivery',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _podPhoto == null
                      ? AppColors.primaryTint
                      : AppColors.tealTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _podPhoto == null
                      ? Icons.photo_camera_outlined
                      : Icons.check_rounded,
                  color: _podPhoto == null ? AppColors.primary : AppColors.teal,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _podPhoto == null
                      ? 'Delivery photo required'
                      : 'Delivery photo ready',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              TextButton.icon(
                onPressed: _isBusy ? null : _capturePhoto,
                icon: const Icon(Icons.photo_camera_rounded, size: 18),
                label: Text(_podPhoto == null ? 'Capture' : 'Retake'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                'Recipient signature',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            TextButton.icon(
              onPressed: _isBusy || !_hasSignature ? null : _clearSignature,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Clear'),
            ),
          ],
        ),
        Container(
          height: 180,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _hasSignature ? AppColors.teal : AppColors.borderStrong,
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: HandSignature(
                  control: _signatureControl,
                  drawer: const ShapeSignatureDrawer(
                    color: AppColors.textPrimary,
                    width: 2,
                    maxWidth: 6,
                  ),
                ),
              ),
              if (!_hasSignature)
                Center(
                  child: Text(
                    'Sign here',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: AppColors.textTertiary,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(
              value: 'paid',
              icon: Icon(Icons.payments_outlined),
              label: Text('Paid'),
            ),
            ButtonSegment(
              value: 'unpaid',
              icon: Icon(Icons.pending_actions_outlined),
              label: Text('Unpaid'),
            ),
          ],
          selected: {_paymentStatus},
          onSelectionChanged: _isBusy
              ? null
              : (selection) {
                  setState(() => _paymentStatus = selection.first);
                },
        ),
      ],
    );
  }

  Future<void> _capturePhoto() async {
    final photo = await _imagePicker.pickImage(
      source: ImageSource.camera,
      imageQuality: 80,
      maxWidth: 1024,
    );
    if (photo != null && mounted) {
      setState(() => _podPhoto = photo);
    }
  }

  void _clearSignature() {
    _signatureControl.clear();
  }

  List<String> _actionsForStatus(String status, String stopType) {
    if (stopType == 'PICKUP') {
      switch (status) {
        case 'assigned':
          return ['picked_up'];
        case 'picked_up':
          return ['in_transit'];
        case 'in_transit':
          return ['arrived_at_hub'];
      }
    }

    if (stopType == 'DELIVERY') {
      switch (status) {
        case 'assigned':
        case 'in_transit':
        case 'arrived_at_hub':
          return ['out_for_delivery'];
        case 'out_for_delivery':
          return ['submit_pod', 'failed_attempt'];
        case 'failed_attempt':
          return ['rescheduled'];
      }
    }

    return const [];
  }

  String _labelForAction(String action) {
    switch (action) {
      case 'picked_up':
        return 'Mark Picked Up';
      case 'in_transit':
        return 'Mark In Transit';
      case 'arrived_at_hub':
        return 'Mark Arrived at Hub';
      case 'out_for_delivery':
        return 'Mark Out for Delivery';
      case 'failed_attempt':
        return 'Mark Failed Attempt';
      case 'rescheduled':
        return 'Reschedule Delivery';
      default:
        return formatStatusLabel(action);
    }
  }

  Future<void> _runStatusAction(String toStatus, String? remarks) async {
    setState(() => _isBusy = true);
    try {
      await widget.onStatusUpdate(toStatus, remarks);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _submitPod(BuildContext context, String? remarks) async {
    final messenger = ScaffoldMessenger.of(context);

    if (_podPhoto == null) {
      await _capturePhoto();
      if (!mounted || _podPhoto == null) {
        return;
      }
    }

    if (!_signatureControl.isFilled) {
      _showPodError(messenger, 'Recipient signature is required.');
      return;
    }

    final signatureImage = await _signatureControl.toImage(
      width: 900,
      height: 360,
      color: AppColors.textPrimary,
      background: Colors.white,
      strokeWidth: 2,
      maxStrokeWidth: 6,
    );
    if (!mounted) {
      return;
    }
    final signatureBytes = signatureImage?.buffer.asUint8List(
      signatureImage.offsetInBytes,
      signatureImage.lengthInBytes,
    );
    if (signatureBytes == null || signatureBytes.isEmpty) {
      _showPodError(messenger, 'Unable to export the signature image.');
      return;
    }

    setState(() => _isBusy = true);
    try {
      await widget.onSubmitPod(
        _paymentStatus,
        remarks,
        _podPhoto!,
        signatureBytes,
      );
    } catch (error) {
      if (mounted) {
        _showPodError(messenger, _describeError(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  void _showPodError(ScaffoldMessengerState messenger, String message) {
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  String _describeError(Object error) {
    return error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
  }
}

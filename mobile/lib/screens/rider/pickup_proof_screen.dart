import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../config/design_tokens.dart';
import '../../config/runtime_env.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../utils/simulated_clock.dart';
import '../../utils/validators.dart';
import '../../widgets/app_ui.dart';

class PickupProofScreen extends ConsumerStatefulWidget {
  const PickupProofScreen({
    required this.orderId,
    required this.stopId,
    super.key,
    this.routeStop,
  });

  final String orderId;
  final String stopId;
  final RouteStop? routeStop;

  @override
  ConsumerState<PickupProofScreen> createState() => _PickupProofScreenState();
}

class _PickupProofScreenState extends ConsumerState<PickupProofScreen> {
  final _remarksController = TextEditingController();
  final _imagePicker = ImagePicker();
  late Future<BookingDetail> _detailFuture;
  late DateTime _capturedAt;

  XFile? _photo;
  Uint8List? _photoBytes;
  Position? _position;
  String? _locationError;
  bool _isSubmitting = false;
  String _submitStep = 'Preparing proof of pickup...';
  String? _lastSubmitStep;

  @override
  void initState() {
    super.initState();
    _capturedAt = SimulatedClock.now();
    _remarksController.addListener(_syncFormState);
    _detailFuture = _loadDetail();
    _captureLocation();
  }

  @override
  void dispose() {
    _remarksController.removeListener(_syncFormState);
    _remarksController.dispose();
    super.dispose();
  }

  Future<BookingDetail> _loadDetail() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.error('You need to sign in again.');
    }
    return ref
        .read(backendRepositoryProvider)
        .bookingDetail(token, widget.orderId);
  }

  void _syncFormState() {
    if (mounted) {
      setState(() {});
    }
  }

  bool get _canSubmit => !_isSubmitting && _photo != null;

  bool get _isTestMode => RuntimeEnv.env == 'test';

  Future<void> _captureLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() => _locationError = 'Location unavailable');
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        setState(() => _locationError = 'Location permission denied');
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (mounted) {
        setState(() => _position = position);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _locationError = 'Location unavailable');
      }
    }
  }

  Future<void> _capturePhoto() async {
    try {
      final photo = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 82,
        maxWidth: 1280,
      );
      if (photo == null) {
        return;
      }
      final bytes = await photo.readAsBytes();
      if (mounted) {
        setState(() {
          _photo = photo;
          _photoBytes = bytes;
        });
      }
    } catch (error) {
      if (mounted) {
        _showError('Photo capture failed. ${_describeError(error)}');
      }
    }
  }

  void _useTestPhoto() {
    final bytes = base64Decode(_testPhotoJpegBase64);
    setState(() {
      _photo = XFile.fromData(
        bytes,
        name: 'pickup-proof-test.jpg',
        mimeType: 'image/jpeg',
      );
      _photoBytes = bytes;
    });
  }

  Future<void> _confirmAndSubmit(BookingDetail detail) async {
    FocusScope.of(context).unfocus();
    setState(() => _lastSubmitStep = 'Confirming pickup completion...');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppConfirmationDialog(
        title: 'Complete This Pickup?',
        message: [
          if (_remarksController.text.trim().isNotEmpty)
            'Remarks: ${_remarksController.text.trim()}',
          'This will save proof of pickup and move the stop to picked up.',
        ].join('\n\n'),
        confirmLabel: 'Yes, Submit',
      ),
    );

    if (confirmed == true) {
      await _submit(detail);
    } else if (mounted) {
      setState(() => _lastSubmitStep = null);
    }
  }

  Future<void> _submit(BookingDetail detail) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty || _photo == null) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitStep = 'Preparing proof of pickup...';
    });
    try {
      final photoPath = await _runSubmitStep(
        'Uploading pickup photo...',
        () => ref
            .read(uploadServiceProvider)
            .uploadImage(
              accessToken: token,
              bucket: 'pickup-photos',
              file: _photo!,
              orderId: detail.id,
              stopId: widget.stopId,
            ),
      );

      await _runSubmitStep(
        'Saving proof of pickup...',
        () => ref
            .read(backendRepositoryProvider)
            .submitPickupProof(
              token,
              detail.id,
              stopId: widget.stopId,
              photoPath: photoPath,
              remarks: _remarksController.text,
              latitude: _position?.latitude,
              longitude: _position?.longitude,
            ),
      );

      if (!mounted) {
        return;
      }
      setState(() => _lastSubmitStep = 'Pickup completed.');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Proof of pickup submitted for ${detail.referenceCode}.',
          ),
        ),
      );
      context.pop(true);
    } catch (error) {
      if (mounted) {
        _showError(_describeError(error));
        setState(() => _lastSubmitStep = _describeError(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<T> _runSubmitStep<T>(String label, Future<T> Function() action) async {
    if (mounted) {
      setState(() {
        _submitStep = label;
        _lastSubmitStep = label;
      });
    }
    return action();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _describeError(Object error) {
    return describeError(ref, error, fallback: 'Something went wrong.');
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: FutureBuilder<BookingDetail>(
        future: _detailFuture,
        builder: (context, snapshot) {
          final detail = snapshot.data;
          return Column(
            children: [
              CenteredTitleBar(
                title: 'Pickup Proof',
                leading: TestKeys.semantics(
                  TestKeys.riderPickupBack,
                  IconButton(
                    key: TestKeys.riderPickupBack,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      LucideIcons.chevronLeft,
                      size: 18,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                      child: snapshot.connectionState == ConnectionState.waiting
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 48),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          : snapshot.hasError
                          ? TestKeys.semantics(
                              TestKeys.riderPickupError,
                              EmptyStateCard(
                                key: TestKeys.riderPickupError,
                                icon: LucideIcons.circleAlert,
                                title: 'Unable to load pickup',
                                message: describeError(ref, snapshot.error),
                              ),
                            )
                          : detail == null
                          ? TestKeys.semantics(
                              TestKeys.riderPickupNotFound,
                              const EmptyStateCard(
                                key: TestKeys.riderPickupNotFound,
                                icon: LucideIcons.route,
                                title: 'Pickup stop not found',
                                message:
                                    'The selected pickup stop could not be loaded.',
                              ),
                            )
                          : _buildContent(context, detail),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, BookingDetail detail) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          detail.referenceCode,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textTertiary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: InfoPill(
            label: 'Proof of Pickup Required',
            backgroundColor: AppColors.primaryTint,
            foregroundColor: AppColors.primary,
          ),
        ),
        const SizedBox(height: 16),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(title: 'Pickup Stop'),
              const SizedBox(height: 10),
              Text(
                detail.pickupAddress,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              _PickupInfoLine(
                label: 'Sender',
                value: detail.pickupContactName ?? detail.orderedByName ?? '-',
              ),
              if ((detail.pickupContactNumber ?? '').trim().isNotEmpty)
                _PickupInfoLine(
                  label: 'Sender contact',
                  value: detail.pickupContactNumber!,
                ),
              _PickupInfoLine(
                label: 'Pickup date',
                value: formatPhilippineRaw(detail.pickupDate, 'MMM d, yyyy'),
              ),
              _PickupInfoLine(
                label: 'Captured at',
                value: formatPhilippineCalendarDate(
                  _capturedAt,
                  'MMM d, yyyy • h:mm a',
                ),
              ),
              if (_locationError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _locationError!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(title: 'Pickup Photo'),
              const SizedBox(height: 12),
              if (_photoBytes != null)
                ClipRRect(
                  borderRadius: const BorderRadius.all(AppRadii.md),
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: Image.memory(_photoBytes!, fit: BoxFit.cover),
                  ),
                )
              else
                const _PickupCameraPlaceholder(),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TestKeys.semantics(
                      TestKeys.popCameraButton,
                      ElevatedButton.icon(
                        key: TestKeys.popCameraButton,
                        onPressed: _isSubmitting ? null : _capturePhoto,
                        icon: const Icon(LucideIcons.camera),
                        label: Text(
                          _photo == null ? 'Capture Photo' : 'Retake Photo',
                        ),
                      ),
                    ),
                  ),
                  if (_isTestMode) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: TestKeys.semantics(
                        TestKeys.popUseTestPhoto,
                        OutlinedButton(
                          key: TestKeys.popUseTestPhoto,
                          onPressed: _isSubmitting ? null : _useTestPhoto,
                          child: const Text('Use Test Photo'),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Remarks', style: fieldLabelStyle(context)),
              const SizedBox(height: 12),
              TestKeys.semantics(
                TestKeys.popRemarks,
                TextField(
                  key: TestKeys.popRemarks,
                  controller: _remarksController,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  // No Form around this box, so the cap is a formatter: the
                  // note stops at the length the API accepts rather than being
                  // rejected after the rider has typed past it.
                  inputFormatters: InputFormatters.maxLength(
                    InputRules.notesMaxLength,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Parcel collected from the guard house, 2 boxes',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_lastSubmitStep != null) ...[
                Text(
                  _lastSubmitStep!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              SizedBox(
                width: double.infinity,
                child: TestKeys.semantics(
                  TestKeys.popSubmit,
                  ElevatedButton(
                    key: TestKeys.popSubmit,
                    onPressed: _canSubmit
                        ? () => _confirmAndSubmit(detail)
                        : null,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                    child: Text(
                      _isSubmitting ? _submitStep : 'Submit Proof of Pickup',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PickupInfoLine extends StatelessWidget {
  const _PickupInfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(value, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

class _PickupCameraPlaceholder extends StatelessWidget {
  const _PickupCameraPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 220,
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: const BorderRadius.all(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            LucideIcons.camera,
            size: 34,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: 10),
          Text(
            'Capture a clear pickup photo',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Pickup photo required',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

const _testPhotoJpegBase64 =
    '/9j/4AAQSkZJRgABAQAASABIAAD/4QBMRXhpZgAATU0AKgAAAAgAAYdpAAQAAAABAAAAGgAAAAAAA6ABAAMAAAABAAEAAKACAAQAAAABAAAAAaADAAQAAAABAAAAAQAAAAD/7QA4UGhvdG9zaG9wIDMuMAA4QklNBAQAAAAAAAA4QklNBCUAAAAAABDUHYzZjwCyBOmACZjs+EJ+/8AAEQgAAQABAwEiAAIRAQMRAf/EAB8AAAEFAQEBAQEBAAAAAAAAAAABAgMEBQYHCAkKC//EALUQAAIBAwMCBAMFBQQEAAABfQECAwAEEQUSITFBBhNRYQcicRQygZGhCCNCscEVUtHwJDNicoIJChYXGBkaJSYnKCkqNDU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6g4SFhoeIiYqSk5SVlpeYmZqio6Slpqeoqaqys7S1tre4ubrCw8TFxsfIycrS09TV1tfY2drh4uPk5ebn6Onq8fLz9PX29/j5+v/EAB8BAAMBAQEBAQEBAQEAAAAAAAABAgMEBQYHCAkKC//EALURAAIBAgQEAwQHBQQEAAECdwABAgMRBAUhMQYSQVEHYXETIjKBCBRCkaGxwQkjM1LwFWJy0QoWJDThJfEXGBkaJicoKSo1Njc4OTpDREVGR0hJSlNUVVZXWFlaY2RlZmdoaWpzdHV2d3h5eoKDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uLj5OXm5+jp6vLz9PX29/j5+v/bAEMAAgICAgICAwICAwUDAwMFBgUFBQUGCAYGBgYGCAoICAgICAgKCgoKCgoKCgwMDAwMDA4ODg4ODw8PDw8PDw8PD//bAEMBAgICBAQEBwQEBxALCQsQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEP/dAAQAAf/aAAwDAQACEQMRAD8A/fyiiigD/9k=';

import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:hand_signature/signature.dart';
import 'package:image_picker/image_picker.dart';

import '../../config/design_tokens.dart';
import '../../config/runtime_env.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../services/pod_outbox.dart';
import '../../services/pod_draft_store.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../utils/simulated_clock.dart';
import '../../utils/validators.dart';
import '../../widgets/app_ui.dart';

class DeliveryPodScreen extends ConsumerStatefulWidget {
  const DeliveryPodScreen({
    required this.orderId,
    required this.stopId,
    super.key,
    this.routeStop,
  });

  final String orderId;
  final String stopId;
  final RouteStop? routeStop;

  @override
  ConsumerState<DeliveryPodScreen> createState() => _DeliveryPodScreenState();
}

class _DeliveryPodScreenState extends ConsumerState<DeliveryPodScreen> {
  final _receivedByController = TextEditingController();
  final _remarksController = TextEditingController();
  final _amountCollectedController = TextEditingController();
  final _shortfallReasonController = TextEditingController();
  Uint8List? _pendingSignatureBytes;
  final _imagePicker = ImagePicker();
  late final HandSignatureControl _signatureControl;
  late Future<BookingDetail> _detailFuture;
  late DateTime _capturedAt;

  XFile? _photo;
  Uint8List? _photoBytes;
  Position? _position;
  String _paymentStatus = 'paid';
  String? _locationError;
  String? _gpsError;
  bool _hasSignature = false;
  bool _isSubmitting = false;
  bool _isCapturingPhoto = false;
  bool _isHandlingExit = false;
  bool _photoIsPersisted = false;
  String _initialAmountCollected = '';
  String _initialPaymentStatus = 'paid';
  bool _isDrawingSignature = false;
  bool _gpsActive = false;
  bool _gpsStarted = false;
  bool _isPostingGps = false;
  bool _useTestSignature = false;
  String _submitStep = 'Preparing proof of delivery...';
  String? _lastSubmitStep;
  Timer? _gpsTimer;

  @override
  void initState() {
    super.initState();
    _capturedAt = SimulatedClock.now();
    _signatureControl = HandSignatureControl();
    _signatureControl.addListener(_syncSignatureState);
    _remarksController.addListener(_syncFormState);
    _detailFuture = _loadDetail();
    _captureLocation();
  }

  @override
  void dispose() {
    _stopGpsTracking();
    _signatureControl.removeListener(_syncSignatureState);
    _signatureControl.dispose();
    _remarksController.removeListener(_syncFormState);
    _remarksController.dispose();
    _amountCollectedController.dispose();
    _shortfallReasonController.dispose();
    _receivedByController.dispose();
    super.dispose();
  }

  Future<BookingDetail> _loadDetail() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.error('You need to sign in again.');
    }
    final detail = await ref
        .read(backendRepositoryProvider)
        .bookingDetail(token, widget.orderId);
    if (!mounted) return detail;
    await _restorePhotoDraft(detail);
    if (mounted && (detail.totalCollectionAmount ?? 0) > 0) {
      setState(() {
        _paymentStatus = detail.paymentStatus ?? 'unpaid';
        _initialPaymentStatus = _paymentStatus;
        if (_amountCollectedController.text.trim().isEmpty &&
            detail.totalCollectionAmount != null) {
          _amountCollectedController.text = detail.totalCollectionAmount!
              .toStringAsFixed(2);
          _initialAmountCollected = _amountCollectedController.text;
        }
      });
    }
    if (mounted && detail.status == 'out_for_delivery') {
      _startGpsTracking();
    }
    return detail;
  }

  // A completed or otherwise inactive stop must never show an abandoned photo.
  bool _canRestorePhotoDraft(BookingDetail detail) =>
      detail.status == 'out_for_delivery';

  Future<void> _restorePhotoDraft(BookingDetail detail) async {
    final store = ref.read(podDraftStoreProvider);
    if (!_canRestorePhotoDraft(detail)) {
      await store.remove(widget.stopId);
      return;
    }
    final draft = await store.load(widget.stopId);
    if (!mounted || draft == null) return;
    setState(() {
      _photo = XFile.fromData(
        draft.photoBytes,
        name: 'pod-${widget.stopId}.jpg',
        mimeType: 'image/jpeg',
      );
      _photoBytes = draft.photoBytes;
      _capturedAt = draft.capturedAt;
      _photoIsPersisted = true;
    });
  }

  // Saved photos survive leaving. Only unpersisted rider input (or a failed
  // photo save) needs a warning; automatic collection defaults are not edits.
  bool get _hasUnsavedChanges =>
      (_photo != null && !_photoIsPersisted) ||
      _hasSignature ||
      _useTestSignature ||
      _receivedByController.text.trim().isNotEmpty ||
      _remarksController.text.trim().isNotEmpty ||
      _amountCollectedController.text.trim() != _initialAmountCollected ||
      _shortfallReasonController.text.trim().isNotEmpty ||
      _paymentStatus != _initialPaymentStatus;

  // Do not dispose during capture/persistence or completion, or open a second
  // discard dialog while the first is awaiting an answer.
  bool get _isExitBlocked =>
      _isCapturingPhoto || _isSubmitting || _isHandlingExit;

  Future<void> _handleExit() async {
    if (_isExitBlocked) return;
    _isHandlingExit = true;
    try {
      if (_hasUnsavedChanges) {
        final leave = await showDialog<bool>(
          context: context,
          builder: (_) => AppConfirmationDialog(
            title: 'Leave Proof of Delivery?',
            message: _photoIsPersisted
                ? 'Your photo is saved on this device. The signature and other '
                      'delivery details will be discarded.'
                : 'Your unsaved proof of delivery will be discarded.',
            confirmLabel: 'Leave Anyway',
            destructive: true,
          ),
        );
        if (!mounted || leave != true) return;
      }
      if (mounted) context.pop();
    } finally {
      _isHandlingExit = false;
    }
  }

  void _syncSignatureState() {
    final hasSignature = _signatureControl.isFilled;
    if (mounted && hasSignature != _hasSignature) {
      setState(() => _hasSignature = hasSignature);
    }
  }

  void _syncFormState() {
    if (mounted) {
      setState(() {});
    }
  }

  bool get _canSubmit => !_isSubmitting && _photo != null && _hasSignature;

  // Wait for the draft write before allowing completion to clear it.
  bool get _canStartSubmission =>
      _canSubmit && !_isCapturingPhoto && !_isHandlingExit;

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

  void _startGpsTracking() {
    if (_gpsStarted) {
      return;
    }
    _gpsStarted = true;
    _gpsActive = true;
    _gpsError = null;
    _postGpsLocation();
    _gpsTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _postGpsLocation(),
    );
  }

  void _stopGpsTracking() {
    _gpsTimer?.cancel();
    _gpsTimer = null;
    _gpsActive = false;
  }

  Future<void> _postGpsLocation() async {
    if (_isPostingGps) {
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    _isPostingGps = true;
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      await ref
          .read(backendRepositoryProvider)
          .recordRiderLocation(
            token,
            latitude: position.latitude,
            longitude: position.longitude,
            accuracy: position.accuracy,
            heading: position.heading,
            speed: position.speed,
            recordedAt: SimulatedClock.now(),
          );

      if (mounted) {
        setState(() {
          _position = position;
          _gpsActive = true;
          _gpsError = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _gpsActive = false;
          _gpsError = _describeError(error);
        });
      }
    } finally {
      _isPostingGps = false;
    }
  }

  Future<void> _capturePhoto({bool useTestPhoto = false}) async {
    if (_isExitBlocked) return;
    setState(() => _isCapturingPhoto = true);
    try {
      final photo = useTestPhoto
          ? XFile.fromData(
              base64Decode(_testPhotoJpegBase64),
              name: 'pod-test.jpg',
              mimeType: 'image/jpeg',
            )
          : await _imagePicker.pickImage(
              source: ImageSource.camera,
              imageQuality: 82,
              maxWidth: 1280,
            );
      if (photo == null) return;
      final capturedAt = SimulatedClock.now();
      final bytes = await photo.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photo = photo;
        _photoBytes = bytes;
        _capturedAt = capturedAt;
        _photoIsPersisted = false;
      });
      await ref
          .read(podDraftStoreProvider)
          .save(
            widget.stopId,
            PodDraft(photoBytes: bytes, capturedAt: capturedAt),
          );
      if (mounted) setState(() => _photoIsPersisted = true);
    } catch (error) {
      if (mounted) {
        _showError(
          'Could not capture or save the delivery photo. '
          '${_describeError(error)}',
        );
      }
    } finally {
      if (mounted) setState(() => _isCapturingPhoto = false);
    }
  }

  Future<void> _useTestPhoto() => _capturePhoto(useTestPhoto: true);

  void _useGeneratedSignature() {
    setState(() {
      _useTestSignature = true;
      _hasSignature = true;
    });
  }

  void _clearSignature() {
    _signatureControl.clear();
    if (mounted) {
      setState(() => _useTestSignature = false);
    }
  }

  Future<void> _confirmAndSubmit(BookingDetail detail) async {
    FocusScope.of(context).unfocus();
    setState(() => _lastSubmitStep = 'Confirming delivery completion...');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppConfirmationDialog(
        title: 'Complete This Delivery?',
        message: [
          if (_receivedByController.text.trim().isNotEmpty)
            'Received by: ${_receivedByController.text.trim()}',
          if (_remarksController.text.trim().isNotEmpty)
            'Remarks: ${_remarksController.text.trim()}',
          'This cannot be undone. The sender will be notified.',
        ].join('\n\n'),
        confirmLabel: 'Yes, Complete',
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
      _submitStep = 'Preparing proof of delivery...';
    });
    try {
      final amountCollected = _parseMoney(_amountCollectedController.text);
      if ((detail.totalCollectionAmount ?? 0) > 0 &&
          _paymentStatus == 'unpaid') {
        throw Exception(
          'This is a Cash on Delivery order. Mark payment as Paid to complete delivery.',
        );
      }
      if ((detail.totalCollectionAmount ?? 0) > 0 &&
          _paymentStatus == 'paid' &&
          amountCollected == null) {
        throw Exception(
          'Enter the amount collected before completing delivery.',
        );
      }

      final expected = detail.totalCollectionAmount ?? 0;
      final shortfallReason = _shortfallReasonController.text.trim();
      if (expected > 0 && _paymentStatus == 'paid' && amountCollected != null) {
        if (amountCollected > expected) {
          throw Exception(
            'Amount collected is more than the ${_formatPhp(expected)} due on '
            'this order. Check the figure and try again.',
          );
        }
        // A short payment is allowed, but it has to be explained: the office
        // reconciles this against the cash the rider hands in.
        if (amountCollected < expected && shortfallReason.isEmpty) {
          throw Exception(
            'Only ${_formatPhp(amountCollected)} of ${_formatPhp(expected)} was '
            'collected. Give a reason for the shortfall to continue.',
          );
        }
      }

      Uint8List? signatureBytes;
      if (_useTestSignature) {
        signatureBytes = base64Decode(_testSignaturePngBase64);
      } else {
        final signatureImage = await _runSubmitStep(
          'Exporting recipient signature...',
          () => _signatureControl.toImage(
            width: 512,
            height: 256,
            color: AppColors.textPrimary,
            background: Colors.white,
            strokeWidth: 2,
            maxStrokeWidth: 6,
            fit: true,
          ),
        );
        signatureBytes = signatureImage?.buffer.asUint8List(
          signatureImage.offsetInBytes,
          signatureImage.lengthInBytes,
        );
      }
      if (signatureBytes == null || signatureBytes.isEmpty) {
        throw Exception('Unable to export the signature image.');
      }
      final exportedSignatureBytes = signatureBytes;
      _pendingSignatureBytes = exportedSignatureBytes;

      late final String photoPath;
      try {
        photoPath = await _runSubmitStep(
          'Uploading delivery photo...',
          () => ref
              .read(uploadServiceProvider)
              .uploadImage(
                accessToken: token,
                bucket: 'pod-photos',
                file: _photo!,
                orderId: detail.id,
                stopId: widget.stopId,
              ),
        );
      } catch (error) {
        throw Exception('Photo upload failed. ${_describeError(error)}');
      }

      late final String signaturePath;
      try {
        signaturePath = await _runSubmitStep(
          'Uploading recipient signature...',
          () => ref
              .read(uploadServiceProvider)
              .uploadSignature(
                accessToken: token,
                pngBytes: exportedSignatureBytes,
                orderId: detail.id,
                stopId: widget.stopId,
              ),
        );
      } catch (error) {
        throw Exception('Signature upload failed. ${_describeError(error)}');
      }

      await _runSubmitStep(
        'Completing delivery...',
        () => ref
            .read(backendRepositoryProvider)
            .submitPod(
              token,
              detail.id,
              stopId: widget.stopId,
              photoPath: photoPath,
              signaturePath: signaturePath,
              paymentStatus: _paymentStatus,
              amountCollected: amountCollected,
              collectionShortfallReason: shortfallReason,
              remarks: _combinedRemarks,
              latitude: _position?.latitude,
              longitude: _position?.longitude,
            ),
      );

      await ref.read(podDraftStoreProvider).remove(widget.stopId);
      if (!mounted) {
        return;
      }
      _stopGpsTracking();
      setState(() => _lastSubmitStep = 'Delivery completed.');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('POD submitted for ${detail.referenceCode}.')),
      );
      context.pop(true);
    } catch (error) {
      // Losing signal mid-delivery must not lose the delivery. Queue the whole
      // capture — photo and signature bytes included — and let it send when
      // the rider is back in coverage.
      if (_isConnectivityFailure(error) && _photo != null) {
        final queued = await _queueForLater(detail, error);
        if (queued) {
          return;
        }
      }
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

  bool _isConnectivityFailure(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('socket') ||
        text.contains('timeout') ||
        text.contains('timed out') ||
        text.contains('connection') ||
        text.contains('network') ||
        text.contains('failed host lookup');
  }

  /// Persists the capture so it survives the app being closed, then leaves the
  /// screen as if the delivery is done — because from the rider's side it is.
  Future<bool> _queueForLater(BookingDetail detail, Object error) async {
    try {
      final photoBytes = await _photo!.readAsBytes();
      final signatureBytes = _pendingSignatureBytes;
      if (signatureBytes == null || signatureBytes.isEmpty) {
        return false;
      }

      await ref
          .read(podOutboxProvider)
          .enqueue(
            PendingPod(
              clientId:
                  '${widget.stopId}-${DateTime.now().millisecondsSinceEpoch}',
              orderId: detail.id,
              stopId: widget.stopId,
              photoBytes: photoBytes,
              signatureBytes: signatureBytes,
              paymentStatus: _paymentStatus,
              capturedAt: SimulatedClock.now().toIso8601String(),
              amountCollected: _parseMoney(_amountCollectedController.text),
              collectionShortfallReason:
                  _shortfallReasonController.text.trim().isEmpty
                  ? null
                  : _shortfallReasonController.text.trim(),
              remarks: _combinedRemarks,
              latitude: _position?.latitude,
              longitude: _position?.longitude,
            ),
          );

      await ref.read(podDraftStoreProvider).remove(widget.stopId);
      if (!mounted) {
        return true;
      }
      _stopGpsTracking();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Saved offline. ${detail.referenceCode} will be submitted '
            'automatically once you have signal.',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
      context.pop(true);
      return true;
    } catch (_) {
      // If even saving fails, fall through to the normal error path so the
      // rider is told rather than silently losing the capture.
      return false;
    }
  }

  Future<T> _runSubmitStep<T>(String label, Future<T> Function() action) async {
    if (mounted) {
      setState(() {
        _submitStep = label;
        _lastSubmitStep = label;
      });
    }
    debugPrint('POD submit step: $label');

    return action().timeout(
      const Duration(seconds: 35),
      onTimeout: () => throw TimeoutException(
        '$label timed out. Check the backend connection and try again.',
      ),
    );
  }

  String get _combinedRemarks {
    final receivedBy = _receivedByController.text.trim();
    final remarks = _remarksController.text.trim();
    if (receivedBy.isEmpty) {
      return remarks;
    }
    return 'Received by: $receivedBy. $remarks';
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _describeError(Object error) {
    return describeError(ref, error);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_handleExit());
      },
      child: AppShell(
        child: Stack(
          children: [
            FutureBuilder<BookingDetail>(
              future: _detailFuture,
              builder: (context, snapshot) {
                final detail = snapshot.data;
                return Column(
                  children: [
                    CenteredTitleBar(
                      title: 'Proof of Delivery',
                      leading: TestKeys.semantics(
                        TestKeys.riderPodBack,
                        IconButton(
                          key: TestKeys.riderPodBack,
                          onPressed: _handleExit,
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 18,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: EdgeInsets.zero,
                        physics: _isDrawingSignature
                            ? const NeverScrollableScrollPhysics()
                            : const ClampingScrollPhysics(),
                        children: [
                          if (snapshot.connectionState ==
                              ConnectionState.waiting)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 80),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else if (snapshot.hasError)
                            Padding(
                              padding: const EdgeInsets.all(20),
                              child: TestKeys.semantics(
                                TestKeys.riderPodError,
                                EmptyStateCard(
                                  key: TestKeys.riderPodError,
                                  icon: Icons.error_outline_rounded,
                                  title: 'Unable to load delivery',
                                  message: describeError(ref, snapshot.error),
                                ),
                              ),
                            )
                          else if (detail != null)
                            _buildContent(context, detail),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            if (_isSubmitting)
              Container(
                color: Colors.black.withValues(alpha: 0.38),
                child: Center(
                  child: SurfaceCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 20,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 14),
                        Text(_submitStep),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, BookingDetail detail) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            detail.referenceCode,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textTertiary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.routeStop?.contactName ?? detail.recipientName,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          Text(
            widget.routeStop?.address ?? detail.dropoffAddress,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
          if ((detail.pickupContactName ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              'Sender: ${detail.pickupContactName}',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
          ],
          const SizedBox(height: 16),
          _buildCameraSection(context),
          const SizedBox(height: 16),
          _buildSignatureSection(context),
          const SizedBox(height: 16),
          _buildDetailsSection(context, detail),
          const SizedBox(height: 16),
          _buildMetadataSection(context),
          const SizedBox(height: 10),
          if (_lastSubmitStep != null) ...[
            SurfaceCard(
              tint: AppColors.surfaceAlt,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _lastSubmitStep!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          Builder(
            builder: (context) {
              final isCodOrder = (detail.totalCollectionAmount ?? 0) > 0;
              final codUnpaidBlocked = isCodOrder && _paymentStatus == 'unpaid';
              final canSubmit = _canStartSubmission && !codUnpaidBlocked;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (codUnpaidBlocked) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.amberTint,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.amber),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: AppColors.amber,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'COD payment required to complete delivery',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: AppColors.amber),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: TestKeys.semantics(
                      TestKeys.podSubmit,
                      ElevatedButton(
                        key: TestKeys.podSubmit,
                        onPressed: canSubmit
                            ? () => _confirmAndSubmit(detail)
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          minimumSize: const Size.fromHeight(50),
                        ),
                        child: const Text('Complete Delivery'),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCameraSection(BuildContext context) {
    return Container(
      height: 330,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.textPrimary,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: _photoBytes == null
                ? const _CameraPlaceholder()
                : Image.memory(_photoBytes!, fit: BoxFit.cover),
          ),
          Positioned(
            left: 16,
            right: 16,
            top: 16,
            child: Text(
              _photoBytes == null
                  ? 'Take a clear photo of the delivered item or recipient'
                  : 'Delivery photo ready',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 18,
            child: Center(
              child: _photoBytes == null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TestKeys.semantics(
                          TestKeys.podCameraButton,
                          IconButton(
                            key: TestKeys.podCameraButton,
                            onPressed: _isCapturingPhoto ? null : _capturePhoto,
                            iconSize: 34,
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              fixedSize: const Size(68, 68),
                            ),
                            icon: const Icon(Icons.photo_camera_rounded),
                          ),
                        ),
                        if (_isTestMode) ...[
                          const SizedBox(height: 10),
                          TestKeys.semantics(
                            TestKeys.podUseTestPhoto,
                            OutlinedButton(
                              key: TestKeys.podUseTestPhoto,
                              onPressed: _isCapturingPhoto
                                  ? null
                                  : _useTestPhoto,
                              style: OutlinedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.primary,
                              ),
                              child: const Text('Use Test Photo'),
                            ),
                          ),
                        ],
                      ],
                    )
                  : TestKeys.semantics(
                      TestKeys.riderPodRetake,
                      OutlinedButton.icon(
                        key: TestKeys.riderPodRetake,
                        onPressed: _isCapturingPhoto ? null : _capturePhoto,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppColors.primary,
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Retake Photo'),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignatureSection(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Recipient Signature',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (_isTestMode)
                TestKeys.semantics(
                  TestKeys.podUseTestSignature,
                  TextButton(
                    key: TestKeys.podUseTestSignature,
                    onPressed: _useGeneratedSignature,
                    child: const Text('Use Test Signature'),
                  ),
                ),
              TestKeys.semantics(
                TestKeys.riderPodClearSignature,
                TextButton.icon(
                  key: TestKeys.riderPodClearSignature,
                  onPressed: _hasSignature ? _clearSignature : null,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Clear'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Listener(
            onPointerDown: (_) => setState(() => _isDrawingSignature = true),
            onPointerUp: (_) => setState(() => _isDrawingSignature = false),
            onPointerCancel: (_) => setState(() => _isDrawingSignature = false),
            child: Container(
              height: 180,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _hasSignature
                      ? AppColors.accent
                      : AppColors.borderStrong,
                ),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: TestKeys.semantics(
                      TestKeys.podSignaturePad,
                      HandSignature(
                        key: TestKeys.podSignaturePad,
                        control: _signatureControl,
                        drawer: const ShapeSignatureDrawer(
                          color: AppColors.textPrimary,
                          width: 2,
                          maxWidth: 6,
                        ),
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
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsSection(BuildContext context, BookingDetail detail) {
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('POD Details', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          TestKeys.semantics(
            TestKeys.podReceivedBy,
            TextField(
              key: TestKeys.podReceivedBy,
              controller: _receivedByController,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.words,
              // These boxes sit outside a Form, so the formatters are the whole
              // defence: a name cannot take digits and cannot run past the
              // length the API accepts.
              inputFormatters: InputFormatters.personName(),
              decoration: const InputDecoration(
                labelText: 'Received By',
                hintText: 'Maria Santos',
              ),
            ),
          ),
          const SizedBox(height: 12),
          TestKeys.semantics(
            TestKeys.podRemarks,
            TextField(
              key: TestKeys.podRemarks,
              controller: _remarksController,
              minLines: 3,
              maxLines: 4,
              maxLength: 200,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.newline,
              decoration: const InputDecoration(
                labelText: 'Rider Remarks (Optional)',
                hintText: 'Paid in cash, handed to the building guard',
              ),
            ),
          ),
          const SizedBox(height: 8),
          TestKeys.semantics(
            TestKeys.podPaymentStatus,
            SegmentedButton<String>(
              key: TestKeys.podPaymentStatus,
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
              onSelectionChanged: (selection) {
                setState(() => _paymentStatus = selection.first);
              },
            ),
          ),
          if ((detail.totalCollectionAmount ?? 0) > 0) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primaryTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cash to collect from recipient',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Item: ${_formatPhp(detail.codAmount ?? 0)}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  Text(
                    'Delivery fee: ${_formatPhp(detail.deliveryFeeAmount ?? 0)}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Total due: ${_formatPhp(detail.totalCollectionAmount ?? 0)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TestKeys.semantics(
              TestKeys.riderPodAmount,
              TextField(
                key: TestKeys.riderPodAmount,
                controller: _amountCollectedController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
                // Unfiltered, this box took "1.2.3" and "abc", both of which
                // parse to null and post a delivery as collecting nothing.
                inputFormatters: InputFormatters.decimal(),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Amount Collected',
                  hintText: '2600.00',
                  prefixText: 'PHP ',
                  helperText: _paymentStatus == 'paid'
                      ? 'Required when marked Paid'
                      : 'Optional when no payment collected',
                ),
              ),
            ),
            if (_hasCollectionShortfall(detail)) ...[
              const SizedBox(height: 12),
              TestKeys.semantics(
                TestKeys.riderPodShortReason,
                TextField(
                  key: TestKeys.riderPodShortReason,
                  controller: _shortfallReasonController,
                  minLines: 2,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: InputFormatters.maxLength(
                    InputRules.notesMaxLength,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Reason for short payment',
                    hintText: 'Recipient short on cash, sender to settle',
                    helperText:
                        'Shortfall: ${_formatPhp(_collectionShortfall(detail))}',
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  double _collectionShortfall(BookingDetail detail) {
    final expected = detail.totalCollectionAmount ?? 0;
    final collected = _parseMoney(_amountCollectedController.text);
    if (expected <= 0 || collected == null) {
      return 0;
    }
    return expected - collected;
  }

  bool _hasCollectionShortfall(BookingDetail detail) =>
      _paymentStatus == 'paid' && _collectionShortfall(detail) > 0;

  double? _parseMoney(String? value) {
    final normalized = (value ?? '').replaceAll(',', '').trim();
    if (normalized.isEmpty) {
      return null;
    }
    return double.tryParse(normalized);
  }

  String _formatPhp(double amount) => 'PHP ${amount.toStringAsFixed(2)}';

  Widget _buildMetadataSection(BuildContext context) {
    final locationText = _position == null
        ? _locationError ?? 'Capturing location...'
        : '${_position!.latitude.toStringAsFixed(5)}, ${_position!.longitude.toStringAsFixed(5)}';
    return SurfaceCard(
      tint: AppColors.surfaceAlt,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Auto-Captured Metadata',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _MetadataRow(
            icon: Icons.my_location_rounded,
            label: 'Location',
            value: locationText,
            valueColor: _position == null
                ? AppColors.amber
                : AppColors.textPrimary,
          ),
          const SizedBox(height: 10),
          _MetadataRow(
            icon: Icons.schedule_rounded,
            label: 'Timestamp',
            value: formatPhilippineDateTime(
              _capturedAt,
              'MMM d, yyyy \'at\' h:mm a',
            ),
          ),
          const SizedBox(height: 10),
          _MetadataRow(
            icon: Icons.sensors_rounded,
            label: 'GPS Tracking',
            value: _gpsActive
                ? 'Active'
                : _gpsError == null
                ? 'Waiting for active delivery'
                : 'Inactive - $_gpsError',
            valueColor: _gpsActive
                ? AppColors.accent
                : _gpsError == null
                ? AppColors.amber
                : AppColors.primary,
          ),
        ],
      ),
    );
  }
}

const _testPhotoJpegBase64 =
    '/9j/4AAQSkZJRgABAQAASABIAAD/4QBMRXhpZgAATU0AKgAAAAgAAYdpAAQAAAABAAAAGgAAAAAAA6ABAAMAAAABAAEAAKACAAQAAAABAAAAAaADAAQAAAABAAAAAQAAAAD/7QA4UGhvdG9zaG9wIDMuMAA4QklNBAQAAAAAAAA4QklNBCUAAAAAABDUHYzZjwCyBOmACZjs+EJ+/8AAEQgAAQABAwEiAAIRAQMRAf/EAB8AAAEFAQEBAQEBAAAAAAAAAAABAgMEBQYHCAkKC//EALUQAAIBAwMCBAMFBQQEAAABfQECAwAEEQUSITFBBhNRYQcicRQygZGhCCNCscEVUtHwJDNicoIJChYXGBkaJSYnKCkqNDU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6g4SFhoeIiYqSk5SVlpeYmZqio6Slpqeoqaqys7S1tre4ubrCw8TFxsfIycrS09TV1tfY2drh4uPk5ebn6Onq8fLz9PX29/j5+v/EAB8BAAMBAQEBAQEBAQEAAAAAAAABAgMEBQYHCAkKC//EALURAAIBAgQEAwQHBQQEAAECdwABAgMRBAUhMQYSQVEHYXETIjKBCBRCkaGxwQkjM1LwFWJy0QoWJDThJfEXGBkaJicoKSo1Njc4OTpDREVGR0hJSlNUVVZXWFlaY2RlZmdoaWpzdHV2d3h5eoKDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uLj5OXm5+jp6vLz9PX29/j5+v/bAEMAAgICAgICAwICAwUDAwMFBgUFBQUGCAYGBgYGCAoICAgICAgKCgoKCgoKCgwMDAwMDA4ODg4ODw8PDw8PDw8PD//bAEMBAgICBAQEBwQEBxALCQsQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEP/dAAQAAf/aAAwDAQACEQMRAD8A/fyiiigD/9k=';

const _testSignaturePngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Y1koX8AAAAASUVORK5CYII=';

class _CameraPlaceholder extends StatelessWidget {
  const _CameraPlaceholder();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _GridPainter(),
      child: Container(
        color: const Color(0xFF3D4B5C),
        child: const Center(
          child: Icon(
            Icons.photo_camera_outlined,
            color: Colors.white70,
            size: 64,
          ),
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..strokeWidth = 1;
    for (final dx in [size.width / 3, size.width * 2 / 3]) {
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), paint);
    }
    for (final dy in [size.height / 3, size.height * 2 / 3]) {
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: valueColor ?? AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

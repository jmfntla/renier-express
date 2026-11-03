import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../config/design_tokens.dart';
import '../../config/maps_config.dart';
import '../../config/test_keys.dart';
import '../../services/places_service.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_ui.dart';

/// Shown whenever the pin has no name to hand back - the booking form needs a
/// street address, not the coordinates it can already read off the selection.
const _unnamedPinMessage =
    'Search for the address or move the pin so we can name this spot.';

class AddressPickerScreen extends ConsumerStatefulWidget {
  const AddressPickerScreen({
    required this.title,
    required this.initialAddress,
    required this.initialLatitude,
    required this.initialLongitude,
    super.key,
  });

  final String title;
  final String initialAddress;
  final double initialLatitude;
  final double initialLongitude;

  @override
  ConsumerState<AddressPickerScreen> createState() =>
      _AddressPickerScreenState();
}

class _AddressPickerScreenState extends ConsumerState<AddressPickerScreen> {
  final _queryController = TextEditingController();
  final _placesService = GooglePlacesService();

  Timer? _debounce;
  late AddressSelection _selection;
  List<PlacesPrediction> _predictions = const [];
  bool _isSearching = false;
  bool _isLocating = false;
  bool _isResolvingPin = false;
  String? _searchError;
  int _selectionRequest = 0;

  @override
  void initState() {
    super.initState();
    _selection = AddressSelection(
      address: widget.initialAddress,
      latitude: widget.initialLatitude,
      longitude: widget.initialLongitude,
    );
    _queryController.text = _hasUsableAddress(widget.initialAddress)
        ? widget.initialAddress
        : '';

    // The screen opens on a pin nobody has named yet - either the caller had no
    // address, or it carries the raw coordinates of the fallback pin. Resolve it
    // once so "Selected address" is an address before the user touches anything.
    if (MapsConfig.isConfigured && !_hasUsableAddress(widget.initialAddress)) {
      _isResolvingPin = true;
      unawaited(_resolveInitialPin());
    }
  }

  bool _hasUsableAddress(String value) {
    final address = value.trim();
    return address.isNotEmpty && !looksLikeCoordinatePair(address);
  }

  Future<void> _resolveInitialPin() => _resolvePin(_selection.latLng);

  Future<void> _resolvePin(LatLng position) async {
    if (!mounted) return;
    final request = ++_selectionRequest;
    _debounce?.cancel();
    setState(() {
      _isResolvingPin = true;
      _isSearching = false;
      _selection = AddressSelection(
        address: '',
        latitude: position.latitude,
        longitude: position.longitude,
      );
      _queryController.clear();
      _predictions = const [];
    });
    try {
      final address = await _placesService.reverseGeocode(position);
      if (!mounted || request != _selectionRequest) return;
      await _setSelection(_selection.copyWith(address: address ?? ''));
    } catch (error) {
      if (mounted && request == _selectionRequest) {
        setState(() => _searchError = _cleanError(error));
      }
    } finally {
      if (mounted && request == _selectionRequest) {
        setState(() => _isResolvingPin = false);
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _search(String value) async {
    final query = value.trim();
    if (!MapsConfig.isConfigured || query.length < 3) {
      setState(() {
        _predictions = const [];
        _searchError = null;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _searchError = null;
    });

    try {
      final results = await _placesService.autocomplete(query);
      if (!mounted) {
        return;
      }
      setState(() => _predictions = results);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _predictions = const [];
        _searchError = _cleanError(error);
      });
    } finally {
      if (mounted) {
        setState(() => _isSearching = false);
      }
    }
  }

  void _onQueryChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(value));
  }

  Future<void> _choosePrediction(PlacesPrediction prediction) async {
    FocusScope.of(context).unfocus();
    _debounce?.cancel();
    final request = ++_selectionRequest;
    setState(() {
      _queryController.text = prediction.description;
      _predictions = const [];
      _isSearching = true;
      _isResolvingPin = false;
      _searchError = null;
    });

    try {
      final details = await _placesService.details(prediction.placeId);
      if (!mounted || request != _selectionRequest) return;
      setState(() => _isResolvingPin = false);
      await _setSelection(details);
    } catch (error) {
      if (mounted && request == _selectionRequest) {
        setState(() => _searchError = _cleanError(error));
      }
    } finally {
      if (mounted && request == _selectionRequest) {
        setState(() => _isSearching = false);
      }
    }
  }

  Future<void> _setSelection(AddressSelection selection) async {
    if (!mounted) {
      return;
    }

    setState(() {
      _selection = selection;
      _queryController.text = _hasUsableAddress(selection.address)
          ? selection.address
          : '';
    });
  }

  Future<void> _syncSelectionToMapCenter(LatLng position) async {
    if (_isSameLatLng(position, _selection.latLng)) {
      return;
    }

    await _resolvePin(position);
  }

  bool _isSameLatLng(LatLng a, LatLng b) {
    return (a.latitude - b.latitude).abs() < 0.00001 &&
        (a.longitude - b.longitude).abs() < 0.00001;
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _isLocating = true);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw Exception('Location services are turned off.');
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw Exception('Location permission is required.');
      }

      final position = await Geolocator.getCurrentPosition();
      final latLng = LatLng(position.latitude, position.longitude);
      await _resolvePin(latLng);
      if (!_hasUsableAddress(_selection.address) && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(_unnamedPinMessage)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_cleanError(error))));
      }
    } finally {
      if (mounted) {
        setState(() => _isLocating = false);
      }
    }
  }

  void _confirm() {
    if (_isResolvingPin || _isSearching || _isLocating) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Still finding the address for this pin.'),
        ),
      );
      return;
    }

    final address = _queryController.text.trim();
    if (address.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            looksLikeCoordinatePair(_selection.address)
                ? _unnamedPinMessage
                : 'Address is required.',
          ),
        ),
      );
      return;
    }
    // The caller writes whatever comes back straight into the booking's pickup
    // or dropoff address, so a coordinate pair here becomes an address a rider
    // has to deliver to.
    if (looksLikeCoordinatePair(address)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(_unnamedPinMessage)));
      return;
    }

    if (!_hasUsableAddress(_selection.address) ||
        address != _selection.address.trim()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Choose a search result or pick the address on the map.',
          ),
        ),
      );
      return;
    }
    if (!_selection.latitude.isFinite ||
        !_selection.longitude.isFinite ||
        _selection.latitude.abs() > 90 ||
        _selection.longitude.abs() > 180 ||
        (_selection.latitude == 0 && _selection.longitude == 0)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pick this address on the map before saving.'),
        ),
      );
      return;
    }
    Navigator.of(context).pop(_selection);
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: Column(
        children: [
          CenteredTitleBar(
            title: widget.title,
            leading: TestKeys.semantics(
              TestKeys.addressPickerClose,
              IconButton(
                key: TestKeys.addressPickerClose,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              ),
            ),
            trailing: TestKeys.semantics(
              TestKeys.addressPickerUse,
              IconButton(
                key: TestKeys.addressPickerUse,
                tooltip: 'Use address',
                onPressed: _confirm,
                icon: const Icon(Icons.check_rounded, size: 22),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              children: [
                TestKeys.semantics(
                  TestKeys.addressSearch,
                  TextField(
                    key: TestKeys.addressSearch,
                    controller: _queryController,
                    // No autofocus: the keyboard used to open with the screen
                    // and cover the map and both action buttons. The user sees
                    // the map first and taps here to search.
                    textInputAction: TextInputAction.search,
                    onChanged: _onQueryChanged,
                    decoration: InputDecoration(
                      labelStyle: fieldLabelStyle(context),
                      labelText: 'Search address (optional)',
                      floatingLabelBehavior: FloatingLabelBehavior.always,
                      hintText: 'Search address',
                      prefixIcon: const Icon(Icons.search_outlined),
                      suffixIcon: _queryController.text.isEmpty
                          ? null
                          : TestKeys.semantics(
                              TestKeys.addressClearSearch,
                              IconButton(
                                key: TestKeys.addressClearSearch,
                                tooltip: 'Clear',
                                onPressed: () {
                                  _queryController.clear();
                                  _onQueryChanged('');
                                  setState(() => _searchError = null);
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                            ),
                    ),
                  ),
                ),
                if (_isSearching)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: LinearProgressIndicator(minHeight: 4),
                  ),
                if (!MapsConfig.isConfigured)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: _InlineNotice(
                      icon: Icons.map_outlined,
                      text: 'Map search is unavailable.',
                    ),
                  ),
                if (_searchError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: _InlineNotice(
                      icon: Icons.error_outline_outlined,
                      text: _searchError!,
                    ),
                  ),
                if (_predictions.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _PredictionList(
                    predictions: _predictions,
                    onSelected: _choosePrediction,
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  height: 300,
                  child: MapsConfig.isConfigured
                      ? _MapPreview(
                          selection: _selection,
                          onCenterChanged: _syncSelectionToMapCenter,
                        )
                      : const _MapFallback(),
                ),
                if (MapsConfig.isConfigured)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      'Move the map to place the pin exactly where you want it.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                SurfaceCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.primaryTint,
                          borderRadius: const BorderRadius.all(AppRadii.sm),
                        ),
                        child: _isResolvingPin
                            ? const Padding(
                                padding: EdgeInsets.all(11),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.primary,
                                ),
                              )
                            : const Icon(
                                Icons.location_on_outlined,
                                color: AppColors.primary,
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedAddressLabel,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TestKeys.semantics(
                        TestKeys.addressUseLocation,
                        OutlinedButton.icon(
                          key: TestKeys.addressUseLocation,
                          onPressed: _isLocating ? null : _useCurrentLocation,
                          icon: _isLocating
                              ? const SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.my_location_outlined, size: 18),
                          label: Text(_isLocating ? 'Locating...' : 'Use GPS'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TestKeys.semantics(
                        TestKeys.addressUseAddress,
                        ElevatedButton(
                          key: TestKeys.addressUseAddress,
                          onPressed: _confirm,
                          child: const Text('Use Address'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String get _selectedAddressLabel {
    if (_hasUsableAddress(_selection.address)) return _selection.address.trim();
    return _isResolvingPin ? 'Locating address...' : 'Pinned location';
  }

  String _cleanError(Object error) {
    return describeError(ref, error);
  }
}

class _PredictionList extends StatelessWidget {
  const _PredictionList({required this.predictions, required this.onSelected});

  final List<PlacesPrediction> predictions;
  final ValueChanged<PlacesPrediction> onSelected;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var index = 0; index < predictions.length; index++) ...[
            TestKeys.semantics(
              TestKeys.addressSuggestion(index),
              ListTile(
                key: TestKeys.addressSuggestion(index),
                leading: const IconTile.neutral(
                  icon: Icons.location_on_outlined,
                  size: 36,
                ),
                title: Text(
                  predictions[index].description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                onTap: () => onSelected(predictions[index]),
              ),
            ),
            if (index < predictions.length - 1)
              const Divider(height: 1, color: AppColors.border),
          ],
        ],
      ),
    );
  }
}

class _MapPreview extends StatefulWidget {
  const _MapPreview({required this.selection, required this.onCenterChanged});

  final AddressSelection selection;
  final ValueChanged<LatLng> onCenterChanged;

  @override
  State<_MapPreview> createState() => _MapPreviewState();
}

class _MapPreviewState extends State<_MapPreview> {
  static const _maxMapZoom = 20.0;
  static const _minMapZoom = 2.0;
  static const _mouseWheelZoomStep = 0.5;

  final _gestureRecognizers = <Factory<OneSequenceGestureRecognizer>>{
    Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
  };
  GoogleMapController? _controller;
  late CameraPosition _cameraPosition;

  @override
  void initState() {
    super.initState();
    _cameraPosition = CameraPosition(target: widget.selection.latLng, zoom: 15);
  }

  @override
  void didUpdateWidget(covariant _MapPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = widget.selection.latLng;
    if (_isSameLatLng(target, _cameraPosition.target)) {
      return;
    }

    _cameraPosition = CameraPosition(target: target, zoom: 16);
    _controller?.animateCamera(CameraUpdate.newCameraPosition(_cameraPosition));
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  bool _isSameLatLng(LatLng a, LatLng b) {
    return (a.latitude - b.latitude).abs() < 0.00001 &&
        (a.longitude - b.longitude).abs() < 0.00001;
  }

  Future<void> _handlePointerSignal(PointerSignalEvent event) async {
    if (event is! PointerScrollEvent || _controller == null) {
      return;
    }

    final zoomDelta = event.scrollDelta.dy < 0
        ? _mouseWheelZoomStep
        : -_mouseWheelZoomStep;
    final targetZoom = (_cameraPosition.zoom + zoomDelta).clamp(
      _minMapZoom,
      _maxMapZoom,
    );

    if ((targetZoom - _cameraPosition.zoom).abs() < 0.001) {
      return;
    }

    _cameraPosition = CameraPosition(
      target: _cameraPosition.target,
      zoom: targetZoom,
      bearing: _cameraPosition.bearing,
      tilt: _cameraPosition.tilt,
    );

    await _controller!.animateCamera(
      CameraUpdate.newCameraPosition(_cameraPosition),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.all(AppRadii.md),
      child: Listener(
        onPointerSignal: _handlePointerSignal,
        child: Stack(
          alignment: Alignment.center,
          children: [
            GoogleMap(
              initialCameraPosition: _cameraPosition,
              gestureRecognizers: _gestureRecognizers,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              onMapCreated: (controller) => _controller = controller,
              onCameraMove: (position) => _cameraPosition = position,
              onCameraIdle: () =>
                  widget.onCenterChanged(_cameraPosition.target),
            ),
            IgnorePointer(
              child: Transform.translate(
                offset: const Offset(0, -16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 42,
                      color: AppColors.primary,
                    ),
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.primary, width: 2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              right: 8,
              bottom: 8,
              child: Column(
                children: [
                  TestKeys.semantics(
                    TestKeys.addressMapZoomIn,
                    MapControlButton(
                      key: TestKeys.addressMapZoomIn,
                      icon: Icons.add_rounded,
                      onTap: () =>
                          _controller?.animateCamera(CameraUpdate.zoomIn()),
                      tooltip: 'Zoom in',
                    ),
                  ),
                  const SizedBox(height: 6),
                  TestKeys.semantics(
                    TestKeys.addressMapZoomOut,
                    MapControlButton(
                      key: TestKeys.addressMapZoomOut,
                      icon: Icons.remove_rounded,
                      onTap: () =>
                          _controller?.animateCamera(CameraUpdate.zoomOut()),
                      tooltip: 'Zoom out',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapFallback extends StatelessWidget {
  const _MapFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: const BorderRadius.all(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.primaryTint,
                borderRadius: const BorderRadius.all(AppRadii.md),
              ),
              child: const Icon(
                Icons.map_outlined,
                color: AppColors.primary,
                size: 30,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Map unavailable',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineNotice extends StatelessWidget {
  const _InlineNotice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: const BorderRadius.all(AppRadii.sm),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.primary),
            ),
          ),
        ],
      ),
    );
  }
}

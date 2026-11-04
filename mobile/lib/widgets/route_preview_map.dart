import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../config/design_tokens.dart';
import '../config/maps_config.dart';
import '../services/maps_route_service.dart';
import '../utils/launcher_utils.dart';
import 'app_ui.dart';
import 'map_fullscreen_page.dart';

class RoutePreviewStop {
  const RoutePreviewStop({
    required this.id,
    required this.sequence,
    required this.latitude,
    required this.longitude,
    required this.isPickup,
    required this.title,
    this.snippet,
  });

  final String id;
  final int sequence;
  final double latitude;
  final double longitude;
  final bool isPickup;
  final String title;
  final String? snippet;
}

class RoutePreviewMap extends StatefulWidget {
  const RoutePreviewMap({
    required this.mapId,
    required this.stops,
    super.key,
    this.hubId,
    this.height = 230,
    this.showLegend = true,
    this.showHubMarker = true,
    this.fullscreenTitle = 'Route Preview',
  });

  final String mapId;
  final List<RoutePreviewStop> stops;
  final String? hubId;
  final double height;
  final bool showLegend;
  final String fullscreenTitle;
  final bool showHubMarker;

  @override
  State<RoutePreviewMap> createState() => _RoutePreviewMapState();
}

class _RoutePreviewMapState extends State<RoutePreviewMap> {
  static final Set<Factory<OneSequenceGestureRecognizer>> _gestureRecognizers =
      <Factory<OneSequenceGestureRecognizer>>{
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      };

  GoogleMapController? _controller;
  Set<Marker> _markers = const {};
  Set<Polyline> _polylines = const {};
  bool _isPreparing = true;
  String? _loadedSignature;
  CameraPosition? _currentCameraPosition;
  final GoogleMapsRouteService _routeService = GoogleMapsRouteService();

  @override
  void initState() {
    super.initState();
    unawaited(_refreshMapArtifacts());
  }

  @override
  void didUpdateWidget(covariant RoutePreviewMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_signature(widget) != _loadedSignature) {
      unawaited(_refreshMapArtifacts());
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fitCamera();
      });
    }
  }

  Future<void> _refreshMapArtifacts() async {
    final signature = _signature(widget);
    if (mounted) {
      setState(() => _isPreparing = true);
    }

    final orderedStops = [...widget.stops]
      ..sort((left, right) => left.sequence.compareTo(right.sequence));

    // Group stops that share the EXACT same coordinates so overlapping pins can
    // be fanned out (spidered) and badged with their overlap count. Without this
    // they stack pixel-for-pixel and look like a single stop.
    final overlapGroups = <String, List<RoutePreviewStop>>{};
    for (final stop in orderedStops) {
      final coordKey =
          '${stop.latitude.toStringAsFixed(6)}:${stop.longitude.toStringAsFixed(6)}';
      overlapGroups.putIfAbsent(coordKey, () => <RoutePreviewStop>[]).add(stop);
    }

    final markers = await Future.wait(
      overlapGroups.entries.expand((entry) {
        final group = entry.value;
        final overlapCount = group.length;
        return group.asMap().entries.map((indexed) async {
          final overlapIndex = indexed.key;
          final stop = indexed.value;
          final markerIcon = await _NumberedMarkerFactory.descriptorFor(
            sequence: stop.sequence,
            isPickup: stop.isPickup,
            overlapCount: overlapCount,
          );
          // Display position is fanned out for overlapping stops; the original
          // coordinate is still used for the route polyline below, so routing
          // stays accurate.
          final position = _fannedPosition(
            base: LatLng(stop.latitude, stop.longitude),
            overlapIndex: overlapIndex,
            overlapCount: overlapCount,
          );
          final overlapSnippet = overlapCount > 1
              ? '${stop.snippet ?? ''}${(stop.snippet ?? '').isEmpty ? '' : ' • '}'
                    '$overlapCount stops share this location'
              : stop.snippet;
          return Marker(
            markerId: MarkerId(stop.id),
            position: position,
            icon: markerIcon,
            anchor: const Offset(0.5, 1),
            infoWindow: InfoWindow(title: stop.title, snippet: overlapSnippet),
          );
        });
      }),
    );

    final hubLocation = widget.showHubMarker
        ? MapsConfig.hubLocation(widget.hubId)
        : null;
    final routePoints = <LatLng>[
      ...?hubLocation == null ? null : [hubLocation],
      ...orderedStops.map((stop) => LatLng(stop.latitude, stop.longitude)),
    ];

    final polylinePoints = routePoints.length < 2
        ? routePoints
        : await _routeService.routePolyline(routePoints);

    final polylines = polylinePoints.length < 2
        ? const <Polyline>{}
        : {
            Polyline(
              polylineId: PolylineId('route-preview-${widget.mapId}'),
              points: polylinePoints,
              color: AppColors.primary,
              width: 4,
              startCap: Cap.roundCap,
              endCap: Cap.roundCap,
            ),
          };

    final allMarkers = <Marker>{
      ...markers,
      ...?hubLocation == null
          ? null
          : <Marker>[
              Marker(
                markerId: MarkerId('hub-${widget.hubId ?? 'unknown'}'),
                position: hubLocation,
                icon: BitmapDescriptor.defaultMarkerWithHue(
                  BitmapDescriptor.hueAzure,
                ),
                infoWindow: InfoWindow(
                  title: MapsConfig.hubLabel(widget.hubId),
                ),
              ),
            ],
    };

    if (!mounted) {
      return;
    }

    setState(() {
      _loadedSignature = signature;
      _markers = allMarkers;
      _polylines = polylines;
      _isPreparing = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fitCamera();
    });
  }

  // Deterministically offset overlapping markers in a small circular fan so each
  // pin in a stack of exact-duplicate coordinates is individually visible. The
  // first marker (index 0) stays on the true coordinate; the rest fan around it.
  static LatLng _fannedPosition({
    required LatLng base,
    required int overlapIndex,
    required int overlapCount,
  }) {
    if (overlapCount < 2 || overlapIndex == 0) {
      return base;
    }
    // ~14 meters at Metro Manila latitudes; large enough to read as separate
    // pins at preview zoom, small enough to stay over the same block.
    const radius = 0.00012;
    // Distribute the remaining markers evenly around the circle.
    final angle = (2 * math.pi * (overlapIndex - 1)) / (overlapCount - 1);
    final latCos = math.cos(base.latitude * math.pi / 180).abs();
    final safeLatCos = latCos < 0.1 ? 0.1 : latCos;
    return LatLng(
      base.latitude + radius * math.sin(angle),
      base.longitude + (radius * math.cos(angle)) / safeLatCos,
    );
  }

  Future<void> _fitCamera() async {
    final controller = _controller;
    final stops = widget.stops;
    final hubLocation = widget.showHubMarker
        ? MapsConfig.hubLocation(widget.hubId)
        : null;
    if (controller == null || (stops.isEmpty && hubLocation == null)) {
      return;
    }

    final points = <LatLng>[
      ...?hubLocation == null ? null : [hubLocation],
      ...stops.map((stop) => LatLng(stop.latitude, stop.longitude)),
    ];
    final latitudes = points.map((point) => point.latitude).toList();
    final longitudes = points.map((point) => point.longitude).toList();
    final minLat = latitudes.reduce(
      (left, right) => left < right ? left : right,
    );
    final maxLat = latitudes.reduce(
      (left, right) => left > right ? left : right,
    );
    final minLng = longitudes.reduce(
      (left, right) => left < right ? left : right,
    );
    final maxLng = longitudes.reduce(
      (left, right) => left > right ? left : right,
    );

    try {
      if (points.length == 1 ||
          ((maxLat - minLat).abs() < 0.0008 &&
              (maxLng - minLng).abs() < 0.0008)) {
        await controller.animateCamera(
          CameraUpdate.newLatLngZoom(points.first, 13.4),
        );
        return;
      }

      await controller.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(minLat, minLng),
            northeast: LatLng(maxLat, maxLng),
          ),
          46,
        ),
      );
    } catch (_) {
      // Ignore camera-fit races while the map is still attaching.
    }
  }

  LatLng _mapsTarget() {
    final hub = widget.showHubMarker
        ? MapsConfig.hubLocation(widget.hubId)
        : null;
    if (hub != null) return hub;
    if (widget.stops.isNotEmpty) {
      return LatLng(widget.stops.first.latitude, widget.stops.first.longitude);
    }
    return MapsConfig.metroManilaCenter;
  }

  CameraPosition _fullscreenInitialCamera() {
    if (_currentCameraPosition != null) return _currentCameraPosition!;
    final hubLoc = widget.showHubMarker
        ? MapsConfig.hubLocation(widget.hubId)
        : null;
    final pts = <LatLng>[
      ...?hubLoc == null ? null : [hubLoc],
      ...widget.stops.map((s) => LatLng(s.latitude, s.longitude)),
    ];
    if (pts.isEmpty) {
      return CameraPosition(target: MapsConfig.metroManilaCenter, zoom: 11.8);
    }
    final center = LatLng(
      pts.map((p) => p.latitude).reduce((a, b) => a + b) / pts.length,
      pts.map((p) => p.longitude).reduce((a, b) => a + b) / pts.length,
    );
    return CameraPosition(target: center, zoom: 11.8);
  }

  void _openFullscreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MapFullscreenPage(
          title: widget.fullscreenTitle,
          markers: _markers,
          polylines: _polylines,
          initialCamera: _fullscreenInitialCamera(),
          mapsTarget: _mapsTarget(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.stops
        .map((stop) => LatLng(stop.latitude, stop.longitude))
        .toList(growable: false);
    final initialTarget = points.isEmpty
        ? (MapsConfig.hubLocation(widget.hubId) ?? MapsConfig.metroManilaCenter)
        : points.first;

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            GoogleMap(
              initialCameraPosition: CameraPosition(
                target: initialTarget,
                zoom: 11.8,
              ),
              gestureRecognizers: _gestureRecognizers,
              markers: _markers,
              polylines: _polylines,
              myLocationButtonEnabled: false,
              mapToolbarEnabled: false,
              zoomControlsEnabled: false,
              compassEnabled: false,
              scrollGesturesEnabled: true,
              rotateGesturesEnabled: true,
              tiltGesturesEnabled: true,
              zoomGesturesEnabled: true,
              onCameraMove: (pos) => _currentCameraPosition = pos,
              onMapCreated: (controller) {
                _controller = controller;
                unawaited(_fitCamera());
              },
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MapControlButton(
                    icon: Icons.fullscreen_rounded,
                    onTap: _openFullscreen,
                    tooltip: 'Fullscreen',
                  ),
                  const SizedBox(width: 6),
                  MapControlButton(
                    icon: Icons.open_in_new_rounded,
                    onTap: () => launchMapsLocation(
                      _mapsTarget().latitude,
                      _mapsTarget().longitude,
                    ),
                    tooltip: 'Open in Maps',
                  ),
                ],
              ),
            ),
            Positioned(
              right: 8,
              bottom: widget.showLegend ? 84 : 8,
              child: Column(
                children: [
                  MapControlButton(
                    icon: Icons.add_rounded,
                    onTap: () =>
                        _controller?.animateCamera(CameraUpdate.zoomIn()),
                    tooltip: 'Zoom in',
                  ),
                  const SizedBox(height: 6),
                  MapControlButton(
                    icon: Icons.remove_rounded,
                    onTap: () =>
                        _controller?.animateCamera(CameraUpdate.zoomOut()),
                    tooltip: 'Zoom out',
                  ),
                ],
              ),
            ),
            if (widget.showLegend)
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...?widget.showHubMarker &&
                            MapsConfig.hubLocation(widget.hubId) != null
                        ? const <Widget>[
                            _MapLegendPill(
                              color: Color(0xFF3B82F6),
                              label: 'Hub',
                            ),
                          ]
                        : null,
                    const _MapLegendPill(
                      color: AppStatusColors.success,
                      label: 'Pickup',
                    ),
                    const _MapLegendPill(
                      color: AppColors.primary,
                      label: 'Delivery',
                    ),
                  ],
                ),
              ),
            if (_isPreparing)
              const Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(
                    color: Color(0x22000000),
                    child: Center(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(10),
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.4),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MapLegendPill extends StatelessWidget {
  const _MapLegendPill({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NumberedMarkerFactory {
  const _NumberedMarkerFactory._();

  static final Map<String, Future<BitmapDescriptor>> _cache =
      <String, Future<BitmapDescriptor>>{};

  static Future<BitmapDescriptor> descriptorFor({
    required int sequence,
    required bool isPickup,
    int overlapCount = 1,
  }) {
    final cacheKey =
        '${isPickup ? 'pickup' : 'delivery'}:$sequence:x$overlapCount';
    return _cache.putIfAbsent(
      cacheKey,
      () => _createDescriptor(
        sequence: sequence,
        isPickup: isPickup,
        overlapCount: overlapCount,
      ),
    );
  }

  static Future<BitmapDescriptor> _createDescriptor({
    required int sequence,
    required bool isPickup,
    required int overlapCount,
  }) async {
    try {
      const width = 88.0;
      const height = 112.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      // Green pickups, red deliveries: the redesign's pairing, and what the
      // map hints ("pickup green, delivery red") already say.
      final fillColor = isPickup ? AppStatusColors.success : AppColors.primary;
      final shadowPaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      final circleCenter = const Offset(width / 2, 32);
      const circleRadius = 24.0;

      canvas.drawCircle(
        circleCenter.translate(0, 3),
        circleRadius,
        shadowPaint,
      );

      final fillPaint = Paint()..color = fillColor;
      canvas.drawCircle(circleCenter, circleRadius, fillPaint);

      final tailPath = Path()
        ..moveTo(width / 2 - 12, 48)
        ..quadraticBezierTo(width / 2, 92, width / 2 + 12, 48)
        ..close();
      canvas.drawPath(tailPath, fillPaint);

      final borderPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      canvas.drawCircle(circleCenter, circleRadius, borderPaint);
      canvas.drawPath(tailPath, borderPaint);

      final textPainter = TextPainter(
        text: TextSpan(
          text: '$sequence',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();

      textPainter.paint(
        canvas,
        Offset(
          circleCenter.dx - textPainter.width / 2,
          circleCenter.dy - textPainter.height / 2,
        ),
      );

      // When several stops share the exact same coordinate, draw a count badge
      // on the pin so the overlap is obvious instead of looking like one stop.
      if (overlapCount > 1) {
        final badgeCenter = Offset(circleCenter.dx + 18, circleCenter.dy - 15);
        const badgeRadius = 13.0;
        canvas
          ..drawCircle(
            badgeCenter,
            badgeRadius + 1.5,
            Paint()..color = Colors.white,
          )
          ..drawCircle(
            badgeCenter,
            badgeRadius,
            Paint()..color = const Color(0xFFF59E0B),
          );

        final badgeText = TextPainter(
          text: TextSpan(
            text: '×$overlapCount',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          textDirection: ui.TextDirection.ltr,
        )..layout();
        badgeText.paint(
          canvas,
          Offset(
            badgeCenter.dx - badgeText.width / 2,
            badgeCenter.dy - badgeText.height / 2,
          ),
        );
      }

      final picture = recorder.endRecording();
      final image = await picture.toImage(width.toInt(), height.toInt());
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        return BitmapDescriptor.defaultMarkerWithHue(
          isPickup ? BitmapDescriptor.hueGreen : BitmapDescriptor.hueRed,
        );
      }

      return BitmapDescriptor.bytes(
        bytes.buffer.asUint8List(),
        width: 44,
        height: 56,
      );
    } catch (_) {
      return BitmapDescriptor.defaultMarkerWithHue(
        isPickup ? BitmapDescriptor.hueGreen : BitmapDescriptor.hueRed,
      );
    }
  }
}

String _signature(RoutePreviewMap widget) {
  return [
    widget.mapId,
    widget.hubId ?? '',
    ...widget.stops.map(
      (stop) =>
          '${stop.id}:${stop.sequence}:${stop.latitude.toStringAsFixed(5)}:${stop.longitude.toStringAsFixed(5)}:${stop.isPickup}',
    ),
  ].join('|');
}

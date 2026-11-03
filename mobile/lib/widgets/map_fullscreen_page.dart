import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../config/design_tokens.dart';
import '../utils/launcher_utils.dart';
import 'app_ui.dart';

class MapFullscreenPage extends StatefulWidget {
  const MapFullscreenPage({
    required this.title,
    required this.markers,
    required this.initialCamera,
    super.key,
    this.polylines = const {},
    this.mapsTarget,
  });

  final String title;
  final Set<Marker> markers;
  final Set<Polyline> polylines;
  final CameraPosition initialCamera;
  final LatLng? mapsTarget;

  @override
  State<MapFullscreenPage> createState() => _MapFullscreenPageState();
}

class _MapFullscreenPageState extends State<MapFullscreenPage> {
  GoogleMapController? _controller;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.textPrimary,
            side: const BorderSide(color: AppColors.border),
            minimumSize: const Size(40, 40),
            maximumSize: const Size(40, 40),
            padding: EdgeInsets.zero,
          ),
          icon: const Icon(LucideIcons.x),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          widget.title,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        actions: [
          if (widget.mapsTarget != null)
            IconButton(
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surface,
                foregroundColor: AppColors.textPrimary,
                side: const BorderSide(color: AppColors.border),
                minimumSize: const Size(40, 40),
                maximumSize: const Size(40, 40),
                padding: EdgeInsets.zero,
              ),
              icon: const Icon(LucideIcons.externalLink, size: 20),
              tooltip: 'Open in Maps',
              onPressed: () => launchMapsLocation(
                widget.mapsTarget!.latitude,
                widget.mapsTarget!.longitude,
              ),
            ),
        ],
      ),
      body: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: widget.initialCamera,
            markers: widget.markers,
            polylines: widget.polylines,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            compassEnabled: true,
            onMapCreated: (controller) => _controller = controller,
          ),
          Positioned(
            right: 12,
            // Keep the zoom controls above the gesture bar without letterboxing
            // the map itself, which is meant to run edge to edge.
            bottom: 40 + MediaQuery.paddingOf(context).bottom,
            child: Column(
              children: [
                MapControlButton(
                  icon: LucideIcons.plus,
                  onTap: () =>
                      _controller?.animateCamera(CameraUpdate.zoomIn()),
                  tooltip: 'Zoom in',
                ),
                const SizedBox(height: 8),
                MapControlButton(
                  icon: LucideIcons.minus,
                  onTap: () =>
                      _controller?.animateCamera(CameraUpdate.zoomOut()),
                  tooltip: 'Zoom out',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

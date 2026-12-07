import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/item.dart';
import 'item_screen.dart';

/// [items]' places on a map. Tapping a marker shows the place, with buttons
/// to navigate there or open its item. With [nearMe] the map starts on the
/// user when they have saved places around them, as when travelling.
class PlacesMap extends StatefulWidget {
  final List<Item> items;
  final bool nearMe;

  /// Only places of this kind, when given.
  final String? kind;

  const PlacesMap({super.key, required this.items, this.kind, this.nearMe = false});

  @override
  State<PlacesMap> createState() => _PlacesMapState();
}

class _PlacesMapState extends State<PlacesMap> {
  final _controller = MapController();
  ({Place place, Item item})? _selected;
  LatLng? _here;

  List<({Place place, Item item})> get _pins => [
        for (final item in widget.items)
          for (final place in item.places)
            if (place.onMap && (widget.kind == null || place.kind == widget.kind)) (place: place, item: item),
      ];

  /// Moves to the user if any pin is within 30 km of them; the map starts on every pin.
  Future<void> _locate(List<LatLng> points) async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission != LocationPermission.whileInUse && permission != LocationPermission.always) return;
      final pos = await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(timeLimit: Duration(seconds: 5)));
      final here = LatLng(pos.latitude, pos.longitude);
      if (!mounted) return;
      setState(() => _here = here);
      if (points
          .any((p) => Geolocator.distanceBetween(here.latitude, here.longitude, p.latitude, p.longitude) < 30000)) {
        _controller.move(here, 14);
      }
    } catch (e) {
      debugPrint('Could not find the current location: $e');
    }
  }

  static Color _color(String kind) => switch (kind) {
        'Eat & drink' => Colors.orange,
        'Sights' => Colors.deepPurple,
        'Outdoors' => Colors.green,
        'Activities' => Colors.lightBlue,
        _ => Colors.red,
      };

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pins = _pins;
    if (pins.isEmpty) {
      return Center(
        child: Text('No places with a known location yet.',
            style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.outline)),
      );
    }

    final points = [for (final pin in pins) LatLng(pin.place.latitude!, pin.place.longitude!)];
    // A filter may have hidden the selected place.
    final selected = pins.any((p) => p.place == _selected?.place) ? _selected : null;
    return Stack(
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: points.first,
            initialZoom: 15,
            initialCameraFit: points.length > 1
                ? CameraFit.bounds(bounds: LatLngBounds.fromPoints(points), padding: const EdgeInsets.all(50))
                : null,
            onMapReady: widget.nearMe ? () => _locate(points) : null,
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.reelary',
            ),
            MarkerLayer(
              markers: [
                if (_here != null)
                  Marker(
                    point: _here!,
                    width: 18,
                    height: 18,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: theme.colorScheme.surface, width: 3),
                      ),
                    ),
                  ),
                for (var i = 0; i < pins.length; i++)
                  Marker(
                    point: points[i],
                    width: 40,
                    height: 40,
                    alignment: Alignment.topCenter,
                    child: GestureDetector(
                      onTap: () => setState(() => _selected = pins[i]),
                      child: Icon(
                        Icons.location_on,
                        size: 40,
                        color: _color(pins[i].place.kind).harmonizeWith(theme.colorScheme.primary),
                      ),
                    ),
                  ),
              ],
            ),
            // Bottom left, clear of the + button.
            SimpleAttributionLayer.singleLink(text: '© OpenStreetMap contributors', alignment: Alignment.bottomLeft),
          ],
        ),
        if (selected != null)
          Positioned(
            left: 16,
            right: 16,
            // Clear of the + button.
            bottom: 88,
            child: Card(
              elevation: 3,
              color: theme.colorScheme.surfaceContainerHigh,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(selected.place.name, style: theme.textTheme.titleMedium)),
                        IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _selected = null)),
                      ],
                    ),
                    if (selected.place.tip.isNotEmpty) Text(selected.place.tip),
                    if (selected.place.address.isNotEmpty)
                      Text(selected.place.address, style: theme.textTheme.bodySmall),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.push(
                                context, MaterialPageRoute(builder: (_) => ItemScreen(itemId: selected.item.id!))),
                            child: Text(selected.item.title, overflow: TextOverflow.ellipsis),
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton.icon(
                          onPressed: () =>
                              launchUrl(Uri.parse(selected.place.mapsUrl), mode: LaunchMode.externalApplication),
                          icon: const Icon(Icons.navigation),
                          label: const Text('Navigate'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

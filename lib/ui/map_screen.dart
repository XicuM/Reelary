import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/item.dart';
import 'item_screen.dart';

/// Place kinds as the map's chips show them.
String placeKindLabel(String kind) => switch (kind) {
      'Eat & drink' => '🍽️ Eat & drink',
      'Sights' => '🏛️ Sights',
      'Outdoors' => '🌳 Outdoors',
      'Activities' => '🎟️ Activities',
      _ => kind,
    };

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
  GoogleMapController? _controller;
  ({Place place, Item item})? _selected;
  bool _located = false;

  List<({Place place, Item item})> get _pins => [
        for (final item in widget.items)
          for (final place in item.places)
            if (place.onMap && (widget.kind == null || place.kind == widget.kind)) (place: place, item: item),
      ];

  LatLngBounds _bounds(List<LatLng> points) {
    var sw = points.first, ne = points.first;
    for (final p in points) {
      sw = LatLng(
          p.latitude < sw.latitude ? p.latitude : sw.latitude, p.longitude < sw.longitude ? p.longitude : sw.longitude);
      ne = LatLng(
          p.latitude > ne.latitude ? p.latitude : ne.latitude, p.longitude > ne.longitude ? p.longitude : ne.longitude);
    }
    return LatLngBounds(southwest: sw, northeast: ne);
  }

  /// Starts on the user if any pin is within 30 km of them, else shows every pin.
  Future<void> _frame(GoogleMapController controller, List<LatLng> points) async {
    if (widget.nearMe) {
      try {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
          if (mounted) setState(() => _located = true);
          final here = await Geolocator.getLastKnownPosition() ??
              await Geolocator.getCurrentPosition(
                  locationSettings: const LocationSettings(timeLimit: Duration(seconds: 5)));
          if (points
              .any((p) => Geolocator.distanceBetween(here.latitude, here.longitude, p.latitude, p.longitude) < 30000)) {
            await controller.animateCamera(CameraUpdate.newLatLngZoom(LatLng(here.latitude, here.longitude), 14));
            return;
          }
        }
      } catch (e) {
        debugPrint('Could not find the current location: $e');
      }
    }
    if (points.length > 1) {
      await Future.delayed(const Duration(milliseconds: 100));
      await controller.animateCamera(CameraUpdate.newLatLngBounds(_bounds(points), 50));
    }
  }

  static double _hue(String kind) => switch (kind) {
        'Eat & drink' => BitmapDescriptor.hueOrange,
        'Sights' => BitmapDescriptor.hueViolet,
        'Outdoors' => BitmapDescriptor.hueGreen,
        'Activities' => BitmapDescriptor.hueAzure,
        _ => BitmapDescriptor.hueRed,
      };

  @override
  void dispose() {
    _controller?.dispose();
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
        GoogleMap(
          initialCameraPosition: CameraPosition(target: points.first, zoom: pins.length == 1 ? 15 : 12),
          onMapCreated: (controller) {
            _controller = controller;
            _frame(controller, points);
          },
          markers: {
            for (var i = 0; i < pins.length; i++)
              Marker(
                markerId: MarkerId('$i'),
                position: points[i],
                icon: BitmapDescriptor.defaultMarkerWithHue(_hue(pins[i].place.kind)),
                infoWindow: InfoWindow(title: pins[i].place.name),
                onTap: () => setState(() => _selected = pins[i]),
              ),
          },
          myLocationEnabled: _located,
          myLocationButtonEnabled: _located,
          mapToolbarEnabled: false,
        ),
        if (selected != null)
          Positioned(
            left: 16,
            right: 16,
            // Clear of the + button.
            bottom: 88,
            child: Card(
              elevation: 8,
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

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/item.dart';
import 'item_screen.dart';

/// Shows [items]' places on a map. Tapping a marker shows the place, with
/// buttons to navigate there or open its item.
class MapScreen extends StatefulWidget {
  final List<Item> items;
  final String title;

  const MapScreen({super.key, required this.items, required this.title});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  GoogleMapController? _controller;
  ({Place place, Item item})? _selected;

  List<({Place place, Item item})> get _pins => [
        for (final item in widget.items)
          for (final place in item.places)
            if (place.onMap) (place: place, item: item),
      ];

  LatLngBounds _bounds(List<LatLng> points) {
    var sw = points.first, ne = points.first;
    for (final p in points) {
      sw = LatLng(p.latitude < sw.latitude ? p.latitude : sw.latitude, p.longitude < sw.longitude ? p.longitude : sw.longitude);
      ne = LatLng(p.latitude > ne.latitude ? p.latitude : ne.latitude, p.longitude > ne.longitude ? p.longitude : ne.longitude);
    }
    return LatLngBounds(southwest: sw, northeast: ne);
  }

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
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Center(
          child: Text('No places with a known location yet.',
              style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.outline)),
        ),
      );
    }

    final points = [for (final pin in pins) LatLng(pin.place.latitude!, pin.place.longitude!)];
    final selected = _selected;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: CameraPosition(target: points.first, zoom: pins.length == 1 ? 15 : 12),
            onMapCreated: (controller) {
              _controller = controller;
              if (points.length > 1) {
                Future.delayed(const Duration(milliseconds: 100),
                    () => controller.animateCamera(CameraUpdate.newLatLngBounds(_bounds(points), 50)));
              }
            },
            markers: {
              for (var i = 0; i < pins.length; i++)
                Marker(
                  markerId: MarkerId('$i'),
                  position: points[i],
                  infoWindow: InfoWindow(title: pins[i].place.name),
                  onTap: () => setState(() => _selected = pins[i]),
                ),
            },
            myLocationButtonEnabled: false,
            mapToolbarEnabled: false,
          ),
          if (selected != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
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
                              onPressed: () => Navigator.push(context,
                                  MaterialPageRoute(builder: (_) => ItemScreen(itemId: selected.item.id!))),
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
      ),
    );
  }
}

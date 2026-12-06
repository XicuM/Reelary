import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart' as geo;

import '../models/item.dart';

class GeocodingService {
  /// [place] with coordinates, or null when it cannot be found (or the
  /// platform has no geocoder, as on desktop).
  Future<Place?> locate(Place place) async {
    final query = [place.name, place.address, place.city, place.country].where((s) => s.isNotEmpty).join(', ');
    try {
      final found = await geo.locationFromAddress(query);
      if (found.isNotEmpty) return place.withCoordinates(found.first.latitude, found.first.longitude);
    } catch (e) {
      debugPrint('Could not geocode "$query": $e');
    }
    return null;
  }
}

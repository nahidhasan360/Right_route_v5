import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart';

class DriveRouteController extends GetxController {
  // ========== OBSERVABLE VARIABLES ==========
  final isLoading = false.obs;
  final routePolyline = <LatLng>[].obs;
  final routeWaypoints = <Map<String, dynamic>>[].obs;
  final pointsOfInterest = <Map<String, dynamic>>[].obs;

  // Route info
  final routeName = 'Default Route'.obs;
  final totalDistance = '0.0 miles'.obs;
  final totalDuration = '0 min'.obs;

  // Vehicle position
  final vehicleLat = 23.8103.obs;
  final vehicleLng = 90.4125.obs;
  final vehicleBearing = 0.0.obs;

  // Current step index for turn-by-turn
  final currentStepIndex = 0.obs;
  final turnInstructions = <Map<String, dynamic>>[].obs;

  @override
  void onInit() {
    super.onInit();
    _receiveRouteData();
  }

  // ========== RECEIVE ROUTE DATA FROM PREVIOUS SCREEN ==========
  void _receiveRouteData() {
    try {
      final args = Get.arguments;

      if (args != null && args is Map) {
        debugPrint('═══════════════════════════════════════════════════');
        debugPrint('📥 DRIVE ROUTE CONTROLLER: RECEIVING DATA');
        debugPrint('═══════════════════════════════════════════════════');

        if (args['routePoints'] != null) {
          List<dynamic> receivedPoints = args['routePoints'];

          // Convert to waypoints
          routeWaypoints.value = receivedPoints.asMap().entries.map((entry) {
            int idx = entry.key;
            var point = entry.value;
            return {
              'lat': point.latitude as double,
              'lng': point.longitude as double,
              'instruction': idx == 0
                  ? 'Starting point'
                  : idx == receivedPoints.length - 1
                  ? 'Destination reached'
                  : 'Continue on route',
            };
          }).toList();

          // Set vehicle start position
          if (routeWaypoints.isNotEmpty) {
            vehicleLat.value = routeWaypoints[0]['lat'];
            vehicleLng.value = routeWaypoints[0]['lng'];
          }

          // Fetch REAL route polyline
          _fetchRealRoute();
        }

        // Get route name if provided
        if (args['routeName'] != null) {
          routeName.value = args['routeName'];
        }
      } else {
        debugPrint('⚠️ No arguments, using default waypoints');
        _setDefaultWaypoints();
      }
    } catch (e) {
      debugPrint('❌ Error receiving route data: $e');
      _setDefaultWaypoints();
    }
  }

  void _setDefaultWaypoints() {
    routeWaypoints.value = [
      {'lat': 23.8103, 'lng': 90.4125, 'instruction': 'Starting point'},
      {'lat': 23.8150, 'lng': 90.4180, 'instruction': 'Continue straight'},
      {'lat': 23.8200, 'lng': 90.4250, 'instruction': 'Destination reached'},
    ];
    vehicleLat.value = routeWaypoints[0]['lat'];
    vehicleLng.value = routeWaypoints[0]['lng'];
    _fetchRealRoute();
  }

  // ========== FETCH REAL ROUTE FROM OSRM API ==========
  Future<void> _fetchRealRoute() async {
    if (routeWaypoints.length < 2) {
      debugPrint('❌ Need at least 2 waypoints for route');
      return;
    }

    isLoading.value = true;

    try {
      // Build coordinates string: lng,lat;lng,lat;...
      String coordinates = routeWaypoints
          .map((wp) => '${wp['lng']},${wp['lat']}')
          .join(';');

      // OSRM API (free, no API key needed)
      final url = Uri.parse(
        'http://router.project-osrm.org/route/v1/driving/$coordinates'
            '?overview=full&geometries=geojson&steps=true&annotations=true',
      );

      debugPrint('🌐 Fetching route from OSRM...');
      debugPrint('📍 URL: $url');

      final response = await http.get(url).timeout(
        Duration(seconds: 15),
        onTimeout: () {
          throw Exception('Request timeout');
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        if (data['code'] == 'Ok' && data['routes'] != null && data['routes'].isNotEmpty) {
          final route = data['routes'][0];

          // ✅ Extract polyline coordinates
          final geometry = route['geometry'];
          if (geometry != null && geometry['coordinates'] != null) {
            List<dynamic> coords = geometry['coordinates'];

            routePolyline.value = coords.map((coord) {
              // GeoJSON format: [lng, lat]
              return LatLng(coord[1].toDouble(), coord[0].toDouble());
            }).toList();

            debugPrint('✅ Real route polyline: ${routePolyline.length} points');
          }

          // ✅ Extract distance & duration
          double distanceMeters = (route['distance'] ?? 0).toDouble();
          double durationSeconds = (route['duration'] ?? 0).toDouble();

          double distanceMiles = distanceMeters / 1609.34;
          int durationMinutes = (durationSeconds / 60).round();

          totalDistance.value = '${distanceMiles.toStringAsFixed(1)} miles';
          totalDuration.value = '$durationMinutes min';

          debugPrint('📏 Distance: ${totalDistance.value}');
          debugPrint('⏱️ Duration: ${totalDuration.value}');

          // ✅ Extract turn-by-turn instructions
          _extractTurnInstructions(route);

          // ✅ Generate POIs along route
          _generatePOIsAlongRoute();

        } else {
          debugPrint('❌ OSRM error: ${data['code']}');
          _fallbackToStraightLine();
        }
      } else {
        debugPrint('❌ HTTP error: ${response.statusCode}');
        _fallbackToStraightLine();
      }
    } catch (e) {
      debugPrint('❌ Route fetch error: $e');
      _fallbackToStraightLine();
    } finally {
      isLoading.value = false;
    }
  }

  // ========== EXTRACT TURN-BY-TURN INSTRUCTIONS ==========
  void _extractTurnInstructions(Map<String, dynamic> route) {
    turnInstructions.clear();

    try {
      final legs = route['legs'] as List?;
      if (legs == null) return;

      for (var leg in legs) {
        final steps = leg['steps'] as List?;
        if (steps == null) continue;

        for (var step in steps) {
          final maneuver = step['maneuver'];
          if (maneuver == null) continue;

          final location = maneuver['location'];
          final instruction = _buildInstruction(
            maneuver['type'] ?? '',
            maneuver['modifier'] ?? '',
            step['name'] ?? '',
          );

          turnInstructions.add({
            'lat': location[1],
            'lng': location[0],
            'instruction': instruction,
            'type': maneuver['type'],
            'modifier': maneuver['modifier'] ?? '',
            'distance': step['distance'] ?? 0,
          });
        }
      }

      debugPrint('✅ Extracted ${turnInstructions.length} turn instructions');

      // Update waypoints with real instructions
      _updateWaypointsWithInstructions();

    } catch (e) {
      debugPrint('❌ Error extracting instructions: $e');
    }
  }

  String _buildInstruction(String type, String modifier, String streetName) {
    String instruction = '';

    switch (type) {
      case 'depart':
        instruction = streetName.isNotEmpty
            ? 'Start on $streetName'
            : 'Start navigation';
        break;
      case 'arrive':
        instruction = 'Arrive at destination';
        break;
      case 'turn':
        instruction = 'Turn $modifier';
        if (streetName.isNotEmpty) instruction += ' onto $streetName';
        break;
      case 'continue':
        instruction = streetName.isNotEmpty
            ? 'Continue on $streetName'
            : 'Continue straight';
        break;
      case 'merge':
        instruction = 'Merge $modifier';
        if (streetName.isNotEmpty) instruction += ' onto $streetName';
        break;
      case 'fork':
        instruction = 'Take the $modifier fork';
        break;
      case 'roundabout':
        instruction = 'Enter roundabout';
        break;
      case 'exit roundabout':
        instruction = 'Exit roundabout';
        break;
      case 'ramp':
        instruction = 'Take the ramp $modifier';
        break;
      default:
        instruction = streetName.isNotEmpty
            ? 'Continue on $streetName'
            : 'Continue';
    }

    return instruction;
  }

  void _updateWaypointsWithInstructions() {
    if (turnInstructions.isEmpty) return;

    // Add first and last instructions to waypoints
    if (turnInstructions.isNotEmpty && routeWaypoints.isNotEmpty) {
      routeWaypoints[0]['instruction'] = turnInstructions.first['instruction'];
    }
    if (turnInstructions.length > 1 && routeWaypoints.length > 1) {
      routeWaypoints[routeWaypoints.length - 1]['instruction'] =
      turnInstructions.last['instruction'];
    }
  }

  // ========== FALLBACK TO STRAIGHT LINE ==========
  void _fallbackToStraightLine() {
    debugPrint('⚠️ Using straight line fallback');

    routePolyline.value = routeWaypoints
        .map((wp) => LatLng(wp['lat'], wp['lng']))
        .toList();

    // Calculate approximate distance
    double totalDist = 0;
    for (int i = 0; i < routeWaypoints.length - 1; i++) {
      totalDist += _calculateDistance(
        routeWaypoints[i]['lat'],
        routeWaypoints[i]['lng'],
        routeWaypoints[i + 1]['lat'],
        routeWaypoints[i + 1]['lng'],
      );
    }

    totalDistance.value = '${(totalDist / 1609.34).toStringAsFixed(1)} miles';
  }

  double _calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    const double earthRadius = 6371000; // meters
    double dLat = _toRadians(lat2 - lat1);
    double dLon = _toRadians(lon2 - lon1);

    double a =
        (math.sin(dLat / 2) * math.sin(dLat / 2)) +
            (math.cos(_toRadians(lat1)) * math.cos(_toRadians(lat2)) *
                math.sin(dLon / 2) * math.sin(dLon / 2));

    double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  double _toRadians(double degrees) => degrees * math.pi / 180;

  // ========== GENERATE POIs ALONG ROUTE ==========
  void _generatePOIsAlongRoute() {
    pointsOfInterest.clear();

    if (routePolyline.length < 10) return;

    final poiTypes = [
      {'name': 'Gas Station', 'color': '#FF0000'},
      {'name': 'Rest Area', 'color': '#0000FF'},
      {'name': 'Truck Stop', 'color': '#FFA500'},
      {'name': 'Restaurant', 'color': '#00FF00'},
      {'name': 'Weighing Station', 'color': '#800080'},
      {'name': 'Port of Entry', 'color': '#008080'},
    ];

    // Place POIs at intervals along the route
    int interval = routePolyline.length ~/ 6;

    for (int i = 0; i < 6 && i * interval < routePolyline.length; i++) {
      int index = (i + 1) * interval;
      if (index >= routePolyline.length) index = routePolyline.length - 1;

      LatLng point = routePolyline[index];

      // Offset slightly from route
      pointsOfInterest.add({
        'name': poiTypes[i]['name'],
        'lat': point.latitude + 0.002,
        'lng': point.longitude - 0.002,
        'color': poiTypes[i]['color'],
      });
    }

    debugPrint('✅ Generated ${pointsOfInterest.length} POIs');
  }

  // ========== UPDATE VEHICLE POSITION ==========
  void updateVehiclePosition(double lat, double lng, double bearing) {
    vehicleLat.value = lat;
    vehicleLng.value = lng;
    vehicleBearing.value = bearing;

    // Check proximity to turn instructions
    _checkProximityToTurns();
  }

  void _checkProximityToTurns() {
    for (int i = currentStepIndex.value; i < turnInstructions.length; i++) {
      final turn = turnInstructions[i];
      double distance = _calculateDistance(
        vehicleLat.value,
        vehicleLng.value,
        turn['lat'],
        turn['lng'],
      );

      // Within 50 meters of turn
      if (distance < 50) {
        currentStepIndex.value = i;
        break;
      }
    }
  }

  // Get current instruction
  String get currentInstruction {
    if (turnInstructions.isEmpty) return 'Continue on route';
    if (currentStepIndex.value >= turnInstructions.length) return 'Destination reached';
    return turnInstructions[currentStepIndex.value]['instruction'] ?? 'Continue';
  }

  // Get next instruction
  String get nextInstruction {
    if (turnInstructions.isEmpty) return '';
    int nextIndex = currentStepIndex.value + 1;
    if (nextIndex >= turnInstructions.length) return 'Then arrive at destination';
    return 'Then: ${turnInstructions[nextIndex]['instruction']}';
  }
}
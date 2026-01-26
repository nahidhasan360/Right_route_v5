import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:geocoding/geocoding.dart';
import 'package:http/http.dart' as http;

import '../drive_route_map/drive_route_map.dart';

class ConfirmRouteController extends GetxController {
  // Controllers
  final TextEditingController routeNameController = TextEditingController();
  final MapController mapController = MapController();

  // Observable states
  final RxString distance = '0.0 miles'.obs;
  final RxBool isLoading = false.obs;
  final RxBool isAddPinMode = false.obs;
  final RxDouble currentZoom = 10.0.obs;

  // Location
  LatLng currentLocation = LatLng(43.5460, -96.7313);

  // Waypoints data
  final RxList<LatLng> waypointPositions = <LatLng>[].obs;
  final RxList<TextEditingController> waypointControllers = <TextEditingController>[].obs;
  final RxList<String> waypoints = <String>[].obs;

  // Route geometry from OSRM
  List<LatLng> routeGeometry = [];

  // Selection
  final RxInt selectedPinIndex = (-1).obs;
  final RxInt selectedWaypointIndex = (-1).obs;

  @override
  void onInit() {
    super.onInit();
    debugPrint('═══════════════════════════════════════════════════');
    debugPrint('🚀 CONTROLLER INITIALIZED');
    routeNameController.text = 'Name Your Route';
    _initializeFromArguments();
    _requestLocationPermission();
  }

  @override
  void onClose() {
    debugPrint('🔴 CONTROLLER CLOSING');
    routeNameController.dispose();
    _clearWaypointControllers();
    super.onClose();
  }

  // ═══════════════════════════════════════════════════════════
  // INITIALIZATION - RECEIVE DATA FROM PREVIOUS SCREEN
  // ═══════════════════════════════════════════════════════════

  void _initializeFromArguments() {
    try {
      final args = Get.arguments;

      debugPrint('═══════════════════════════════════════════════════');
      debugPrint('📥 RECEIVING DATA FROM PREVIOUS SCREEN');

      if (args != null && args is Map) {
        final String? startLocation = args['startLocation'] as String?;
        final String? endLocation = args['endLocation'] as String?;
        final List<String>? routeSegments = args['routeSegments'] as List<String>?;
        final String? permitType = args['permitType'] as String?;

        debugPrint('📍 Start Location: $startLocation');
        debugPrint('📍 End Location: $endLocation');
        debugPrint('🛣️  Route Segments: ${routeSegments?.length ?? 0}');
        debugPrint('🏷️  Permit Type: $permitType');

        waypoints.clear();
        _clearWaypointControllers();
        waypointPositions.clear();

        // Add start location
        if (startLocation != null && startLocation.isNotEmpty) {
          waypoints.add(startLocation);
          waypointControllers.add(TextEditingController(text: startLocation));
        } else {
          waypoints.add('Your current location');
          waypointControllers.add(TextEditingController(text: 'Your current location'));
        }

        // Add route segments
        if (routeSegments != null) {
          for (var segment in routeSegments) {
            if (segment.isNotEmpty) {
              waypoints.add(segment);
              waypointControllers.add(TextEditingController(text: segment));
              debugPrint('  ➕ Segment: $segment');
            }
          }
        }

        // Add end location
        if (endLocation != null && endLocation.isNotEmpty) {
          waypoints.add(endLocation);
          waypointControllers.add(TextEditingController(text: endLocation));
        }

        // Set route name
        if (permitType != null && permitType.isNotEmpty) {
          routeNameController.text = permitType;
        }

        debugPrint('✅ Total waypoints received: ${waypoints.length}');

        for (int i = 0; i < waypoints.length; i++) {
          debugPrint('  [$i] ${waypoints[i]}');
        }
      } else {
        debugPrint('⚠️  No arguments received - using default waypoints');
        _setDefaultWaypoints();
      }

      _initializeWaypointPositions();
      debugPrint('═══════════════════════════════════════════════════\n');
    } catch (e, stackTrace) {
      debugPrint('❌ INITIALIZATION ERROR: $e');
      debugPrint('📜 Stack trace: $stackTrace');
      _setDefaultWaypoints();
      _initializeWaypointPositions();
    }
  }

  void _clearWaypointControllers() {
    for (var c in waypointControllers) {
      c.dispose();
    }
    waypointControllers.clear();
  }

  void _setDefaultWaypoints() {
    waypoints.clear();
    _clearWaypointControllers();

    final defaults = [
      'Sioux Falls, SD',
      'I-29 S',
      'I-90 W',
      'Rapid City, SD'
    ];

    for (var wp in defaults) {
      waypoints.add(wp);
      waypointControllers.add(TextEditingController(text: wp));
    }

    routeNameController.text = 'Name Your Route';
    debugPrint('✅ Default waypoints set: ${defaults.length}');
  }

  void _initializeWaypointPositions() {
    waypointPositions.clear();
    // Initialize all positions to current location temporarily
    for (int i = 0; i < waypoints.length; i++) {
      waypointPositions.add(currentLocation);
    }
    debugPrint('✅ Initialized ${waypointPositions.length} waypoint positions');
  }

  // ═══════════════════════════════════════════════════════════
  // LOCATION PERMISSION & GEOCODING
  // ═══════════════════════════════════════════════════════════

  Future<void> _requestLocationPermission() async {
    try {
      debugPrint('🔐 Requesting location permission...');
      final status = await Permission.location.request();

      if (status.isGranted) {
        debugPrint('✅ Location permission granted');
        await _getCurrentLocation();
      } else {
        debugPrint('⚠️  Location permission denied - using default location');
        await _geocodeAllWaypoints();
      }
    } catch (e, stackTrace) {
      debugPrint('❌ PERMISSION ERROR: $e');
      debugPrint('📜 Stack trace: $stackTrace');
      await _geocodeAllWaypoints();
    }
  }

  Future<void> _getCurrentLocation() async {
    try {
      debugPrint('📍 Getting current location...');

      bool enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        debugPrint('⚠️  Location services disabled');
        await _geocodeAllWaypoints();
        return;
      }

      Position pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      currentLocation = LatLng(pos.latitude, pos.longitude);
      debugPrint('✅ Current location: ${pos.latitude}, ${pos.longitude}');

      // Update first waypoint if it's "current location"
      if (waypoints.isNotEmpty &&
          waypoints[0].toLowerCase().contains('current')) {
        String addr = await _getAddressFromCoordinates(
            pos.latitude,
            pos.longitude
        );
        waypoints[0] = addr;
        waypointControllers[0].text = addr;
        waypointPositions[0] = currentLocation;
        debugPrint('✅ Updated first waypoint: $addr');
      }

      await _geocodeAllWaypoints();
    } catch (e, stackTrace) {
      debugPrint('❌ GET LOCATION ERROR: $e');
      debugPrint('📜 Stack trace: $stackTrace');
      await _geocodeAllWaypoints();
    }
  }

  Future<String> _getAddressFromCoordinates(double lat, double lng) async {
    try {
      debugPrint('🔍 Reverse geocoding: $lat, $lng');
      List<Placemark> places = await placemarkFromCoordinates(lat, lng);

      if (places.isNotEmpty) {
        Placemark p = places[0];
        List<String> parts = [];

        if (p.street != null && p.street!.isNotEmpty) parts.add(p.street!);
        if (p.locality != null && p.locality!.isNotEmpty) parts.add(p.locality!);
        if (p.administrativeArea != null && p.administrativeArea!.isNotEmpty) {
          parts.add(p.administrativeArea!);
        }

        if (parts.isNotEmpty) {
          String addr = parts.join(', ');
          debugPrint('✅ Address: $addr');
          return addr;
        }
      }

      return '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';
    } catch (e) {
      debugPrint('❌ Reverse geocode error: $e');
      return '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';
    }
  }

  Future<void> _geocodeAllWaypoints() async {
    debugPrint('═══════════════════════════════════════════════════');
    debugPrint('🌍 GEOCODING ALL WAYPOINTS');
    debugPrint('📊 Total waypoints: ${waypoints.length}');

    isLoading.value = true;

    for (int i = 0; i < waypoints.length; i++) {
      String addr = waypoints[i];

      try {
        debugPrint('[$i/${waypoints.length}] Geocoding: "$addr"');
        LatLng? coords = await _geocodeAddress(addr);

        if (coords != null) {
          if (i < waypointPositions.length) {
            waypointPositions[i] = coords;
          } else {
            waypointPositions.add(coords);
          }
          debugPrint('  ✅ ${coords.latitude.toStringAsFixed(6)}, ${coords.longitude.toStringAsFixed(6)}');
        } else {
          debugPrint('  ⚠️  Geocode failed - using offset position');
          LatLng fallback = LatLng(
            currentLocation.latitude + (i * 0.3),
            currentLocation.longitude + (i * 0.3),
          );

          if (i < waypointPositions.length) {
            waypointPositions[i] = fallback;
          } else {
            waypointPositions.add(fallback);
          }
        }
      } catch (e) {
        debugPrint('  ❌ Error: $e');
      }

      await Future.delayed(const Duration(milliseconds: 200));
    }

    debugPrint('✅ Geocoding complete');
    await _getOSRMRoute();

    isLoading.value = false;

    // Fit map to show all waypoints
    _fitMapToWaypoints();

    debugPrint('═══════════════════════════════════════════════════\n');
  }

  Future<LatLng?> _geocodeAddress(String address) async {
    try {
      List<Location> locs = await locationFromAddress(address);
      if (locs.isNotEmpty) {
        return LatLng(locs[0].latitude, locs[0].longitude);
      }
    } catch (e) {
      debugPrint('  Geocode service error: $e');
    }
    return null;
  }

  // ═══════════════════════════════════════════════════════════
  // ROUTE CALCULATION (OSRM)
  // ═══════════════════════════════════════════════════════════

  Future<void> _getOSRMRoute() async {
    if (waypointPositions.length < 2) {
      debugPrint('⚠️  Need at least 2 waypoints for routing');
      distance.value = '0.0 miles';
      routeGeometry.clear();
      return;
    }

    try {
      debugPrint('🛣️  CALCULATING ROUTE (OSRM)');
      debugPrint('📊 Waypoints: ${waypointPositions.length}');

      String coords = waypointPositions
          .map((p) => '${p.longitude},${p.latitude}')
          .join(';');

      String url = 'https://router.project-osrm.org/route/v1/driving/$coords?overview=full&geometries=geojson';

      final res = await http.get(Uri.parse(url)).timeout(
        const Duration(seconds: 15),
      );

      if (res.statusCode == 200) {
        final data = json.decode(res.body);

        if (data['routes'] != null && data['routes'].isNotEmpty) {
          var route = data['routes'][0];
          double distMeters = (route['distance'] ?? 0).toDouble();
          double distMiles = distMeters * 0.000621371;
          distance.value = '${distMiles.toStringAsFixed(1)} miles';

          var coords = route['geometry']['coordinates'] as List;
          routeGeometry = coords
              .map<LatLng>((c) => LatLng(c[1], c[0]))
              .toList();

          debugPrint('✅ Route calculated');
          debugPrint('📏 Distance: ${distance.value}');
          debugPrint('📍 Route points: ${routeGeometry.length}');
        } else {
          debugPrint('⚠️  No routes in response');
          _fallbackStraightLine();
        }
      } else {
        debugPrint('⚠️  OSRM HTTP ${res.statusCode}');
        _fallbackStraightLine();
      }
    } catch (e, stackTrace) {
      debugPrint('❌ OSRM ERROR: $e');
      debugPrint('📜 Stack trace: $stackTrace');
      _fallbackStraightLine();
    }
  }

  void _fallbackStraightLine() {
    routeGeometry = List.from(waypointPositions);
    double totalDist = 0;

    for (int i = 0; i < waypointPositions.length - 1; i++) {
      totalDist += Geolocator.distanceBetween(
        waypointPositions[i].latitude,
        waypointPositions[i].longitude,
        waypointPositions[i + 1].latitude,
        waypointPositions[i + 1].longitude,
      );
    }

    distance.value = '${(totalDist * 0.000621371).toStringAsFixed(1)} miles';
    debugPrint('⚠️  Using straight line: ${distance.value}');
  }

  // ═══════════════════════════════════════════════════════════
  // ADD PIN MODE
  // ═══════════════════════════════════════════════════════════

  void toggleAddPinMode() {
    isAddPinMode.value = !isAddPinMode.value;

    debugPrint('═══════════════════════════════════════════════════');
    debugPrint('🔧 ADD PIN MODE: ${isAddPinMode.value ? "ON" : "OFF"}');

    if (isAddPinMode.value) {
      selectedPinIndex.value = -1;
      selectedWaypointIndex.value = -1;
    }

    Get.snackbar(
      isAddPinMode.value ? '✅ Add Pin Mode ON' : '❌ Add Pin Mode OFF',
      isAddPinMode.value
          ? 'Tap anywhere on the map to add a waypoint'
          : 'Add pin mode disabled',
      backgroundColor: isAddPinMode.value
          ? Colors.green.withOpacity(0.9)
          : Colors.grey.withOpacity(0.8),
      colorText: Colors.white,
      snackPosition: SnackPosition.TOP,
      duration: const Duration(seconds: 2),
    );

    debugPrint('═══════════════════════════════════════════════════\n');
  }

  Future<void> addPinAtLocation(LatLng location) async {
    debugPrint('═══════════════════════════════════════════════════');
    debugPrint('➕ ADDING NEW PIN');
    debugPrint('📍 Location: ${location.latitude}, ${location.longitude}');

    try {
      isLoading.value = true;

      debugPrint('🔍 Getting address...');
      String addr = await _getAddressFromCoordinates(
        location.latitude,
        location.longitude,
      );
      String name = addr.isNotEmpty ? addr : 'Waypoint ${waypoints.length + 1}';

      debugPrint('📝 Address: $name');

      waypoints.add(name);
      waypointControllers.add(TextEditingController(text: name));
      waypointPositions.add(location);

      debugPrint('✅ Waypoint added');
      debugPrint('📊 Total waypoints: ${waypoints.length}');

      await _getOSRMRoute();

      isLoading.value = false;

      Get.snackbar(
        '✅ Pin Added',
        name,
        backgroundColor: const Color(0xFFFF6B35).withOpacity(0.9),
        colorText: Colors.white,
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 2),
      );

      debugPrint('═══════════════════════════════════════════════════\n');
    } catch (e, stackTrace) {
      debugPrint('❌ ADD PIN ERROR: $e');
      debugPrint('📜 Stack trace: $stackTrace');
      isLoading.value = false;
    }
  }

  // ═══════════════════════════════════════════════════════════
  // DELETE PIN
  // ═══════════════════════════════════════════════════════════

  Future<void> deleteSelectedPin() async {
    debugPrint('═══════════════════════════════════════════════════');
    debugPrint('🗑️  DELETE PIN');
    debugPrint('🔴 Selected index: ${selectedPinIndex.value}');

    if (selectedPinIndex.value < 0) {
      debugPrint('❌ No pin selected');
      Get.snackbar(
        '⚠️  No Pin Selected',
        'Please select a pin first by tapping a waypoint field',
        backgroundColor: Colors.orange.withOpacity(0.9),
        colorText: Colors.white,
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 2),
      );
      debugPrint('═══════════════════════════════════════════════════\n');
      return;
    }

    if (waypoints.length <= 2) {
      debugPrint('❌ Cannot delete - minimum 2 waypoints required');
      Get.snackbar(
        '⚠️  Cannot Delete',
        'You need at least 2 waypoints for a route',
        backgroundColor: Colors.orange.withOpacity(0.9),
        colorText: Colors.white,
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 2),
      );
      debugPrint('═══════════════════════════════════════════════════\n');
      return;
    }

    try {
      isLoading.value = true;

      int idx = selectedPinIndex.value;
      String deleted = waypoints[idx];

      debugPrint('🗑️  Deleting waypoint $idx: "$deleted"');

      waypoints.removeAt(idx);
      waypointControllers[idx].dispose();
      waypointControllers.removeAt(idx);
      waypointPositions.removeAt(idx);

      selectedPinIndex.value = -1;
      selectedWaypointIndex.value = -1;

      debugPrint('✅ Pin deleted');
      debugPrint('📊 Remaining waypoints: ${waypoints.length}');

      await _getOSRMRoute();

      isLoading.value = false;

      Get.snackbar(
        '✅ Pin Deleted',
        deleted,
        backgroundColor: Colors.red.withOpacity(0.9),
        colorText: Colors.white,
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 2),
      );

      debugPrint('═══════════════════════════════════════════════════\n');
    } catch (e, stackTrace) {
      debugPrint('❌ DELETE ERROR: $e');
      debugPrint('📜 Stack trace: $stackTrace');
      isLoading.value = false;
    }
  }

  // ═══════════════════════════════════════════════════════════
  // WAYPOINT LIST OPERATIONS
  // ═══════════════════════════════════════════════════════════

  void selectWaypoint(int idx) {
    selectedWaypointIndex.value = idx;
    selectedPinIndex.value = idx;
    debugPrint('📝 Waypoint $idx selected from list');
  }

  void addWaypointAt(int idx) {
    debugPrint('═══════════════════════════════════════════════════');
    debugPrint('➕ ADDING WAYPOINT AT INDEX ${idx + 1}');

    try {
      if (idx >= 0 && idx < waypoints.length) {
        waypoints.insert(idx + 1, '');
        waypointControllers.insert(idx + 1, TextEditingController(text: ''));

        LatLng newPos;
        if (idx < waypointPositions.length - 1) {
          // Midpoint between current and next
          newPos = LatLng(
            (waypointPositions[idx].latitude +
                waypointPositions[idx + 1].latitude) / 2,
            (waypointPositions[idx].longitude +
                waypointPositions[idx + 1].longitude) / 2,
          );
        } else {
          // Slight offset from last point
          newPos = LatLng(
            waypointPositions[idx].latitude + 0.01,
            waypointPositions[idx].longitude + 0.01,
          );
        }
        waypointPositions.insert(idx + 1, newPos);

        debugPrint('✅ Empty waypoint added at ${idx + 1}');
        debugPrint('📊 Total waypoints: ${waypoints.length}');
      }
    } catch (e, stackTrace) {
      debugPrint('❌ ADD WAYPOINT ERROR: $e');
      debugPrint('📜 Stack trace: $stackTrace');
    }

    debugPrint('═══════════════════════════════════════════════════\n');
  }

  void deleteSelectedWaypoint() {
    debugPrint('🗑️  DELETE FROM LIST: ${selectedWaypointIndex.value}');

    if (selectedWaypointIndex.value >= 0 &&
        selectedWaypointIndex.value < waypoints.length) {
      if (waypoints.length > 2) {
        int idx = selectedWaypointIndex.value;
        String deleted = waypoints[idx];

        waypoints.removeAt(idx);
        waypointControllers[idx].dispose();
        waypointControllers.removeAt(idx);
        waypointPositions.removeAt(idx);

        selectedWaypointIndex.value = -1;
        selectedPinIndex.value = -1;

        _getOSRMRoute();

        debugPrint('✅ Waypoint deleted: $deleted');
      } else {
        Get.snackbar(
          'Cannot Delete',
          'Need at least 2 waypoints',
          backgroundColor: Colors.orange.withOpacity(0.8),
          colorText: Colors.white,
        );
      }
    }
  }

  void updateWaypoint(int idx, String val) {
    if (idx >= 0 && idx < waypoints.length) {
      waypoints[idx] = val;
      debugPrint('📝 Waypoint $idx updated: "$val"');
    }
  }

  void updateRouteName(String val) {
    routeNameController.text = val;
  }

  Future<void> updateRoute() async {
    debugPrint('═══════════════════════════════════════════════════');
    debugPrint('🔄 UPDATE ROUTE');

    try {
      isLoading.value = true;
      await _geocodeAllWaypoints();

      Get.snackbar(
        '✅ Route Updated',
        'Map refreshed with current waypoints',
        backgroundColor: Colors.green.withOpacity(0.9),
        colorText: Colors.white,
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 2),
      );

      debugPrint('✅ Update complete');
    } catch (e, stackTrace) {
      debugPrint('❌ UPDATE ERROR: $e');
      debugPrint('📜 Stack trace: $stackTrace');
    }

    debugPrint('═══════════════════════════════════════════════════\n');
  }

  // ═══════════════════════════════════════════════════════════
  // MAP CONTROLS
  // ═══════════════════════════════════════════════════════════

  void zoomIn() {
    try {
      double newZoom = currentZoom.value + 1;
      if (newZoom > 18) newZoom = 18;

      mapController.move(mapController.center, newZoom);
      currentZoom.value = newZoom;

      debugPrint('🔍 Zoom in: ${newZoom.toStringAsFixed(1)}');
    } catch (e) {
      debugPrint('❌ ZOOM IN ERROR: $e');
    }
  }

  void zoomOut() {
    try {
      double newZoom = currentZoom.value - 1;
      if (newZoom < 1) newZoom = 1;

      mapController.move(mapController.center, newZoom);
      currentZoom.value = newZoom;

      debugPrint('🔍 Zoom out: ${newZoom.toStringAsFixed(1)}');
    } catch (e) {
      debugPrint('❌ ZOOM OUT ERROR: $e');
    }
  }

  void _fitMapToWaypoints() {
    if (waypointPositions.isEmpty) {
      debugPrint('⚠️  No waypoints to fit');
      return;
    }

    try {
      debugPrint('🗺️  Fitting map to ${waypointPositions.length} waypoints');

      double minLat = waypointPositions.first.latitude;
      double maxLat = waypointPositions.first.latitude;
      double minLng = waypointPositions.first.longitude;
      double maxLng = waypointPositions.first.longitude;

      for (var p in waypointPositions) {
        if (p.latitude < minLat) minLat = p.latitude;
        if (p.latitude > maxLat) maxLat = p.latitude;
        if (p.longitude < minLng) minLng = p.longitude;
        if (p.longitude > maxLng) maxLng = p.longitude;
      }

      LatLng center = LatLng(
        (minLat + maxLat) / 2,
        (minLng + maxLng) / 2,
      );

      mapController.move(center, 10.0);
      currentZoom.value = 10.0;

      debugPrint('✅ Map centered at: ${center.latitude}, ${center.longitude}');
    } catch (e, stackTrace) {
      debugPrint('❌ FIT MAP ERROR: $e');
      debugPrint('📜 Stack trace: $stackTrace');
    }
  }

  // ═══════════════════════════════════════════════════════════
  // NAVIGATION
  // ═══════════════════════════════════════════════════════════

  Future<void> navigateToDriveRoute() async {
    debugPrint('═══════════════════════════════════════════════════');
    debugPrint('🚀 NAVIGATE TO DRIVE ROUTE');
    debugPrint('📍 Waypoints: ${waypoints.length}');
    debugPrint('📏 Distance: ${distance.value}');
    debugPrint('🏷️  Route name: ${routeNameController.text}');

    try {
      List<Map<String, dynamic>> rw = [];
      for (int i = 0; i < waypoints.length; i++) {
        rw.add({
          'lat': waypointPositions[i].latitude,
          'lng': waypointPositions[i].longitude,
          'instruction': waypoints[i],
        });
        debugPrint('  [$i] ${waypoints[i]}');
      }

      Get.to(
            () => DriveRouteMap(),
        arguments: {
          'routeWaypoints': rw,
          'routeName': routeNameController.text,
          'totalDistance': distance.value,
          'routeGeometry': routeGeometry
              .map((p) => {'lat': p.latitude, 'lng': p.longitude})
              .toList(),
        },
      );

      debugPrint('✅ Navigation initiated');
    } catch (e, stackTrace) {
      debugPrint('❌ NAVIGATION ERROR: $e');
      debugPrint('📜 Stack trace: $stackTrace');

      Get.snackbar(
        'Error',
        'Failed to start navigation: $e',
        backgroundColor: Colors.red.withOpacity(0.9),
        colorText: Colors.white,
        snackPosition: SnackPosition.TOP,
      );
    }

    debugPrint('═══════════════════════════════════════════════════\n');
  }
}
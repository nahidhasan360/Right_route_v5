import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:geocoding/geocoding.dart';
import 'package:http/http.dart' as http;

import '../drive_route_map/drive_route_map.dart';

class ConfirmRouteController extends GetxController {
  final TextEditingController routeNameController = TextEditingController();

  final RxString distance = '0.0 miles'.obs;
  final RxBool isLoading = false.obs;
  final RxBool isAddPinMode = false.obs;
  final RxDouble currentZoom = 11.0.obs;

  MaplibreMapController? mapController;
  final RxBool isMapReady = false.obs;
  final RxBool locationPermissionGranted = false.obs;

  // ✅ Custom icons
  bool _isCustomIconLoaded = false;
  static const String _orangePinIcon = 'orange-pin';
  static const String _redPinIcon = 'red-pin';

  LatLng currentLocation = LatLng(43.5460, -96.7313);
  LatLng currentMapCenter = LatLng(43.5460, -96.7313);

  final List<Symbol> waypointSymbols = [];
  final List<LatLng> waypointPositions = [];

  final RxInt selectedPinIndex = (-1).obs;
  final RxInt selectedWaypointIndex = (-1).obs;
  final RxList<TextEditingController> waypointControllers = <TextEditingController>[].obs;
  final RxList<String> waypoints = <String>[].obs;

  // ✅ Double tap detection
  DateTime? _lastTapTime;
  int? _lastTappedIndex;

  @override
  void onInit() {
    super.onInit();
    routeNameController.text = 'Name Your Route';
    _initializeFromArguments();
    _requestLocationPermission();
  }

  @override
  void onClose() {
    mapController?.dispose();
    routeNameController.dispose();
    for (var c in waypointControllers) {
      c.dispose();
    }
    super.onClose();
  }

  void _initializeFromArguments() {
    final args = Get.arguments;

    waypoints.clear();
    waypointControllers.clear();
    waypointPositions.clear();

    if (args != null && args is Map) {
      final String? startLocation = args['startLocation'] as String?;
      final String? endLocation = args['endLocation'] as String?;
      final List<String>? routeSegments = args['routeSegments'] as List<String>?;
      final String? permitType = args['permitType'] as String?;

      if (startLocation != null && startLocation.isNotEmpty) {
        waypoints.add(startLocation);
        waypointControllers.add(TextEditingController(text: startLocation));
      } else {
        waypoints.add('Your current location');
        waypointControllers.add(TextEditingController(text: 'Your current location'));
      }

      if (routeSegments != null) {
        for (var segment in routeSegments) {
          if (segment.isNotEmpty) {
            waypoints.add(segment);
            waypointControllers.add(TextEditingController(text: segment));
          }
        }
      }

      if (endLocation != null && endLocation.isNotEmpty) {
        waypoints.add(endLocation);
        waypointControllers.add(TextEditingController(text: endLocation));
      }

      if (permitType != null && permitType.isNotEmpty) {
        routeNameController.text = permitType;
      }
    } else {
      // Default waypoints
      final defaults = ['Sioux Falls, SD', 'I-29 S', 'I-90 W', 'Rapid City, SD'];
      for (var wp in defaults) {
        waypoints.add(wp);
        waypointControllers.add(TextEditingController(text: wp));
      }
    }

    // Initialize positions
    for (int i = 0; i < waypoints.length; i++) {
      waypointPositions.add(currentLocation);
    }
  }

  Future<void> _requestLocationPermission() async {
    try {
      final status = await Permission.location.request();
      if (status.isGranted) {
        locationPermissionGranted.value = true;
        await _getCurrentLocation();
      } else {
        await _geocodeAllWaypoints();
      }
    } catch (e) {
      await _geocodeAllWaypoints();
    }
  }

  Future<void> _getCurrentLocation() async {
    try {
      bool enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        await _geocodeAllWaypoints();
        return;
      }

      Position pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      currentLocation = LatLng(pos.latitude, pos.longitude);
      currentMapCenter = currentLocation;

      if (waypoints.isNotEmpty && waypoints[0].toLowerCase().contains('current')) {
        String addr = await _getAddressFromCoordinates(pos.latitude, pos.longitude);
        waypoints[0] = addr;
        waypointControllers[0].text = addr;
        waypointPositions[0] = currentLocation;
      }

      await _geocodeAllWaypoints();
    } catch (e) {
      await _geocodeAllWaypoints();
    }
  }

  Future<String> _getAddressFromCoordinates(double lat, double lng) async {
    try {
      List<Placemark> places = await placemarkFromCoordinates(lat, lng);
      if (places.isNotEmpty) {
        Placemark p = places[0];
        List<String> parts = [];
        if (p.street != null && p.street!.isNotEmpty) parts.add(p.street!);
        if (p.locality != null && p.locality!.isNotEmpty) parts.add(p.locality!);
        if (p.administrativeArea != null && p.administrativeArea!.isNotEmpty) {
          parts.add(p.administrativeArea!);
        }
        if (parts.isNotEmpty) return parts.join(', ');
      }
      return '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';
    } catch (e) {
      return '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';
    }
  }

  Future<void> _geocodeAllWaypoints() async {
    isLoading.value = true;

    for (int i = 0; i < waypoints.length; i++) {
      try {
        LatLng? coords = await _geocodeAddress(waypoints[i]);
        if (coords != null) {
          if (i < waypointPositions.length) {
            waypointPositions[i] = coords;
          } else {
            waypointPositions.add(coords);
          }
        } else {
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
      } catch (e) {}
      await Future.delayed(const Duration(milliseconds: 150));
    }

    if (isMapReady.value) {
      await _updateMapElements();
    }
    isLoading.value = false;
  }

  Future<LatLng?> _geocodeAddress(String address) async {
    try {
      List<Location> locs = await locationFromAddress(address);
      if (locs.isNotEmpty) {
        return LatLng(locs[0].latitude, locs[0].longitude);
      }
    } catch (e) {}
    return null;
  }

  // ═══════════════════════════════════════════════════════════
  // ✅ MAP CALLBACKS
  // ═══════════════════════════════════════════════════════════

  void onMapCreated(MaplibreMapController c) {
    mapController = c;
    isMapReady.value = true;
    mapController!.onSymbolTapped.add(_onSymbolTapped);
  }

  Future<void> onStyleLoaded() async {
    if (mapController != null && !_isCustomIconLoaded) {
      await _loadPinIcons();
    }

    if (isMapReady.value && waypointPositions.isNotEmpty) {
      await _updateMapElements();
    }
  }

  void onCameraMove(CameraPosition pos) {
    currentMapCenter = pos.target;
    currentZoom.value = pos.zoom;
  }

  // ═══════════════════════════════════════════════════════════
  // ✅ LOAD CUSTOM PIN ICONS (MATCHING YOUR SVG)
  // ═══════════════════════════════════════════════════════════

  Future<void> _loadPinIcons() async {
    try {
      // Orange pin (normal)
      final Uint8List orangeBytes = await _createPinIconBytes(
        const Color(0xFFFF6B35),
        60, 75,
      );
      await mapController!.addImage(_orangePinIcon, orangeBytes);

      // Red pin (selected)
      final Uint8List redBytes = await _createPinIconBytes(
        Colors.red,
        72, 90,
      );
      await mapController!.addImage(_redPinIcon, redBytes);

      _isCustomIconLoaded = true;
      debugPrint('✅ Custom pin icons loaded');
    } catch (e) {
      debugPrint('❌ Icon load error: $e');
      _isCustomIconLoaded = false;
    }
  }

  Future<Uint8List> _createPinIconBytes(Color color, double w, double h) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final centerX = w / 2;
    final radius = w * 0.4;
    final top = 4.0;

    // Shadow
    final shadowPath = _pinPath(centerX + 2, top + 2, radius, h);
    canvas.drawPath(shadowPath, Paint()
      ..color = Colors.black26
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));

    // Main pin
    final pinPath = _pinPath(centerX, top, radius, h);
    canvas.drawPath(pinPath, Paint()..color = color);

    final picture = recorder.endRecording();
    final img = await picture.toImage(w.toInt(), h.toInt());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  Path _pinPath(double cx, double top, double r, double h) {
    return Path()
      ..addOval(Rect.fromCircle(center: Offset(cx, top + r), radius: r))
      ..moveTo(cx - r * 0.5, top + r + r * 0.4)
      ..lineTo(cx, h - 3)
      ..lineTo(cx + r * 0.5, top + r + r * 0.4)
      ..close();
  }

  // ═══════════════════════════════════════════════════════════
  // ✅ DOUBLE TAP TO SELECT PIN (TURNS RED)
  // ═══════════════════════════════════════════════════════════

  void _onSymbolTapped(Symbol symbol) {
    int? idx;
    for (int i = 0; i < waypointSymbols.length; i++) {
      if (waypointSymbols[i].id == symbol.id) {
        idx = i;
        break;
      }
    }
    if (idx == null) return;

    final now = DateTime.now();
    if (_lastTapTime != null &&
        _lastTappedIndex == idx &&
        now.difference(_lastTapTime!).inMilliseconds < 400) {
      // ✅ Double tap - select/deselect
      _togglePinSelection(idx);
      _lastTapTime = null;
      _lastTappedIndex = null;
    } else {
      _lastTapTime = now;
      _lastTappedIndex = idx;
    }
  }

  void _togglePinSelection(int idx) {
    if (selectedPinIndex.value == idx) {
      // Deselect
      selectedPinIndex.value = -1;
      selectedWaypointIndex.value = -1;
      Get.snackbar('Deselected', 'Pin ${idx + 1} deselected',
          backgroundColor: Colors.grey[700], colorText: Colors.white,
          duration: const Duration(seconds: 1));
    } else {
      // Select (turns RED)
      selectedPinIndex.value = idx;
      selectedWaypointIndex.value = idx;
      Get.snackbar('🔴 Pin ${idx + 1} Selected',
          'Tap "Remove Pin" button to delete',
          backgroundColor: Colors.red, colorText: Colors.white,
          duration: const Duration(seconds: 2));
    }
    _updateMapElements();
  }

  Future<void> onMapLongClick(LatLng point) async {
    int? idx = _findNearestPin(point);
    if (idx != null) {
      _togglePinSelection(idx);
    }
  }

  int? _findNearestPin(LatLng point) {
    for (int i = 0; i < waypointPositions.length; i++) {
      if ((waypointPositions[i].latitude - point.latitude).abs() < 0.01 &&
          (waypointPositions[i].longitude - point.longitude).abs() < 0.01) {
        return i;
      }
    }
    return null;
  }

  // ═══════════════════════════════════════════════════════════
  // ✅ ADD PIN (TAP ON MAP)
  // ═══════════════════════════════════════════════════════════

  void toggleAddPinMode() {
    isAddPinMode.value = !isAddPinMode.value;
    if (isAddPinMode.value) {
      selectedPinIndex.value = -1;
      selectedWaypointIndex.value = -1;
      _updateMapElements();
    }
    Get.snackbar(
      isAddPinMode.value ? '✅ Add Pin Mode ON' : '❌ Add Pin Mode OFF',
      isAddPinMode.value ? 'Tap anywhere on map to add pin' : 'Disabled',
      backgroundColor: isAddPinMode.value ? Colors.green : Colors.grey[700],
      colorText: Colors.white,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> addPinAtLocation(LatLng location) async {
    if (!isAddPinMode.value) return;

    // ✅ Disable mode first
    isAddPinMode.value = false;

    isLoading.value = true;

    String addr = await _getAddressFromCoordinates(location.latitude, location.longitude);
    String name = addr.isNotEmpty ? addr : 'Waypoint ${waypoints.length + 1}';

    waypoints.add(name);
    waypointControllers.add(TextEditingController(text: name));
    waypointPositions.add(location);

    await _updateMapElements();

    isLoading.value = false;

    Get.snackbar('✅ Pin Added', name,
        backgroundColor: const Color(0xFFFF6B35), colorText: Colors.white);
  }

  // ═══════════════════════════════════════════════════════════
  // ✅ REMOVE SELECTED PIN
  // ═══════════════════════════════════════════════════════════

  Future<void> removeSelectedPin() async {
    if (selectedPinIndex.value < 0) {
      Get.snackbar('⚠️ No Pin Selected',
          'Double-tap a pin to select it first',
          backgroundColor: Colors.orange, colorText: Colors.white);
      return;
    }

    if (waypoints.length <= 2) {
      Get.snackbar('⚠️ Cannot Remove',
          'Need at least 2 waypoints for a route',
          backgroundColor: Colors.orange, colorText: Colors.white);
      return;
    }

    int idx = selectedPinIndex.value;
    String deleted = waypoints[idx];

    waypoints.removeAt(idx);
    waypointControllers[idx].dispose();
    waypointControllers.removeAt(idx);
    waypointPositions.removeAt(idx);

    selectedPinIndex.value = -1;
    selectedWaypointIndex.value = -1;

    await _updateMapElements();

    Get.snackbar('✅ Pin Removed', deleted,
        backgroundColor: Colors.red, colorText: Colors.white);
  }

  // Alias
  Future<void> deleteSelectedPin() => removeSelectedPin();

  void selectWaypoint(int idx) {
    selectedWaypointIndex.value = idx;
    selectedPinIndex.value = idx;
    _updateMapElements();
  }

  Future<void> addWaypointAt(int idx) async {
    if (idx >= 0 && idx < waypoints.length) {
      LatLng newPos;
      if (idx < waypointPositions.length - 1) {
        newPos = LatLng(
          (waypointPositions[idx].latitude + waypointPositions[idx + 1].latitude) / 2,
          (waypointPositions[idx].longitude + waypointPositions[idx + 1].longitude) / 2,
        );
      } else {
        newPos = LatLng(
          waypointPositions[idx].latitude + 0.01,
          waypointPositions[idx].longitude + 0.01,
        );
      }

      String addr = await _getAddressFromCoordinates(newPos.latitude, newPos.longitude);

      waypoints.insert(idx + 1, addr);
      waypointControllers.insert(idx + 1, TextEditingController(text: addr));
      waypointPositions.insert(idx + 1, newPos);

      await _updateMapElements();
    }
  }

  void deleteSelectedWaypoint() {
    if (selectedWaypointIndex.value >= 0 &&
        selectedWaypointIndex.value < waypoints.length &&
        waypoints.length > 2) {
      int idx = selectedWaypointIndex.value;
      waypoints.removeAt(idx);
      waypointControllers[idx].dispose();
      waypointControllers.removeAt(idx);
      waypointPositions.removeAt(idx);
      selectedWaypointIndex.value = -1;
      selectedPinIndex.value = -1;
      _updateMapElements();
    }
  }

  void updateWaypoint(int idx, String val) {
    if (idx >= 0 && idx < waypoints.length) waypoints[idx] = val;
  }

  void updateRouteName(String val) => routeNameController.text = val;

  Future<void> updateRoute() async {
    isLoading.value = true;
    await _geocodeAllWaypoints();
    Get.snackbar('✅ Route Updated', 'Map refreshed',
        backgroundColor: Colors.green, colorText: Colors.white);
  }

  // ═══════════════════════════════════════════════════════════
  // ✅ MAP RENDERING (PRESERVE ICONS)
  // ═══════════════════════════════════════════════════════════

  Future<void> _updateMapElements() async {
    if (mapController == null || !isMapReady.value) return;

    try {
      // ✅ Clear only what we need to recreate
      for (var symbol in waypointSymbols) {
        try {
          await mapController!.removeSymbol(symbol);
        } catch (e) {}
      }
      waypointSymbols.clear();

      // ✅ Clear lines
      await mapController!.clearLines();

      // ✅ Re-add waypoint symbols
      for (int i = 0; i < waypointPositions.length; i++) {
        bool isSelected = (i == selectedPinIndex.value);

        try {
          final symbol = await mapController!.addSymbol(SymbolOptions(
            geometry: waypointPositions[i],
            iconImage: isSelected ? _redPinIcon : _orangePinIcon,
            iconSize: isSelected ? 1.1 : 0.9,
            iconAnchor: 'bottom',
            textField: '${i + 1}',
            textColor: '#FFFFFF',
            textSize: 11,
            textOffset: const Offset(0, -2.2),
            textHaloColor: '#000000',
            textHaloWidth: 1.5,
          ));

          waypointSymbols.add(symbol);
        } catch (e) {
          debugPrint('Add symbol error: $e');
        }
      }
 
      await _drawRoute();
    } catch (e) {
      debugPrint('Map update error: $e');
    }
  }

  Future<void> _drawRoute() async {
    if (waypointPositions.length < 2) {
      distance.value = '0.0 miles';
      return;
    }


    try {
      String coords = waypointPositions.map((p) => '${p.longitude},${p.latitude}').join(';');
      final res = await http.get(Uri.parse(
          'https://router.project-osrm.org/route/v1/driving/$coords?overview=full&geometries=geojson'
      )).timeout(const Duration(seconds: 12));

      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data['routes'] != null && data['routes'].isNotEmpty) {
          var route = data['routes'][0];
          double meters = (route['distance'] ?? 0).toDouble();
          distance.value = '${(meters * 0.000621371).toStringAsFixed(1)} miles';

          var coordsList = route['geometry']['coordinates'] as List;
          List<LatLng> routeLine = coordsList.map<LatLng>((c) => LatLng(c[1], c[0])).toList();

          await mapController!.addLine(LineOptions(
            geometry: routeLine,
            lineColor: '#FF6B35',
            lineWidth: 5.0,
            lineOpacity: 0.85,
          ));
          return;
        }
      }
    } catch (e) {}

    // Fallback straight line
    await mapController!.addLine(LineOptions(
      geometry: waypointPositions,
      lineColor: '#FF6B35',
      lineWidth: 4.0,
      lineOpacity: 0.7,
    ));

    double total = 0;
    for (int i = 0; i < waypointPositions.length - 1; i++) {
      total += Geolocator.distanceBetween(
        waypointPositions[i].latitude, waypointPositions[i].longitude,
        waypointPositions[i + 1].latitude, waypointPositions[i + 1].longitude,
      );
    }
    distance.value = '${(total * 0.000621371).toStringAsFixed(1)} miles';
  }

  void zoomIn() => mapController?.animateCamera(CameraUpdate.zoomIn());
  void zoomOut() => mapController?.animateCamera(CameraUpdate.zoomOut());

  Future<void> navigateToDriveRoute() async {
    Get.to(() => const DriveRouteMap(), arguments: {
      'routePoints': List<LatLng>.from(waypointPositions),
      'routeName': routeNameController.text,
    });
  }
}
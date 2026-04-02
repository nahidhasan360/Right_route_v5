import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:geocoding/geocoding.dart';
import 'dart:math' as math;
import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:right_routes/core/routes/all_routes.dart';
import 'package:right_routes/global_widgets/custom_navbar.dart';
import 'dart:ui' as ui;
import 'package:http/http.dart' as http;

import 'package:right_routes/utils/colors.dart';

class DriveRouteMap extends StatefulWidget {
  const DriveRouteMap({super.key});

  @override
  State<DriveRouteMap> createState() => _DriveRouteMapState();
}

class _DriveRouteMapState extends State<DriveRouteMap>
    with SingleTickerProviderStateMixin {
  MaplibreMapController? _mapController;

  double _vehicleLat = 23.8103;
  double _vehicleLng = 90.4125;
  double _vehicleBearing = 0.0;
  double _targetBearing = 0.0;

  double? _previousLat;
  double? _previousLng;

  Symbol? _vehicleSymbol;
  Line? _routeLine;
  List<Symbol> _waypointSymbols = [];

  bool _isTracking = true;
  bool _isAddPinMode = false;
  int _selectedPinIndex = -1;
  bool _iconsLoaded = false;

  // GPS navigation state
  bool _hasRealGPS = false;
  double _metersSinceLastRedraw = 0;
  static const double _redrawEveryMeters = 150;

  // Double tap detection
  DateTime? _lastTapTime;
  int? _lastTappedIndex;

  FlutterTts _flutterTts = FlutterTts();

  late AnimationController _rotationController;

  // ✅ Waypoint data from previous screen
  List<LatLng> _waypointPositions = [];
  List<String> _waypointNames = [];
  String _routeName = 'My Route';
  String _distance = '0.0 miles';

  // Icon names
  static const String _orangePinIcon = 'orange-pin';
  static const String _redPinIcon = 'red-pin';

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      duration: Duration(milliseconds: 500),
      vsync: this,
    );
    _initFromArguments();
    _initTTS();
    _requestPermission();
  }

  void _initFromArguments() {
    final args = Get.arguments;
    if (args != null && args is Map) {
      if (args['routePoints'] != null) {
        _waypointPositions = List<LatLng>.from(args['routePoints']);
      }
      if (args['routeName'] != null) {
        _routeName = args['routeName'];
      }
    }

    // Initialize waypoint names
    for (int i = 0; i < _waypointPositions.length; i++) {
      _waypointNames.add('Waypoint ${i + 1}');
    }

    // ✅ Vehicle always starts at current GPS location, NOT at first waypoint
    // _vehicleLat / _vehicleLng stay as default (Dhaka) until GPS kicks in
    // _getCurrentLocation() will update it immediately after map loads
  }

  Future<void> _initTTS() async {
    await _flutterTts.setLanguage("en-US");
    await _flutterTts.setSpeechRate(0.5);
    await _flutterTts.setVolume(1.0);
    await _flutterTts.setPitch(1.0);
  }

  Future<void> _speak(String text) async {
    await _flutterTts.speak(text);
  }

  double _calculateBearing(double lat1, double lon1, double lat2, double lon2) {
    final dLon = (lon2 - lon1) * math.pi / 180;
    final y = math.sin(dLon) * math.cos(lat2 * math.pi / 180);
    final x = math.cos(lat1 * math.pi / 180) * math.sin(lat2 * math.pi / 180) -
        math.sin(lat1 * math.pi / 180) * math.cos(lat2 * math.pi / 180) * math.cos(dLon);
    final bearing = math.atan2(y, x) * 180 / math.pi;
    return (bearing + 360) % 360;
  }

  void _updateBearing(double newBearing) {
    double diff = newBearing - _vehicleBearing;
    if (diff > 180) diff -= 360;
    else if (diff < -180) diff += 360;
    _targetBearing = _vehicleBearing + diff;
    _rotationController.forward(from: 0);
    setState(() => _vehicleBearing = _targetBearing);
  }

  // ✅ Load Truck Image
  Future<Uint8List> _loadCarImage() async {
    final ByteData data = await rootBundle.load('assets/images/truck_icon.png');
    final Uint8List bytes = data.buffer.asUint8List();

    final ui.Codec codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 200,
      targetHeight: 300,
    );

    final ui.FrameInfo frameInfo = await codec.getNextFrame();
    final ui.Image resizedImage = frameInfo.image;

    final ByteData? resizedData = await resizedImage.toByteData(
      format: ui.ImageByteFormat.png,
    );
    return resizedData!.buffer.asUint8List();
  }

  // ✅ Create custom pin icon (matching SVG style)
  Future<Uint8List> _createPinIcon(Color color, double w, double h) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final cx = w / 2;
    final r = w * 0.4;
    final top = 4.0;

    // Shadow
    Path shadowPath = Path()
      ..addOval(Rect.fromCircle(center: Offset(cx + 2, top + r + 2), radius: r))
      ..moveTo(cx + 2 - r * 0.5, top + r + r * 0.4 + 2)
      ..lineTo(cx + 2, h - 3 + 2)
      ..lineTo(cx + 2 + r * 0.5, top + r + r * 0.4 + 2)
      ..close();
    canvas.drawPath(shadowPath, Paint()
      ..color = Colors.black26
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));

    // Pin
    Path pinPath = Path()
      ..addOval(Rect.fromCircle(center: Offset(cx, top + r), radius: r))
      ..moveTo(cx - r * 0.5, top + r + r * 0.4)
      ..lineTo(cx, h - 3)
      ..lineTo(cx + r * 0.5, top + r + r * 0.4)
      ..close();
    canvas.drawPath(pinPath, Paint()..color = color);

    final img = await recorder.endRecording().toImage(w.toInt(), h.toInt());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  Future<void> _requestPermission() async {
    final status = await Permission.location.request();
    if (status.isGranted) {
      _getCurrentLocation();
      _startTracking();
    } else {
      Get.snackbar(
        'Permission Required',
        'Please enable location permission',
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    }
  }

  Future<void> _getCurrentLocation() async {
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      double initialBearing = position.heading >= 0 ? position.heading : 0;
      setState(() {
        _vehicleLat = position.latitude;
        _vehicleLng = position.longitude;
        _vehicleBearing = initialBearing;
        _targetBearing = initialBearing;
        _previousLat = position.latitude;
        _previousLng = position.longitude;
        _hasRealGPS = true; // real GPS fix obtained
      });

      // Redraw route: now currentGPS → permitStart → ... → permitEnd
      await _drawRoute();

      // Fit camera to show the full route
      await _fitCameraToFullRoute();

      _speak('Navigation started');
    } catch (e) {
      debugPrint('Location error: $e');
    }
  }

  /// Fit camera to show current GPS + all permit waypoints.
  Future<void> _fitCameraToFullRoute() async {
    if (_mapController == null) return;
    final allPoints = [
      if (_hasRealGPS) LatLng(_vehicleLat, _vehicleLng),
      ..._waypointPositions,
    ];
    if (allPoints.isEmpty) return;
    if (allPoints.length == 1) {
      _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(allPoints[0], 14.0),
        duration: Duration(milliseconds: 800),
      );
      return;
    }
    double minLat = allPoints.map((p) => p.latitude).reduce((a, b) => a < b ? a : b);
    double maxLat = allPoints.map((p) => p.latitude).reduce((a, b) => a > b ? a : b);
    double minLng = allPoints.map((p) => p.longitude).reduce((a, b) => a < b ? a : b);
    double maxLng = allPoints.map((p) => p.longitude).reduce((a, b) => a > b ? a : b);
    double latPad = ((maxLat - minLat) * 0.12).clamp(0.005, 5.0);
    double lngPad = ((maxLng - minLng) * 0.12).clamp(0.005, 5.0);
    _mapController!.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(minLat - latPad, minLng - lngPad),
          northeast: LatLng(maxLat + latPad, maxLng + lngPad),
        ),
        left: 50, top: 80, right: 50, bottom: 80,
      ),
    );
  }

  void _startTracking() {
    Geolocator.getPositionStream(
      locationSettings: LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 2,
      ),
    ).listen((position) {
      // ── Bearing calculation ──────────────────────────────────
      double newBearing = _vehicleBearing;
      if (position.heading >= 0) {
        newBearing = position.heading;
      } else if (_previousLat != null && _previousLng != null) {
        double moveDist = Geolocator.distanceBetween(
          _previousLat!, _previousLng!,
          position.latitude, position.longitude,
        );
        if (moveDist > 3) {
          newBearing = _calculateBearing(
            _previousLat!, _previousLng!,
            position.latitude, position.longitude,
          );
        }
      }
      _updateBearing(newBearing);

      // ── Accumulate distance for route redraw ─────────────────
      if (_previousLat != null && _previousLng != null) {
        _metersSinceLastRedraw += Geolocator.distanceBetween(
          _previousLat!, _previousLng!,
          position.latitude, position.longitude,
        );
      }

      setState(() {
        _vehicleLat = position.latitude;
        _vehicleLng = position.longitude;
        _previousLat = position.latitude;
        _previousLng = position.longitude;
        _hasRealGPS = true;
      });
      _updateVehicleMarker();

      // ── TTS: approaching waypoint ────────────────────────────
      for (int i = 0; i < _waypointPositions.length; i++) {
        double dist = Geolocator.distanceBetween(
          _vehicleLat, _vehicleLng,
          _waypointPositions[i].latitude, _waypointPositions[i].longitude,
        );
        if (dist < 50) {
          _speak('Approaching waypoint ${i + 1}');
          break;
        }
      }

      // ── Smooth camera follow ─────────────────────────────────
      if (_isTracking && _mapController != null) {
        _mapController!.animateCamera(
          CameraUpdate.newLatLng(LatLng(_vehicleLat, _vehicleLng)),
          duration: Duration(milliseconds: 400),
        );
      }

      // ── Redraw route from new position every 150 m ───────────
      if (_metersSinceLastRedraw >= _redrawEveryMeters) {
        _metersSinceLastRedraw = 0;
        _drawRoute(); // async fire-and-forget
      }
    });
  }

  void _updateVehicleMarker() async {
    if (_mapController == null) return;

    if (_vehicleSymbol != null) {
      try {
        await _mapController!.updateSymbol(
          _vehicleSymbol!,
          SymbolOptions(
            geometry: LatLng(_vehicleLat, _vehicleLng),
            iconRotate: _vehicleBearing,
          ),
        );
      } catch (e) {
        // ✅ If update fails, recreate vehicle symbol
        debugPrint('Vehicle update failed, recreating: $e');
        _vehicleSymbol = null;
        await _ensureVehicleSymbol();
      }
    } else {
      // ✅ No vehicle symbol, create one
      await _ensureVehicleSymbol();
    }
  }

  void _recenter() {
    setState(() => _isTracking = true);
    _mapController?.animateCamera(
      CameraUpdate.newLatLngZoom(LatLng(_vehicleLat, _vehicleLng), 17.0),
      duration: Duration(milliseconds: 1000),
    );
    Get.snackbar(
      'Tracking ON',
      'Map centered to your location',
      backgroundColor: Colors.green,
      colorText: Colors.white,
      duration: Duration(seconds: 2),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // ✅ DOUBLE TAP TO SELECT PIN
  // ═══════════════════════════════════════════════════════════

  void _onSymbolTapped(Symbol symbol) {
    // Skip vehicle symbol
    if (_vehicleSymbol != null && symbol.id == _vehicleSymbol!.id) return;

    int? idx;
    for (int i = 0; i < _waypointSymbols.length; i++) {
      if (_waypointSymbols[i].id == symbol.id) {
        idx = i;
        break;
      }
    }
    if (idx == null) return;

    final now = DateTime.now();
    if (_lastTapTime != null && _lastTappedIndex == idx &&
        now.difference(_lastTapTime!).inMilliseconds < 400) {
      // ✅ Double tap detected
      _togglePinSelection(idx);
      _lastTapTime = null;
      _lastTappedIndex = null;
    } else {
      _lastTapTime = now;
      _lastTappedIndex = idx;
    }
  }

  void _togglePinSelection(int idx) {
    if (_selectedPinIndex == idx) {
      // Deselect
      setState(() => _selectedPinIndex = -1);
      Get.snackbar('Deselected', 'Pin deselected',
          backgroundColor: Colors.grey[700], colorText: Colors.white,
          duration: Duration(seconds: 1));
    } else {
      // Select
      setState(() => _selectedPinIndex = idx);
      Get.snackbar('🔴 Pin ${idx + 1} Selected', 'Tap "Remove" to delete',
          backgroundColor: Colors.red, colorText: Colors.white,
          duration: Duration(seconds: 2));
    }
    // ✅ Update only waypoint symbols, vehicle preserved
    _updateWaypointSymbols();
  }

  // ═══════════════════════════════════════════════════════════
  // ✅ ADD PIN MODE
  // ═══════════════════════════════════════════════════════════

  void _toggleAddPinMode() {
    setState(() {
      _isAddPinMode = !_isAddPinMode;
      if (_isAddPinMode) {
        _selectedPinIndex = -1;
        _updateWaypointSymbols();
      }
    });
    Get.snackbar(
      _isAddPinMode ? '✅ Add Pin Mode ON' : '❌ Add Pin Mode OFF',
      _isAddPinMode ? 'Tap on map to add waypoint' : 'Disabled',
      backgroundColor: _isAddPinMode ? Colors.green : Colors.grey[700],
      colorText: Colors.white,
      duration: Duration(seconds: 2),
    );
  }

  Future<void> _onMapClick(LatLng point) async {
    if (!_isAddPinMode) return;

    // ✅ Disable add mode first
    setState(() => _isAddPinMode = false);

    String name = await _getAddress(point.latitude, point.longitude);
    if (name.isEmpty) name = 'Waypoint ${_waypointPositions.length + 1}';

    // ✅ Add new waypoint
    _waypointPositions.add(point);
    _waypointNames.add(name);

    // ✅ Update in correct order: route first, then symbols
    await _drawRoute();
    await _updateWaypointSymbols();

    setState(() {}); // Refresh UI

    Get.snackbar('✅ Pin Added', name,
        backgroundColor: AppColors.orange, colorText: Colors.white);
  }

  Future<String> _getAddress(double lat, double lng) async {
    try {
      final places = await placemarkFromCoordinates(lat, lng);
      if (places.isNotEmpty) {
        final p = places[0];
        List<String> parts = [];
        if (p.street?.isNotEmpty == true) parts.add(p.street!);
        if (p.locality?.isNotEmpty == true) parts.add(p.locality!);
        if (p.administrativeArea?.isNotEmpty == true) parts.add(p.administrativeArea!);
        return parts.join(', ');
      }
    } catch (e) {}
    return '';
  }

  // ═══════════════════════════════════════════════════════════
  // ✅ REMOVE SELECTED PIN
  // ═══════════════════════════════════════════════════════════

  Future<void> _removeSelectedPin() async {
    if (_selectedPinIndex < 0) {
      Get.snackbar('⚠️ No Pin Selected', 'Double-tap a pin first',
          backgroundColor: Colors.orange, colorText: Colors.white);
      return;
    }

    if (_waypointPositions.length <= 2) {
      Get.snackbar('⚠️ Cannot Remove', 'Need at least 2 waypoints',
          backgroundColor: Colors.orange, colorText: Colors.white);
      return;
    }

    String name = _waypointNames[_selectedPinIndex];
    int indexToRemove = _selectedPinIndex;

    // ✅ Reset selection first
    setState(() => _selectedPinIndex = -1);

    // ✅ Remove waypoint data
    _waypointPositions.removeAt(indexToRemove);
    _waypointNames.removeAt(indexToRemove);

    // ✅ Update in correct order
    await _drawRoute();
    await _updateWaypointSymbols();

    setState(() {}); // Refresh UI

    Get.snackbar('✅ Pin Removed', name,
        backgroundColor: Colors.red, colorText: Colors.white);
  }

  // ═══════════════════════════════════════════════════════════
  // ✅ UPDATE WAYPOINT SYMBOLS (PRESERVE VEHICLE)
  // ═══════════════════════════════════════════════════════════

  Future<void> _updateWaypointSymbols() async {
    if (_mapController == null || !_iconsLoaded) return;

    // ✅ Only remove waypoint symbols, NOT vehicle
    for (var symbol in _waypointSymbols) {
      try {
        await _mapController!.removeSymbol(symbol);
      } catch (e) {
        debugPrint('Remove symbol error: $e');
      }
    }
    _waypointSymbols.clear();

    // Add updated waypoint symbols
    for (int i = 0; i < _waypointPositions.length; i++) {
      bool isSelected = (i == _selectedPinIndex);

      try {
        final symbol = await _mapController!.addSymbol(SymbolOptions(
          geometry: _waypointPositions[i],
          iconImage: isSelected ? _redPinIcon : _orangePinIcon,
          iconSize: isSelected ? 1.1 : 0.9,
          iconAnchor: 'bottom',
          textField: '${i + 1}',
          textColor: '#FFFFFF',
          textSize: 11,
          textOffset: Offset(0, -2.2),
          textHaloColor: '#000000',
          textHaloWidth: 1.5,
        ));
        _waypointSymbols.add(symbol);
      } catch (e) {
        debugPrint('Add symbol error: $e');
      }
    }

    // ✅ Re-add vehicle symbol if it was lost
    await _ensureVehicleSymbol();
  }

  // ✅ Ensure vehicle symbol exists — strictly only ONE at all times
  Future<void> _ensureVehicleSymbol() async {
    if (_mapController == null) return;
    // If already exists, do nothing — prevents duplicate
    if (_vehicleSymbol != null) return;

    try {
      _vehicleSymbol = await _mapController!.addSymbol(
        SymbolOptions(
          geometry: LatLng(_vehicleLat, _vehicleLng),
          iconImage: 'car-icon',
          iconSize: 0.6,
          iconRotate: _vehicleBearing,
          iconAnchor: 'center',
        ),
      );
    } catch (e) {
      debugPrint('Vehicle symbol error: $e');
    }
  }

  // ═══════════════════════════════════════════════════════════
  // DRAW ROUTE: currentGPS → permitStart → ... → permitEnd
  // ═══════════════════════════════════════════════════════════

  Future<void> _drawRoute() async {
    if (_mapController == null) return;

    // Full point list: prepend current GPS position when we have a real fix
    final List<LatLng> allPoints = [
      if (_hasRealGPS) LatLng(_vehicleLat, _vehicleLng),
      ..._waypointPositions,
    ];

    if (allPoints.length < 2) {
      setState(() => _distance = '0.0 miles');
      return;
    }

    // Remove old route line (preserve waypoint symbols)
    if (_routeLine != null) {
      try {
        await _mapController!.removeLine(_routeLine!);
      } catch (e) {
        debugPrint('Remove line error: $e');
      }
      _routeLine = null;
    }

    try {
      // Build OSRM coordinate string using ALL points (GPS + permit waypoints)
      final coords = allPoints.map((p) => '${p.longitude},${p.latitude}').join(';');
      final res = await http.get(
        Uri.parse('https://router.project-osrm.org/route/v1/driving/$coords?overview=full&geometries=geojson'),
      ).timeout(Duration(seconds: 15));

      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data['routes']?.isNotEmpty == true) {
          final route = data['routes'][0];
          final meters = (route['distance'] ?? 0).toDouble();
          setState(() {
            _distance = '${(meters * 0.000621371).toStringAsFixed(1)} miles';
          });

          final coordsList = route['geometry']['coordinates'] as List;
          final line = coordsList.map<LatLng>((c) => LatLng(c[1], c[0])).toList();

          _routeLine = await _mapController!.addLine(LineOptions(
            geometry: line,
            lineColor: '#FF6B35',
            lineWidth: 6.0,
            lineOpacity: 0.9,
          ));
          debugPrint('Route drawn: ${allPoints.length} pts, $_distance');
          return;
        }
      }
    } catch (e) {
      debugPrint('OSRM error: $e');
    }

    // Fallback: straight-line through all points
    debugPrint('Route fallback to straight line');
    try {
      _routeLine = await _mapController!.addLine(LineOptions(
        geometry: allPoints,
        lineColor: '#FF6B35',
        lineWidth: 5.0,
        lineOpacity: 0.8,
      ));
    } catch (e) {
      debugPrint('Fallback line error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // ═══════════════════════════════════════════════════════════
          // MAP
          // ═══════════════════════════════════════════════════════════
          MaplibreMap(
            // ✅ MapTiler - High quality
            styleString: 'https://api.maptiler.com/maps/streets-v2/style.json?key=dHNKoVs9jL46w6oUpFt3',
            initialCameraPosition: CameraPosition(
              target: _waypointPositions.isNotEmpty
                  ? _waypointPositions[0]
                  : LatLng(_vehicleLat, _vehicleLng),
              zoom: 12.0,
            ),
            onMapCreated: (controller) async {
              _mapController = controller;
              _mapController!.onSymbolTapped.add(_onSymbolTapped);
            },
            onStyleLoadedCallback: () async {
              // ✅ Load custom pin icons
              final orangePin = await _createPinIcon(Color(0xFFFF6B35), 60, 75);
              await _mapController?.addImage(_orangePinIcon, orangePin);

              final redPin = await _createPinIcon(Colors.red, 72, 90);
              await _mapController?.addImage(_redPinIcon, redPin);

              _iconsLoaded = true;

              // Load truck icon
              final carImage = await _loadCarImage();
              await _mapController?.addImage('car-icon', carImage);

              // Draw route
              await _drawRoute();

              // Add waypoint symbols (this will NOT add vehicle — _vehicleSymbol is null here)
              await _updateWaypointSymbols();

              // ✅ Add ONE vehicle symbol at current GPS position
              // Note: _vehicleLat/_vehicleLng will have been updated by _getCurrentLocation()
              // if it resolved before style loaded. Otherwise it updates via _updateVehicleMarker().
              if (_vehicleSymbol == null) {
                _vehicleSymbol = await _mapController?.addSymbol(
                  SymbolOptions(
                    geometry: LatLng(_vehicleLat, _vehicleLng),
                    iconImage: 'car-icon',
                    iconSize: 0.6,
                    iconRotate: _vehicleBearing,
                    iconAnchor: 'center',
                  ),
                );
              }
            },
            onMapClick: (_, latLng) => _onMapClick(latLng),
            myLocationEnabled: false,
            myLocationTrackingMode: MyLocationTrackingMode.none,
            compassEnabled: false,
            rotateGesturesEnabled: true,
            scrollGesturesEnabled: true,
            tiltGesturesEnabled: true,
            zoomGesturesEnabled: true,
          ),

          // ═══════════════════════════════════════════════════════════
          // ✅ TRACKING INDICATOR (TOP RIGHT) - SAME AS YOUR DESIGN
          // ═══════════════════════════════════════════════════════════
          if (_isTracking)
            Positioned(
              top: 50,
              right: 16,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 12.w),
                decoration: BoxDecoration(
                  color: Color(0xFF4CAF50),
                  borderRadius: BorderRadius.circular(5.r),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 8,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.gps_fixed, color: Colors.white, size: 20.sp),
                    SizedBox(width: 7.w),
                    Text(
                      'Tracking',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontFamily: 'Lato',
                        fontWeight: FontWeight.w800,
                        height: 2,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // ═══════════════════════════════════════════════════════════
          // ✅ ADD PIN MODE INDICATOR (TOP LEFT)
          // ═══════════════════════════════════════════════════════════
          if (_isAddPinMode)
            Positioned(
              top: 50,
              left: 16,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
                decoration: BoxDecoration(
                  color: Colors.green,
                  borderRadius: BorderRadius.circular(5.r),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 8,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.touch_app, color: Colors.white, size: 18),
                    SizedBox(width: 6.w),
                    Text(
                      'Tap to add pin',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontFamily: 'Lato',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // ═══════════════════════════════════════════════════════════
          // ✅ DISTANCE & ROUTE NAME (TOP CENTER)
          // ═══════════════════════════════════════════════════════════
          Positioned(
            top: 95,
            left: 16,
            right: 16,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      _routeName,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontFamily: 'Lato',
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.orange,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _distance,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontFamily: 'Lato',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ═══════════════════════════════════════════════════════════
          // ✅ BOTTOM BUTTONS - SAME DESIGN AS YOUR FILE
          // ═══════════════════════════════════════════════════════════
          Positioned(
            bottom: 28,
            left: 12,
            right: 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _btn('Back', () => Get.back()),
                _btn(
                  _isAddPinMode ? 'Cancel' : 'Add Pin',
                  _toggleAddPinMode,
                  color: _isAddPinMode ? Colors.grey : Colors.green,
                ),
                _btn(
                  'Remove',
                  _removeSelectedPin,
                  color: _selectedPinIndex >= 0 ? Colors.red : AppColors.orange,
                ),
                _btn('Recenter', _recenter),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: CustomNavbar(),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // ✅ BUTTON WIDGET - SAME STYLE AS YOUR DESIGN
  // ═══════════════════════════════════════════════════════════
  Widget _btn(String text, VoidCallback onTap, {Color? color}) {
    return Flexible(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 25,
          margin: EdgeInsets.symmetric(horizontal: 4),
          padding: EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: color ?? AppColors.orange,
            borderRadius: BorderRadius.circular(5.r),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontFamily: 'Lato',
                  fontWeight: FontWeight.w800,
                ),
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _rotationController.dispose();
    _flutterTts.stop();
    super.dispose();
  }
}
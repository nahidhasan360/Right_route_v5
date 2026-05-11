import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'dart:math' as math;
import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:right_routes/global_widgets/custom_navbar.dart';
import 'dart:ui' as ui;
import 'package:http/http.dart' as http;

import 'package:right_routes/utils/colors.dart'; // AppColors

class DriveRouteMap extends StatefulWidget {
  const DriveRouteMap({super.key});

  @override
  State<DriveRouteMap> createState() => _DriveRouteMapState();
}

class _DriveRouteMapState extends State<DriveRouteMap> with SingleTickerProviderStateMixin {
  MaplibreMapController? _mapController;

  double _vehicleLat = 23.8103;
  double _vehicleLng = 90.4125;
  double _vehicleBearing = 0.0;
  double _targetBearing = 0.0;

  double? _previousLat;
  double? _previousLng;

  Symbol? _vehicleSymbol;
  Line? _routeLine;

  bool _isTracking = true;

  // GPS navigation state
  bool _hasRealGPS = false;
  double _metersSinceLastRedraw = 0;
  static const double _redrawEveryMeters = 150;

  FlutterTts _flutterTts = FlutterTts();
  late AnimationController _rotationController;

  // ✅ Waypoint data from previous screen
  List<LatLng> _waypointPositions = [];
  String _distance = '0.0 miles';

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      duration: const Duration(milliseconds: 500),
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
    }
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
      targetWidth: 150, // Slightly smaller for 3D view
    );

    final ui.FrameInfo frameInfo = await codec.getNextFrame();
    final ui.Image resizedImage = frameInfo.image;

    final ByteData? resizedData = await resizedImage.toByteData(
      format: ui.ImageByteFormat.png,
    );
    return resizedData!.buffer.asUint8List();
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
        _hasRealGPS = true;
      });

      await _drawRoute();
      _recenter(); // Focus on truck in 3D
      _speak('Navigation started');
    } catch (e) {
      debugPrint('Location error: $e');
    }
  }

  void _startTracking() {
    Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 2,
      ),
    ).listen((position) {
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

      // ── Smooth 3D camera follow ──────────────────────────────
      if (_isTracking && _mapController != null) {
        _mapController!.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(
              target: LatLng(_vehicleLat, _vehicleLng),
              zoom: 17.5,
              tilt: 60.0, // 3D Perspective like screenshot
              bearing: _vehicleBearing,
            ),
          ),
          duration: const Duration(milliseconds: 1000),
        );
      }

      if (_metersSinceLastRedraw >= _redrawEveryMeters) {
        _metersSinceLastRedraw = 0;
        _drawRoute();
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
        _vehicleSymbol = null;
        await _ensureVehicleSymbol();
      }
    } else {
      await _ensureVehicleSymbol();
    }
  }

  Future<void> _ensureVehicleSymbol() async {
    if (_mapController == null || _vehicleSymbol != null) return;
    try {
      _vehicleSymbol = await _mapController!.addSymbol(
        SymbolOptions(
          geometry: LatLng(_vehicleLat, _vehicleLng),
          iconImage: 'car-icon',
          iconSize: 0.8,
          iconRotate: _vehicleBearing,
          iconAnchor: 'center',
        ),
      );
    } catch (e) {
      debugPrint('Vehicle symbol error: $e');
    }
  }

  void _recenter() {
    setState(() => _isTracking = true);
    if (_mapController != null) {
      _mapController!.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: LatLng(_vehicleLat, _vehicleLng),
            zoom: 17.5,
            tilt: 60.0, // 3D Perspective
            bearing: _vehicleBearing,
          ),
        ),
        duration: const Duration(milliseconds: 1000),
      );
    }
  }

  Future<void> _drawRoute() async {
    if (_mapController == null) return;

    final List<LatLng> allPoints = [
      if (_hasRealGPS) LatLng(_vehicleLat, _vehicleLng),
      ..._waypointPositions,
    ];

    if (allPoints.length < 2) return;

    if (_routeLine != null) {
      try { await _mapController!.removeLine(_routeLine!); } catch (e) {}
      _routeLine = null;
    }

    try {
      final coords = allPoints.map((p) => '${p.longitude},${p.latitude}').join(';');
      final res = await http.get(
        Uri.parse('https://router.project-osrm.org/route/v1/driving/$coords?overview=full&geometries=geojson'),
      ).timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data['routes']?.isNotEmpty == true) {
          final route = data['routes'][0];
          final coordsList = route['geometry']['coordinates'] as List;
          final line = coordsList.map<LatLng>((c) => LatLng(c[1], c[0])).toList();

          _routeLine = await _mapController!.addLine(LineOptions(
            geometry: line,
            lineColor: '#F28546', // Matching orange route color
            lineWidth: 8.0,
            lineOpacity: 0.9,
          ));
          return;
        }
      }
    } catch (e) {
      debugPrint('OSRM error: $e');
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
          // 🔴 MaplibreMap-কে Listener দিয়ে Wrap করা হলো টাচ ডিটেক্ট করার জন্য
          Listener(
            onPointerDown: (_) {
              // ইউজার ম্যাপে টাচ করলে ট্র্যাকিং অফ হয়ে যাবে
              if (_isTracking) setState(() => _isTracking = false);
            },
            child: MaplibreMap(
              styleString: 'https://api.maptiler.com/maps/streets-v2/style.json?key=dHNKoVs9jL46w6oUpFt3',
              initialCameraPosition: CameraPosition(
                target: LatLng(_vehicleLat, _vehicleLng),
                zoom: 17.5,
                tilt: 60.0, // 3D Perspective like screenshot
              ),
              onMapCreated: (controller) async {
                _mapController = controller;
              },
              onStyleLoadedCallback: () async {
                final carImage = await _loadCarImage();
                await _mapController?.addImage('car-icon', carImage);

                await _drawRoute();
                await _ensureVehicleSymbol();
              },
              // ❌ onCameraMoveStarted রিমুভ করা হয়েছে কারণ Listener টাচ ডিটেক্ট করছে
              myLocationEnabled: false,
              compassEnabled: false,
              rotateGesturesEnabled: true,
              scrollGesturesEnabled: true,
              tiltGesturesEnabled: true,
              zoomGesturesEnabled: true,
            ),
          ),

          // ═══════════════════════════════════════════════════════════
          // ✅ BOTTOM BUTTONS - SAME DESIGN AS SCREENSHOT
          // ═══════════════════════════════════════════════════════════
          Positioned(
            bottom: 25,
            left: 12,
            right: 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _btn('Back', () => Get.back()),
                _btn('Offline Map', () {}), // Empty button as seen in screenshot
                _btn('Recenter', _recenter),
                _btn('Cancel', () => Get.back()), // Cancel navigation
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: const CustomNavbar(),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // ✅ BUTTON WIDGET - Orange styling matching screenshot
  // ═══════════════════════════════════════════════════════════
  Widget _btn(String text, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 36, // Slim button
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFF28546), // Exact orange from image
            borderRadius: BorderRadius.circular(6.r),
          ),
          child: Center(
            child: Text(
              text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontFamily: 'Lato',
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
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
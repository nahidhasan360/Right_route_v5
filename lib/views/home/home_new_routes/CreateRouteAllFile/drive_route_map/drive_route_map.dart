import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:right_routes/core/routes/all_routes.dart';
import 'package:right_routes/global_widgets/custom_navbar.dart';
import 'dart:ui' as ui;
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
  List<Symbol> _poiSymbols = [];

  bool _isTracking = false; // ✅ Start with tracking OFF so route stays visible

  FlutterTts _flutterTts = FlutterTts();

  late AnimationController _rotationController;
  late Animation<double> _rotationAnimation;

  // ✅ DEFAULT WAYPOINTS (will be replaced if data received)
  List<Map<String, dynamic>> _routeWaypoints = [
    {'lat': 23.8103, 'lng': 90.4125, 'instruction': 'Starting point'},
    {'lat': 23.8150, 'lng': 90.4180, 'instruction': 'Continue straight'},
    {'lat': 23.8200, 'lng': 90.4250, 'instruction': 'Destination reached'},
  ];

  // ✅ Route metadata
  String _routeName = 'Default Route';
  String _totalDistance = '0.0 miles';

  final List<Map<String, dynamic>> _pointsOfInterest = [
    {
      'name': 'Gas Station',
      'lat': 23.8110,
      'lng': 90.4130,
      'color': Colors.red,
    },
    {'name': 'Rest Area', 'lat': 23.8135, 'lng': 90.4165, 'color': Colors.blue},
    {
      'name': 'Truck Stop',
      'lat': 23.8160,
      'lng': 90.4195,
      'color': Colors.orange,
    },
    {
      'name': 'Restaurant',
      'lat': 23.8175,
      'lng': 90.4210,
      'color': Colors.green,
    },
    {
      'name': 'Weighing Station',
      'lat': 23.8190,
      'lng': 90.4235,
      'color': Colors.purple,
    },
    {
      'name': 'Port of Entry',
      'lat': 23.8195,
      'lng': 90.4245,
      'color': Colors.teal,
    },
  ];

  @override
  void initState() {
    super.initState();

    // ✅ RECEIVE ROUTE DATA FIRST
    _receiveRouteData();

    _rotationController = AnimationController(
      duration: Duration(milliseconds: 500),
      vsync: this,
    );
    _rotationAnimation = Tween<double>(begin: 0, end: 0).animate(
      CurvedAnimation(parent: _rotationController, curve: Curves.easeInOut),
    );
    _initTTS();
    _requestPermission();
  }

  // ========== ✅ NEW: RECEIVE ROUTE DATA FROM CONFIRM ROUTE ==========
  void _receiveRouteData() {
    try {
      final args = Get.arguments;

      if (args != null && args is Map) {
        print('');
        print('═══════════════════════════════════════════════════');
        print('📥 DRIVE ROUTE: RECEIVING DATA FROM CONFIRM ROUTE');
        print('═══════════════════════════════════════════════════');

        // ✅ Get waypoints
        if (args['routeWaypoints'] != null) {
          List<dynamic> receivedWaypoints = args['routeWaypoints'];
          _routeWaypoints = receivedWaypoints.map((wp) {
            return {
              'lat': wp['lat'] as double,
              'lng': wp['lng'] as double,
              'instruction': wp['instruction'] as String,
            };
          }).toList();

          print('✅ Received ${_routeWaypoints.length} waypoints:');
          for (int i = 0; i < _routeWaypoints.length; i++) {
            print('   ${i + 1}. ${_routeWaypoints[i]['instruction']}');
            print('      → ${_routeWaypoints[i]['lat']}, ${_routeWaypoints[i]['lng']}');
          }
        }

        // ✅ Get route name
        if (args['routeName'] != null) {
          _routeName = args['routeName'] as String;
          print('✅ Route Name: $_routeName');
        }

        // ✅ Get distance
        if (args['totalDistance'] != null) {
          _totalDistance = args['totalDistance'] as String;
          print('✅ Total Distance: $_totalDistance');
        }

        // ✅ Set initial vehicle position to first waypoint
        if (_routeWaypoints.isNotEmpty) {
          setState(() {
            _vehicleLat = _routeWaypoints[0]['lat'];
            _vehicleLng = _routeWaypoints[0]['lng'];
            _previousLat = _vehicleLat;
            _previousLng = _vehicleLng;
          });
          print('✅ Vehicle starting position: $_vehicleLat, $_vehicleLng');
        }

        print('═══════════════════════════════════════════════════');
      } else {
        print('⚠️ No arguments received, using default route');
        print('   Default waypoints: ${_routeWaypoints.length}');
      }
    } catch (e) {
      print('❌ Error receiving route data: $e');
      print('⚠️ Falling back to default route');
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
    final x =
        math.cos(lat1 * math.pi / 180) * math.sin(lat2 * math.pi / 180) -
            math.sin(lat1 * math.pi / 180) *
                math.cos(lat2 * math.pi / 180) *
                math.cos(dLon);
    final bearing = math.atan2(y, x) * 180 / math.pi;
    return (bearing + 360) % 360;
  }

  void _updateBearing(double newBearing) {
    double diff = newBearing - _vehicleBearing;
    if (diff > 180)
      diff -= 360;
    else if (diff < -180)
      diff += 360;
    _targetBearing = _vehicleBearing + diff;
    _rotationAnimation =
        Tween<double>(begin: _vehicleBearing, end: _targetBearing).animate(
          CurvedAnimation(parent: _rotationController, curve: Curves.easeInOut),
        );
    _rotationController.forward(from: 0);
    setState(() => _vehicleBearing = _targetBearing);
  }

  // ✅ Load and Resize to Medium Size
  Future<Uint8List> _loadCarImage() async {
    final ByteData data = await rootBundle.load('assets/images/truck_icon.png');
    final Uint8List bytes = data.buffer.asUint8List();

    // ✅ Resize to medium size (200x300)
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

      // ✅ Update vehicle position but DON'T move camera
      setState(() {
        _vehicleLat = position.latitude;
        _vehicleLng = position.longitude;
        _vehicleBearing = initialBearing;
        _targetBearing = initialBearing;
        _previousLat = position.latitude;
        _previousLng = position.longitude;
      });

      print('✅ Current GPS location: $_vehicleLat, $_vehicleLng');
      print('✅ Route starts at: ${_routeWaypoints[0]['lat']}, ${_routeWaypoints[0]['lng']}');

      // ✅ Update vehicle marker position (without moving camera)
      if (_vehicleSymbol != null && _mapController != null) {
        _mapController!.updateSymbol(
          _vehicleSymbol!,
          SymbolOptions(
            geometry: LatLng(_vehicleLat, _vehicleLng),
            iconRotate: _vehicleBearing,
          ),
        );
      }

      // ✅ DON'T move camera - keep route visible
      // Camera will stay at initial route position

      // ✅ Speak route name when navigation starts
      _speak("Navigation started for $_routeName");
    } catch (e) {
      print('❌ Location error: $e');
    }
  }

  void _startTracking() {
    Geolocator.getPositionStream(
      locationSettings: LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 2,
      ),
    ).listen((position) {
      double newBearing = _vehicleBearing;
      if (position.heading >= 0) {
        newBearing = position.heading;
      } else if (_previousLat != null && _previousLng != null) {
        double distance = Geolocator.distanceBetween(
          _previousLat!,
          _previousLng!,
          position.latitude,
          position.longitude,
        );
        if (distance > 3) {
          newBearing = _calculateBearing(
            _previousLat!,
            _previousLng!,
            position.latitude,
            position.longitude,
          );
        }
      }
      _updateBearing(newBearing);
      setState(() {
        _vehicleLat = position.latitude;
        _vehicleLng = position.longitude;
        _previousLat = position.latitude;
        _previousLng = position.longitude;
      });
      _updateVehicleMarker();

      // ✅ Check proximity to waypoints and speak instructions
      for (var waypoint in _routeWaypoints) {
        double distance = Geolocator.distanceBetween(
          _vehicleLat,
          _vehicleLng,
          waypoint['lat'],
          waypoint['lng'],
        );
        if (distance < 50) {
          print('📍 Near waypoint: ${waypoint['instruction']}');
          _speak(waypoint['instruction']);
          break;
        }
      }

      // ✅ Only follow vehicle if tracking is ON
      if (_isTracking && _mapController != null) {
        _mapController!.animateCamera(
          CameraUpdate.newLatLng(LatLng(_vehicleLat, _vehicleLng)),
          duration: Duration(milliseconds: 500),
        );
      }
    });
  }

  void _updateVehicleMarker() {
    if (_vehicleSymbol != null && _mapController != null) {
      _mapController!.updateSymbol(
        _vehicleSymbol!,
        SymbolOptions(
          geometry: LatLng(_vehicleLat, _vehicleLng),
          iconRotate: _vehicleBearing,
        ),
      );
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

  // ✅ NEW: Fit camera to show entire route
  void _fitCameraToRoute() {
    if (_mapController == null || _routeWaypoints.isEmpty) return;

    try {
      // Calculate bounds from route waypoints
      double minLat = _routeWaypoints[0]['lat'];
      double maxLat = _routeWaypoints[0]['lat'];
      double minLng = _routeWaypoints[0]['lng'];
      double maxLng = _routeWaypoints[0]['lng'];

      for (var wp in _routeWaypoints) {
        double lat = wp['lat'];
        double lng = wp['lng'];

        if (lat < minLat) minLat = lat;
        if (lat > maxLat) maxLat = lat;
        if (lng < minLng) minLng = lng;
        if (lng > maxLng) maxLng = lng;
      }

      // Add padding (15%)
      double latPadding = (maxLat - minLat) * 0.15;
      double lngPadding = (maxLng - minLng) * 0.15;

      if (latPadding < 0.01) latPadding = 0.01;
      if (lngPadding < 0.01) lngPadding = 0.01;

      print('📍 Route bounds:');
      print('   Lat: $minLat to $maxLat');
      print('   Lng: $minLng to $maxLng');

      // Animate camera to fit route
      _mapController!.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(minLat - latPadding, minLng - lngPadding),
            northeast: LatLng(maxLat + latPadding, maxLng + lngPadding),
          ),
          left: 50,
          top: 50,
          right: 50,
          bottom: 100, // Extra bottom padding for buttons
        ),
        duration: Duration(milliseconds: 1500),
      );

      print('✅ Camera fitted to show entire route');
    } catch (e) {
      print('❌ Error fitting camera: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          MaplibreMap(
            styleString: 'https://tiles.openfreemap.org/styles/liberty',
            // ✅ Initial camera shows FIRST WAYPOINT (route start)
            initialCameraPosition: CameraPosition(
              target: LatLng(
                _routeWaypoints[0]['lat'],
                _routeWaypoints[0]['lng'],
              ),
              zoom: 13.0, // ✅ Zoomed out to see more of route
            ),
            onMapCreated: (controller) async {
              _mapController = controller;
              print('✅ Map created');
            },
            onStyleLoadedCallback: () async {
              print('🗺️ Map style loaded, drawing route...');

              // ✅ Draw route line from received waypoints
              List<LatLng> routePoints = _routeWaypoints
                  .map((wp) => LatLng(wp['lat'], wp['lng']))
                  .toList();

              _routeLine = await _mapController?.addLine(
                LineOptions(
                  geometry: routePoints,
                  lineColor: '#FF6B35',
                  lineWidth: 10.0,
                  lineOpacity: 0.95,
                ),
              );

              print('✅ Orange route line drawn with ${routePoints.length} points');

              final carImage = await _loadCarImage();
              await _mapController?.addImage('car-icon', carImage);

              _vehicleSymbol = await _mapController?.addSymbol(
                SymbolOptions(
                  geometry: LatLng(_vehicleLat, _vehicleLng),
                  iconImage: 'car-icon',
                  iconSize: 0.6,
                  iconRotate: _vehicleBearing,
                  iconAnchor: 'center',
                ),
              );

              print('✅ Truck icon added');

              // ✅ Add POI markers
              for (var poi in _pointsOfInterest) {
                final symbol = await _mapController?.addSymbol(
                  SymbolOptions(
                    geometry: LatLng(poi['lat'], poi['lng']),
                    iconImage: 'marker-15',
                    iconSize: 1.8,
                    iconColor: _colorToHex(poi['color']),
                    textField: poi['name'],
                    textSize: 12.0,
                    textOffset: Offset(0, -2),
                    textColor: '#000000',
                    textHaloColor: '#FFFFFF',
                    textHaloWidth: 2.0,
                  ),
                );
                if (symbol != null) _poiSymbols.add(symbol);
              }

              print('✅ ${_poiSymbols.length} POI markers added');

              // ✅ Fit camera to show entire route
              await Future.delayed(Duration(milliseconds: 500));
              _fitCameraToRoute();
            },
            myLocationEnabled: false,
            myLocationTrackingMode: MyLocationTrackingMode.none,
            compassEnabled: false,
            rotateGesturesEnabled: true,
            scrollGesturesEnabled: true,
            tiltGesturesEnabled: true,
            zoomGesturesEnabled: true,
          ),

          // ✅ Tracking indicator (NO UI CHANGE)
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

          // ✅ OPTIONAL: Route info display (can be commented out if not needed)
          Positioned(
            top: 100,
            left: 16,
            right: 16,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.7),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _routeName,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontFamily: 'Lato',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Distance: $_totalDistance | Waypoints: ${_routeWaypoints.length}',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      fontFamily: 'Lato',
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ✅ Bottom buttons (NO UI CHANGE)
          Positioned(
            bottom: 28,
            left: 12,
            right: 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _btn('Back', () => Get.back()),
                _btn('Download', () {
                  Get.snackbar(
                    'Download',
                    'Route downloaded for offline use',
                    backgroundColor: AppColors.darkGray,
                    colorText: Colors.white,
                    duration: Duration(seconds: 2),
                  );
                }),
                _btn('Recenter', _recenter),
                _btn('Cancel', () {
                  _flutterTts.stop();
                  Get.toNamed(AppRoutes.homeNewRoutes);
                }),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: CustomNavbar(),
      ),

    );
  }

  Widget _btn(String text, VoidCallback onTap) {
    return Flexible(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 25,
          margin: EdgeInsets.symmetric(horizontal: 4),
          padding: EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: AppColors.orange,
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

  String _colorToHex(Color color) {
    return '#${color.value.toRadixString(16).substring(2).toUpperCase()}';
  }

  // @override
  // void dispose() {
  //   _rotationController.dispose();
  //   _flutterTts.stop();
  //   super.dispose();
  // }
}
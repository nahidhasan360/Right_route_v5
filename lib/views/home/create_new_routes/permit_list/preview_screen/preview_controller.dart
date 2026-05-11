import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:http/http.dart' as http;

class PreviewController extends GetxController {
  static const String _kMapTilerKey = 'dHNKoVs9jL46w6oUpFt3';
  static const String _osrmBase = 'https://router.project-osrm.org/route/v1/driving';

  MapLibreMapController? mapController;

  // State variables
  final RxBool isMapReady = false.obs;
  final RxBool isLoading = true.obs;
  final RxString routeDuration = '...'.obs;
  final RxString routeDistance = '... miles'.obs;

  List<LatLng> waypoints = [];
  Line? _routeLine;

  @override
  void onInit() {
    super.onInit();
    // আগের স্ক্রিন থেকে ওয়েপয়েন্ট রিসিভ করা হচ্ছে
    if (Get.arguments != null && Get.arguments is List<LatLng>) {
      waypoints = Get.arguments as List<LatLng>;
    }
  }

  void onMapCreated(MapLibreMapController controller) {
    mapController = controller;
    isMapReady.value = true;
  }

  Future<void> onStyleLoaded() async {
    if (mapController == null) return;
    await _drawRouteAndMarkers();
  }

  Future<void> _drawRouteAndMarkers() async {
    if (waypoints.length < 2) {
      isLoading.value = false;
      return;
    }

    isLoading.value = true;
    try {
      // ১. OSRM থেকে রুট এবং সময়/দূরত্ব ফেচ করা
      final routeData = await _fetchRouteData(waypoints);

      if (routeData != null) {
        // ২. ম্যাপে ব্লু রুট লাইন ড্র করা (স্ক্রিনশটের মতো)
        _routeLine = await mapController!.addLine(LineOptions(
          geometry: routeData['geometry'],
          lineColor: '#2525FF', // গাঢ় নীল রুট
          lineWidth: 6.0,
          lineOpacity: 1.0,
          lineJoin: 'round',
        ));

        // ৩. ওয়েপয়েন্টগুলোতে সাদা সার্কেল (বর্ডারসহ) বসানো
        for (int i = 0; i < waypoints.length - 1; i++) {
          await mapController!.addCircle(CircleOptions(
            geometry: waypoints[i],
            circleRadius: 5.0,
            circleColor: '#FFFFFF',
            circleStrokeWidth: 2.0,
            circleStrokeColor: '#000000',
          ));
        }

        // ৪. শেষ গন্তব্যে একটি সার্কেল বা আইকন বসানো
        await mapController!.addCircle(CircleOptions(
          geometry: waypoints.last,
          circleRadius: 8.0,
          circleColor: '#FF0000',
          circleStrokeWidth: 2.0,
          circleStrokeColor: '#FFFFFF',
        ));

        // ৫. ক্যামেরা ফিট করা
        _fitMapToWaypoints();
      }
    } catch (e) {
      debugPrint('Error drawing route: $e');
    } finally {
      isLoading.value = false;
    }
  }

  Future<Map<String, dynamic>?> _fetchRouteData(List<LatLng> points) async {
    final coordStr = points.map((p) => '${p.longitude},${p.latitude}').join(';');
    final uri = Uri.parse('$_osrmBase/$coordStr?overview=full&geometries=geojson');

    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final route = data['routes'][0];

        // সময় এবং দূরত্ব ক্যালকুলেট করা
        final double distanceMeters = route['distance'];
        final double durationSeconds = route['duration'];

        final miles = (distanceMeters / 1609.34).toStringAsFixed(0);
        final int hours = durationSeconds ~/ 3600;
        final int minutes = ((durationSeconds % 3600) / 60).round();

        routeDistance.value = '$miles miles';
        routeDuration.value = hours > 0 ? '$hours hr $minutes min' : '$minutes min';

        final geometry = route['geometry']['coordinates'] as List;
        final coords = geometry.map<LatLng>((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble())).toList();

        return {'geometry': coords};
      }
    } catch (e) {
      debugPrint('OSRM fetch failed: $e');
    }
    return null;
  }

  void _fitMapToWaypoints() {
    if (mapController == null || waypoints.isEmpty) return;
    final lats = waypoints.map((p) => p.latitude);
    final lngs = waypoints.map((p) => p.longitude);
    final minLat = lats.reduce((a, b) => a < b ? a : b);
    final maxLat = lats.reduce((a, b) => a > b ? a : b);
    final minLng = lngs.reduce((a, b) => a < b ? a : b);
    final maxLng = lngs.reduce((a, b) => a > b ? a : b);

    mapController!.animateCamera(CameraUpdate.newLatLngBounds(
      LatLngBounds(
        southwest: LatLng(minLat - 0.1, minLng - 0.1),
        northeast: LatLng(maxLat + 0.1, maxLng + 0.1),
      ),
      left: 40, top: 60, right: 40, bottom: 200, // Bottom padding for tooltips & buttons
    ));
  }
}
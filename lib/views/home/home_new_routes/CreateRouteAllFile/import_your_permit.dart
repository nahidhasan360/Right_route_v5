import 'dart:async';
import 'dart:convert';
import 'package:http_parser/http_parser.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/svg.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:right_routes/core/routes/all_routes.dart';
import 'package:right_routes/global_widgets/custom_navbar.dart';
import 'package:right_routes/utils/assets_manager.dart';
import 'package:right_routes/utils/colors.dart';
import '../../../../core/constants/services/auth_service.dart';
import '../../../../core/constants/api_config/api_config.dart';

// ========== CONTROLLER ==========
class ImportYourPermitController extends GetxController {
  RxBool isLoading = false.obs;
  RxBool isGeocodingLoading = false.obs;
  RxString permitType = ''.obs;
  RxString startLocation = ''.obs;
  RxString endLocation = ''.obs;

  // routeSegments holds the middle stop raw texts (steps between start and end)
  RxList<String> routeSegments = <String>[].obs;

  // routeSteps holds the full structured steps from the API
  RxList<Map<String, dynamic>> routeSteps = <Map<String, dynamic>>[].obs;

  RxString extractedFilename = ''.obs;

  // Store lat/lng for each geocoded location
  RxList<Map<String, dynamic>> routeWithCoordinates = <Map<String, dynamic>>[].obs;

  Future<void> pickAndProcessPDF() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg'],
        allowMultiple: true,
      );

      if (result != null && result.files.isNotEmpty) {
        debugPrint('Files selected: ${result.files.map((e) => e.name).toList()}');

        isLoading.value = true;
        await uploadAndExtract(result.files);
      }
    } catch (e) {
      debugPrint('File pick error: $e');
      Get.snackbar('Error', 'Failed to pick file: $e',
          backgroundColor: Colors.red, colorText: Colors.white);
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> uploadAndExtract(List<PlatformFile> files) async {
    try {
      final uri = Uri.parse(ApiConfig.fullOcrUrl);
      var request = http.MultipartRequest('POST', uri);

      debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
      debugPrint('📤 OCR UPLOAD REQUEST');
      debugPrint('🌐 URL: $uri');
      debugPrint('📁 Files: ${files.map((f) => f.name).toList()}');

      for (var file in files) {
        if (file.path != null) {
          // ✅ Field name is 'file' (confirmed via Postman)
          // ✅ Explicitly set MIME type so the backend doesn't reject it as "Invalid format"
          final ext = file.extension?.toLowerCase() ?? '';
          final mimeType = _getMimeType(ext);
          debugPrint('  📎 File: ${file.name} | MIME: $mimeType');
          request.files.add(
            await http.MultipartFile.fromPath(
              'file',
              file.path!,
              filename: file.name,
              contentType: MediaType.parse(mimeType),
            ),
          );
        }
      }

      String? accessToken = await AuthService.getAccessToken();

      request.headers.addAll({
        'Accept': 'application/json',
        if (accessToken != null) 'Authorization': 'Bearer $accessToken',
      });

      debugPrint('🔑 Token: ${accessToken != null ? "Present" : "❌ Missing"}');
      debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');

      var streamedResponse = await request.send().timeout(Duration(seconds: 120));
      var response = await http.Response.fromStream(streamedResponse);

      debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
      debugPrint('📥 OCR RESPONSE');
      debugPrint('📊 Status Code: ${response.statusCode}');
      debugPrint('📦 Response Body: ${response.body}');
      debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');

      if (response.statusCode == 200) {
        var jsonResponse = json.decode(response.body);
        if (jsonResponse['success'] == true || jsonResponse['route_information'] != null) {
          await _processSuccessResponse(jsonResponse);
        } else {
          Get.snackbar('Error', jsonResponse['message'] ?? 'Extraction failed',
              backgroundColor: Colors.red, colorText: Colors.white);
        }
      } else {
        // Log detailed error so we can see what the server expects
        debugPrint('❌ Upload failed with status ${response.statusCode}');
        Get.snackbar('Error', 'Server Error: ${response.statusCode}',
            backgroundColor: Colors.red, colorText: Colors.white);
      }
    } catch (e) {
      debugPrint('Upload error: $e');
      Get.snackbar('Error', 'Failed to connect: $e',
          backgroundColor: Colors.red, colorText: Colors.white);
    }
  }

  Future<void> _processSuccessResponse(Map<String, dynamic> response) async {
    debugPrint('PROCESSING RESPONSE...');

    Map<String, dynamic>? routeInfo = response['route_information'] ??
        response['data']?['route_information'] ??
        response['data'] ??
        response;

    if (routeInfo == null) return;

    extractedFilename.value = response['filename']?.toString() ?? '';
    permitType.value = routeInfo['permit_type']?.toString() ?? '';

    // ---- NEW FORMAT: start_point / end_point / route_steps ----
    final startPoint = routeInfo['start_point'];
    final endPoint = routeInfo['end_point'];
    final List<dynamic>? apiSteps = routeInfo['route_steps'];

    if (startPoint != null || apiSteps != null) {
      startLocation.value = (startPoint?['raw_text'] ?? '').toString();
      endLocation.value = (endPoint?['raw_text'] ?? '').toString();

      routeSteps.clear();
      routeSegments.clear();

      if (apiSteps != null && apiSteps.isNotEmpty) {
        for (var step in apiSteps) {
          routeSteps.add(Map<String, dynamic>.from(step));
        }

        // First step = start, last step = end, middle = segments
        // Use parsed data for the start/end labels (cleaner than raw_text)
        final firstStep = routeSteps.first;
        final lastStep = routeSteps.last;

        // Build a clean label from parsed data
        startLocation.value = _buildCleanLabel(firstStep);
        endLocation.value = _buildCleanLabel(lastStep);

        // Middle steps (skip first and last)
        for (int i = 1; i < routeSteps.length - 1; i++) {
          String label = _buildCleanLabel(routeSteps[i]);
          if (label.isNotEmpty) {
            routeSegments.add(label);
          }
        }
      }
    } else {
      // ---- LEGACY FORMAT ----
      startLocation.value = routeInfo['start_location']?.toString() ?? '';
      endLocation.value = routeInfo['end_location']?.toString() ?? '';

      routeSegments.clear();
      List<dynamic>? segments = routeInfo['route_segments'] ??
          routeInfo['segments'] ??
          routeInfo['directions'];
      if (segments != null) {
        for (var seg in segments) routeSegments.add(seg.toString());
      }
    }

    debugPrint('Start: ${startLocation.value}');
    debugPrint('End: ${endLocation.value}');
    debugPrint('Steps: ${routeSteps.length} | Segments: ${routeSegments.length}');

    await _geocodeAllLocations();

    Get.snackbar('Success', 'Directions extracted successfully!',
        backgroundColor: Colors.green, colorText: Colors.white);
  }

  /// Build a clean, geocode-friendly label from a route step's parsed data.
  /// E.g. "IA-9 Eastbound, A10 Intersection, Lyon County" instead of
  /// "START ON IA-9 Eastbound AT A10 INTERSECTION (LYON)(STATE BORDER OF SOUTH DAKOTA)"
  String _buildCleanLabel(Map<String, dynamic> step) {
    final parsed = step['parsed'] as Map<String, dynamic>?;
    if (parsed == null) return step['raw_text']?.toString() ?? '';

    List<String> parts = [];

    String road = parsed['road']?.toString() ?? '';
    String direction = parsed['direction']?.toString() ?? '';
    if (road.isNotEmpty) {
      parts.add(direction.isNotEmpty ? '$road $direction' : road);
    }

    String intersection = parsed['intersection']?.toString() ?? '';
    if (intersection.isNotEmpty) parts.add(intersection);

    String city = parsed['city']?.toString() ?? '';
    if (city.isNotEmpty) parts.add(city);

    String county = parsed['county']?.toString() ?? '';
    if (county.isNotEmpty) parts.add('$county County');

    String state = parsed['state']?.toString() ?? '';
    if (state.isNotEmpty) parts.add(state);

    if (parts.isEmpty) return step['raw_text']?.toString() ?? '';
    return parts.join(', ');
  }

  // ========== GEOCODING - Convert text locations to lat/lng ==========
  Future<void> _geocodeAllLocations() async {
    isGeocodingLoading.value = true;
    routeWithCoordinates.clear();

    // Build ordered list: startLocation, routeSegments..., endLocation
    // These are already clean labels from _buildCleanLabel
    List<String> allLocations = [];

    if (startLocation.value.isNotEmpty) allLocations.add(startLocation.value);

    for (String segment in routeSegments) {
      if (segment.isNotEmpty && !allLocations.contains(segment)) {
        allLocations.add(segment);
      }
    }

    if (endLocation.value.isNotEmpty &&
        !allLocations.contains(endLocation.value)) {
      allLocations.add(endLocation.value);
    }

    // Also build a parallel list of parsed data for smarter geocoding
    List<Map<String, dynamic>?> parsedList = [];
    for (int i = 0; i < allLocations.length; i++) {
      // Try to find matching parsed data from routeSteps
      Map<String, dynamic>? parsed;
      for (var step in routeSteps) {
        if (_buildCleanLabel(step) == allLocations[i]) {
          parsed = step['parsed'] as Map<String, dynamic>?;
          break;
        }
      }
      parsedList.add(parsed);
    }

    debugPrint('Geocoding ${allLocations.length} locations...');

    for (int i = 0; i < allLocations.length; i++) {
      String location = allLocations[i];
      Map<String, dynamic>? parsed = i < parsedList.length ? parsedList[i] : null;

      Map<String, double>? coords = await _geocodeWithParsedData(location, parsed);

      if (coords != null) {
        routeWithCoordinates.add({
          'location': location,
          'lat': coords['lat'],
          'lng': coords['lng'],
          'index': i,
        });
        debugPrint('  [$i] Found: ${coords['lat']}, ${coords['lng']}');
      } else {
        debugPrint('  [$i] Not found: $location');
      }

      await Future.delayed(Duration(milliseconds: 500));
    }

    isGeocodingLoading.value = false;
    debugPrint(
        'Geocoding complete: ${routeWithCoordinates.length}/${allLocations.length} found');
  }

  /// Geocode using parsed step data for better accuracy.
  /// Tries multiple strategies: city+intersection, road+state, road+county, fallback.
  Future<Map<String, double>?> _geocodeWithParsedData(
      String location, Map<String, dynamic>? parsed) async {
    // Strategy 1: If we have city + intersection, use that (most accurate)
    if (parsed != null) {
      String city = parsed['city']?.toString() ?? '';
      String intersection = parsed['intersection']?.toString() ?? '';
      String state = _detectState(parsed, location);
      String road = parsed['road']?.toString() ?? '';

      if (city.isNotEmpty && intersection.isNotEmpty) {
        String query = '$intersection, $city, $state, USA';
        var result = await _nominatimSearch(query);
        if (result != null) return result;
      }

      // Strategy 2: city + road
      if (city.isNotEmpty && road.isNotEmpty) {
        String query = '$road, $city, $state, USA';
        var result = await _nominatimSearch(query);
        if (result != null) return result;
      }

      // Strategy 3: road + intersection + state
      if (road.isNotEmpty && intersection.isNotEmpty) {
        String query = '$road and $intersection, $state, USA';
        var result = await _nominatimSearch(query);
        if (result != null) return result;
      }

      // Strategy 4: road + county + state
      String county = parsed['county']?.toString() ?? '';
      if (road.isNotEmpty && county.isNotEmpty) {
        String query = '$road, $county County, $state, USA';
        var result = await _nominatimSearch(query);
        if (result != null) return result;
      }

      // Strategy 5: just road + state
      if (road.isNotEmpty && state.isNotEmpty) {
        String query = '$road, $state, USA';
        var result = await _nominatimSearch(query);
        if (result != null) return result;
      }
    }

    // Fallback: clean the location text and try
    return await _geocodeLocation(location);
  }

  /// Detect the state from parsed data or fall back to heuristics.
  String _detectState(Map<String, dynamic> parsed, String rawLocation) {
    String state = parsed['state']?.toString() ?? '';
    if (state.isNotEmpty) return state;

    String road = parsed['road']?.toString() ?? '';

    // State highway prefix detection
    if (road.startsWith('IA-')) return 'Iowa';
    if (road.startsWith('SD-')) return 'South Dakota';
    if (road.startsWith('MN-')) return 'Minnesota';
    if (road.startsWith('NE-')) return 'Nebraska';
    if (road.startsWith('ND-')) return 'North Dakota';
    if (road.startsWith('WI-')) return 'Wisconsin';
    if (road.startsWith('IL-')) return 'Illinois';
    if (road.startsWith('MO-')) return 'Missouri';

    // Check raw text for state clues
    if (rawLocation.contains('IOWA') || rawLocation.contains('(IA)')) return 'Iowa';
    if (rawLocation.contains('SOUTH DAKOTA') || rawLocation.contains('(SD)')) {
      return 'South Dakota';
    }

    return '';
  }

  /// Simple Nominatim search helper.
  Future<Map<String, double>?> _nominatimSearch(String query) async {
    try {
      String url = 'https://nominatim.openstreetmap.org/search'
          '?q=${Uri.encodeComponent(query)}'
          '&format=json'
          '&limit=1'
          '&countrycodes=us';

      debugPrint('  Searching: "$query"');

      final response = await http.get(
        Uri.parse(url),
        headers: {'User-Agent': 'RightRoutes/1.0'},
      ).timeout(Duration(seconds: 10));

      if (response.statusCode == 200) {
        List<dynamic> results = json.decode(response.body);
        if (results.isNotEmpty) {
          double lat = double.parse(results[0]['lat']);
          double lng = double.parse(results[0]['lon']);
          return {'lat': lat, 'lng': lng};
        }
      }
    } catch (e) {
      debugPrint('  Search error: $e');
    }
    return null;
  }

  // ========== GEOCODE SINGLE LOCATION (using Nominatim) ==========
  Future<Map<String, double>?> _geocodeLocation(String location) async {
    try {
      String searchQuery = _cleanLocationForSearch(location);
      String url = 'https://nominatim.openstreetmap.org/search'
          '?q=${Uri.encodeComponent(searchQuery)}'
          '&format=json'
          '&limit=1'
          '&countrycodes=us';

      debugPrint('  Searching: "$searchQuery"');

      final response = await http.get(
        Uri.parse(url),
        headers: {'User-Agent': 'RightRoutes/1.0'},
      ).timeout(Duration(seconds: 10));

      if (response.statusCode == 200) {
        List<dynamic> results = json.decode(response.body);
        if (results.isNotEmpty) {
          double lat = double.parse(results[0]['lat']);
          double lng = double.parse(results[0]['lon']);
          return {'lat': lat, 'lng': lng};
        } else {
          return await _tryAlternateSearch(location);
        }
      }
    } catch (e) {
      debugPrint('  Geocoding error: $e');
    }
    return null;
  }

  // Clean location string for better search results
  String _cleanLocationForSearch(String location) {
    String cleaned = location;

    // Remove action prefixes
    cleaned = cleaned.replaceAll(
        RegExp(
            r'^(START ON|END ON|CONTINUE TO|CONTINUE ON|TURN LEFT ON|TURN RIGHT ON|MERGE ONTO)\s*',
            caseSensitive: false),
        '');

    // Remove "MP" (mile post) references
    cleaned = cleaned.replaceAll(RegExp(r'at MP.*?\d+\.?\d*'), '');
    cleaned = cleaned.replaceAll(RegExp(r'MP.*?\d+\.?\d*'), '');

    // Remove distance references like "1.1mi South of"
    cleaned = cleaned.replaceAll(
        RegExp(r'\d+\.?\d*mi\s*(South|North|East|West)\s*of\s*',
            caseSensitive: false),
        '');

    // Remove directional suffixes
    cleaned = cleaned.replaceAll(
        RegExp(r'\s*(Southbound|Northbound|Eastbound|Westbound)\s*',
            caseSensitive: false),
        ' ');

    // Extract city from parenthetical like (Indiana ROCK RAPIDS AT North UNION ST)
    // and keep it as useful context
    RegExp cityPattern = RegExp(r'\((?:Indiana|In)\s+([^)]+)\)', caseSensitive: false);
    Match? cityMatch = cityPattern.firstMatch(cleaned);
    String extractedCity = '';
    if (cityMatch != null) {
      extractedCity = cityMatch.group(1) ?? '';
      // Remove "AT ..." part from city
      extractedCity = extractedCity.replaceAll(RegExp(r'\s+AT\s+.*', caseSensitive: false), '');
      cleaned = cleaned.replaceAll(cityMatch.group(0)!, '');
    }

    // Remove remaining parenthetical info like (LYON), (HANCOCK), (STATE BORDER...)
    cleaned = cleaned.replaceAll(RegExp(r'\([^)]*\)'), '');

    // Replace "AT" intersection markers
    cleaned = cleaned.replaceAll(RegExp(r'\s+AT\s+', caseSensitive: false), ' and ');

    // Replace & with "and"
    cleaned = cleaned.replaceAll(' & ', ' and ');

    // Detect state from highway prefix
    String state = '';
    if (RegExp(r'\bIA-\d+').hasMatch(cleaned)) state = 'Iowa';
    else if (RegExp(r'\bSD-\d+').hasMatch(cleaned)) state = 'South Dakota';
    else if (RegExp(r'\bMN-\d+').hasMatch(cleaned)) state = 'Minnesota';
    else if (RegExp(r'\bNE-\d+').hasMatch(cleaned)) state = 'Nebraska';
    else if (RegExp(r'\bND-\d+').hasMatch(cleaned)) state = 'North Dakota';

    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();

    // Add city context if extracted
    if (extractedCity.isNotEmpty) {
      cleaned = '$cleaned, $extractedCity';
    }

    // Add state context
    if (state.isNotEmpty && !cleaned.contains(state)) {
      cleaned = '$cleaned, $state, USA';
    } else if (RegExp(r'(I-\d+|US-\d+)').hasMatch(cleaned) &&
        !cleaned.contains('USA')) {
      cleaned = '$cleaned, USA';
    }

    return cleaned;
  }

  // Try alternate search strategies
  Future<Map<String, double>?> _tryAlternateSearch(String location) async {
    debugPrint('  Trying alternate search...');

    // ─────────────────────────────────────────────────────────
    // Step 1: Extract city + state from the comma-separated text
    // e.g. "US-69 NB, Belmond, Iowa" → city="Belmond", state="Iowa"
    // e.g. "B62 WB, Hancock, Iowa"   → city="Hancock",  state="Iowa"
    // ─────────────────────────────────────────────────────────
    final parts = location.split(',').map((s) => s.trim()).toList();
    String cityFromText = '';
    String stateFromText = '';
    final knownStates = {
      'iowa', 'south dakota', 'north dakota', 'minnesota',
      'nebraska', 'wisconsin', 'illinois', 'missouri',
    };
    for (int i = parts.length - 1; i >= 0; i--) {
      final lower = parts[i].toLowerCase()
          .replaceAll(RegExp(r'\b(nb|sb|eb|wb)\b'), '').trim();
      if (stateFromText.isEmpty && knownStates.any((s) => lower.contains(s))) {
        stateFromText = parts[i].trim();
        // Normalise to just the state name
        stateFromText = knownStates
            .firstWhere((s) => lower.contains(s), orElse: () => stateFromText)
            .split(' ')
            .map((w) => w[0].toUpperCase() + w.substring(1))
            .join(' ');
        continue;
      }
      if (cityFromText.isEmpty && stateFromText.isNotEmpty && parts[i].isNotEmpty) {
        // Remove directional suffix (NB/SB/EB/WB) from city candidate too
        cityFromText = parts[i]
            .replaceAll(RegExp(r'\b(NB|SB|EB|WB)\b', caseSensitive: false), '')
            .trim();
        break;
      }
    }

    // ─────────────────────────────────────────────────────────
    // Step 2: Detect state from highway prefix if not found above
    // ─────────────────────────────────────────────────────────
    RegExp highwayPattern =
        RegExp(r'(I-\d+|[A-Z]{2}-\d+|US-\d+\s*[A-Z]?|B\d+)');
    Match? hwMatch = highwayPattern.firstMatch(location);

    if (stateFromText.isEmpty) {
      if (hwMatch != null) {
        String hw = hwMatch.group(0)!.trim();
        if (hw.startsWith('IA-') || location.toUpperCase().contains('IOWA')) {
          stateFromText = 'Iowa';
        } else if (hw.startsWith('SD-') || location.toUpperCase().contains('SOUTH DAKOTA')) {
          stateFromText = 'South Dakota';
        } else if (hw.startsWith('MN-')) stateFromText = 'Minnesota';
        else if (hw.startsWith('NE-')) stateFromText = 'Nebraska';
        else if (hw.startsWith('ND-')) stateFromText = 'North Dakota';
      }
      if (location.toUpperCase().contains('IOWA') && stateFromText.isEmpty) {
        stateFromText = 'Iowa';
      }
    }

    // ─────────────────────────────────────────────────────────
    // Step 3: Try most-specific searches first
    //  a) highway + city + state  (most accurate)
    //  b) city + state            (reliable fallback — avoids wrong state)
    //  c) highway + state         (last resort — often picks wrong location)
    // ─────────────────────────────────────────────────────────
    if (hwMatch != null && cityFromText.isNotEmpty && stateFromText.isNotEmpty) {
      String hw = hwMatch.group(0)!.trim();
      var r = await _nominatimSearch('$hw, $cityFromText, $stateFromText, USA');
      if (r != null) return r;
    }

    // City + state — the most reliable signal for "where is this stop"
    if (cityFromText.isNotEmpty && stateFromText.isNotEmpty) {
      debugPrint('  City fallback: "$cityFromText, $stateFromText, USA"');
      var r = await _nominatimSearch('$cityFromText, $stateFromText, USA');
      if (r != null) return r;
    }

    // Bare highway + state — only if city extraction failed
    if (hwMatch != null) {
      String hw = hwMatch.group(0)!.trim();
      if (stateFromText.isNotEmpty) {
        var r = await _nominatimSearch('$hw, $stateFromText, USA');
        if (r != null) return r;
      }
      var r = await _nominatimSearch('$hw, USA');
      if (r != null) return r;
    }

    // Try extracting city name from parenthetical (legacy format)
    RegExp cityInParens = RegExp(r'(?:Indiana|In)\s+([A-Z][A-Z\s]+)', caseSensitive: false);
    Match? cityMatch = cityInParens.firstMatch(location);
    if (cityMatch != null) {
      String city = cityMatch.group(1)!.trim();
      city = city.replaceAll(RegExp(r'\s+AT\s+.*', caseSensitive: false), '');
      if (city.isNotEmpty) {
        var r = await _nominatimSearch('$city, Iowa, USA');
        if (r != null) return r;
      }
    }

    return null;
  }

  // ========== GET DATA FOR NEXT SCREEN ==========
  Map<String, dynamic> getRouteDataForNavigation() {
    return {
      'routeSegments': routeSegments.toList(),
      'startLocation': startLocation.value,
      'endLocation': endLocation.value,
      'permitType': permitType.value,
      'routeWithCoordinates': routeWithCoordinates.toList(),
      'routeSteps': routeSteps.toList(),
    };
  }

  // ========== MIME TYPE HELPER ==========
  String _getMimeType(String extension) {
    switch (extension) {
      case 'pdf':
        return 'application/pdf';
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      default:
        return 'application/octet-stream';
    }
  }
}

// ========== SCREEN (UNCHANGED) ==========
class ImportYourPermit extends StatelessWidget {
  const ImportYourPermit({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(ImportYourPermitController());

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          image: DecorationImage(
            image: AssetImage(ImageManager.mapBackground),
            fit: BoxFit.cover,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              SizedBox(height: 20.h),
              Center(
                child: Container(
                  width: 225.w,
                  height: 112.h,
                  decoration: BoxDecoration(
                    image: DecorationImage(
                      image: AssetImage(ImageManager.splashScreenLogo),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              SizedBox(height: 29.h),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: 19.w),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'IMPORT YOUR PERMIT',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 32.sp,
                              fontFamily: 'League Gothic',
                              fontWeight: FontWeight.w400,
                              height: 0.88,
                            ),
                          ),
                          SizedBox(width: 4.w),
                          SvgPicture.asset("assets/icons/Question-Box-gray.svg",
                              width: 18.w, height: 18.h),
                        ],
                      ),
                      SizedBox(height: 10.h),
                      Text(
                        'Tap Import to select your permit PDF/Image. Directions will appear below.',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 18.sp,
                            fontFamily: 'Lato',
                            fontWeight: FontWeight.w500),
                      ),
                      SizedBox(height: 22.h),

                      // Import Button
                      Obx(() => GestureDetector(
                        onTap: (controller.isLoading.value || controller.isGeocodingLoading.value)
                            ? null
                            : () => controller.pickAndProcessPDF(),
                        child: Container(
                          width: 80.w,
                          height: 30.h,
                          decoration: BoxDecoration(
                            color: (controller.isLoading.value || controller.isGeocodingLoading.value)
                                ? AppColors.orange.withValues(alpha: 0.6)
                                : AppColors.orange,
                            borderRadius: BorderRadius.circular(5.r),
                          ),
                          child: Center(
                            child: (controller.isLoading.value || controller.isGeocodingLoading.value)
                                ? SizedBox(
                                width: 14.w,
                                height: 14.h,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                                : Text('Import',
                                style: TextStyle(
                                    fontSize: 15.sp,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white)),
                          ),
                        ),
                      )),

                      SizedBox(height: 15.h),

                      // Geocoding status
                      Obx(() => controller.isGeocodingLoading.value
                          ? Padding(
                        padding: EdgeInsets.only(bottom: 10.h),
                        child: Text(
                          'Getting coordinates...',
                          style: TextStyle(color: Colors.yellow, fontSize: 14.sp),
                        ),
                      )
                          : SizedBox.shrink()),

                      // Extracted Data List
                      Obx(() {
                        final bool isEmpty = controller.startLocation.isEmpty &&
                            controller.routeSteps.isEmpty &&
                            controller.routeSegments.isEmpty;
                        return Container(
                          width: double.infinity,
                          constraints: BoxConstraints(minHeight: 246.h),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border(
                                left: BorderSide(color: Color(0xFF1A2332), width: 3)),
                          ),
                          padding: EdgeInsets.all(15.w),
                          child: isEmpty
                              ? Center(
                                  child: Text('No directions extracted yet',
                                      style: TextStyle(color: Colors.grey)))
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Permit Type
                                    if (controller.permitType.isNotEmpty)
                                      Padding(
                                        padding: EdgeInsets.only(bottom: 8.h),
                                        child: Text(
                                          'Permit: ${controller.permitType}',
                                          style: TextStyle(
                                              fontSize: 14.sp,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.blueGrey[700]),
                                        ),
                                      ),
                                    // Use routeSteps (new format) when available
                                    if (controller.routeSteps.isNotEmpty)
                                      ...controller.routeSteps.asMap().entries.map((e) {
                                        final step = e.value;
                                        final int stepId = step['step_id'] ?? (e.key + 1);
                                        final String rawText = step['raw_text']?.toString() ?? '';
                                        final String action = (step['parsed']?['action'] ?? '').toString().toUpperCase();
                                        final bool isStart = action == 'START';
                                        final bool isContinue = action == 'CONTINUE';
                                        return Padding(
                                          padding: EdgeInsets.only(top: 8.h),
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                width: 22.w,
                                                height: 22.w,
                                                margin: EdgeInsets.only(right: 8.w, top: 1.h),
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: isStart
                                                      ? Colors.green
                                                      : isContinue
                                                          ? Colors.red
                                                          : Colors.orange,
                                                ),
                                                child: Center(
                                                  child: Text(
                                                    '$stepId',
                                                    style: TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 11.sp,
                                                        fontWeight: FontWeight.bold),
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                child: Text(
                                                  rawText,
                                                  style: TextStyle(
                                                      fontSize: 13.sp,
                                                      fontWeight: isStart || isContinue
                                                          ? FontWeight.bold
                                                          : FontWeight.normal,
                                                      color: isStart
                                                          ? Colors.green[800]
                                                          : isContinue
                                                              ? Colors.red[800]
                                                              : Colors.black87),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }).toList()
                                    else ...[
                                      // Fallback: legacy format display
                                      if (controller.startLocation.isNotEmpty)
                                        Text('Start: ${controller.startLocation}',
                                            style: TextStyle(
                                                fontSize: 14.sp,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.green[800])),
                                      ...controller.routeSegments
                                          .asMap()
                                          .entries
                                          .map((e) => Padding(
                                                padding: EdgeInsets.only(top: 8.h),
                                                child: Text('${e.key + 1}. ${e.value}',
                                                    style: TextStyle(fontSize: 13.sp)),
                                              )),
                                      if (controller.endLocation.isNotEmpty)
                                        Padding(
                                          padding: EdgeInsets.only(top: 8.h),
                                          child: Text('End: ${controller.endLocation}',
                                              style: TextStyle(
                                                  fontSize: 14.sp,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.red[800])),
                                        ),
                                    ],
                                  ],
                                ),
                        );
                      }),
                      SizedBox(height: 13.h),

                      // Bottom Buttons
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          GestureDetector(
                            onTap: () => Get.back(),
                            child: Container(
                              width: 70.w,
                              height: 30.h,
                              decoration: BoxDecoration(
                                  color: AppColors.orange,
                                  borderRadius: BorderRadius.circular(5.r)),
                              child: Center(
                                  child: Text('Back',
                                      style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold))),
                            ),
                          ),

                          // Continue Button
                          Obx(() => GestureDetector(
                            onTap: controller.isGeocodingLoading.value
                                ? null
                                : () {
                              Get.toNamed(
                                AppRoutes.editConfirmStartYourRoute,
                                arguments: controller.getRouteDataForNavigation(),
                              );
                            },
                            child: Container(
                              width: 90.w,
                              height: 30.h,
                              decoration: BoxDecoration(
                                  color: controller.isGeocodingLoading.value
                                      ? AppColors.orange.withValues(alpha: 0.6)
                                      : AppColors.orange,
                                  borderRadius: BorderRadius.circular(8.r)),
                              child: Center(
                                  child: Text('Continue',
                                      style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold))),
                            ),
                          )),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: CustomNavbar(),
    );
  }
}




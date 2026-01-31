import 'dart:async';
import 'dart:convert';
import 'dart:io';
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

// ========== CONTROLLER ==========
class ImportYourPermitController extends GetxController {
  RxBool isLoading = false.obs;
  RxBool isGeocodingLoading = false.obs;
  RxString permitType = ''.obs;
  RxString startLocation = ''.obs;
  RxString endLocation = ''.obs;
  RxList<String> routeSegments = <String>[].obs;
  RxString extractedFilename = ''.obs;

  // ✅ NEW: Store lat/lng for each location
  RxList<Map<String, dynamic>> routeWithCoordinates = <Map<String, dynamic>>[].obs;

  static const String API_URL = 'http://10.10.7.64:8001/api/ocr/extract';

  Future<void> pickAndProcessPDF() async {
    try {
      debugPrint('═══════════════════════════════════════════════════');
      debugPrint('📂 PICKING FILE...');
      debugPrint('═══════════════════════════════════════════════════');

      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg'],
        allowMultiple: false,
      );

      if (result != null && result.files.isNotEmpty) {
        PlatformFile file = result.files.first;
        debugPrint('✅ File selected: ${file.name}');

        if (file.path != null) {
          isLoading.value = true;
          await uploadAndExtract(file.path!, file.name);
        }
      }
    } catch (e) {
      debugPrint('❌ File pick error: $e');
      Get.snackbar('Error', 'Failed to pick file: $e',
          backgroundColor: Colors.red, colorText: Colors.white);
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> uploadAndExtract(String filePath, String fileName) async {
    try {
      final uri = Uri.parse(API_URL);
      var request = http.MultipartRequest('POST', uri);
      request.files.add(
          await http.MultipartFile.fromPath('file', filePath, filename: fileName));

      String? accessToken = await AuthService.getAccessToken();
      request.headers.addAll({
        'Accept': 'application/json',
        if (accessToken != null) 'Authorization': 'Bearer $accessToken',
      });

      var streamedResponse = await request.send().timeout(Duration(seconds: 60));
      var response = await http.Response.fromStream(streamedResponse);

      debugPrint('📊 Status Code: ${response.statusCode}');
      debugPrint('📦 Response: ${response.body}');

      if (response.statusCode == 200) {
        var jsonResponse = json.decode(response.body);
        if (jsonResponse['success'] == true || jsonResponse['route_information'] != null) {
          await _processSuccessResponse(jsonResponse);
        } else {
          Get.snackbar('Error', jsonResponse['message'] ?? 'Extraction failed',
              backgroundColor: Colors.red, colorText: Colors.white);
        }
      } else {
        Get.snackbar('Error', 'Server Error: ${response.statusCode}',
            backgroundColor: Colors.red, colorText: Colors.white);
      }
    } catch (e) {
      debugPrint('❌ ERROR: $e');
      Get.snackbar('Error', 'Failed to connect: $e',
          backgroundColor: Colors.red, colorText: Colors.white);
    }
  }

  Future<void> _processSuccessResponse(Map<String, dynamic> response) async {
    debugPrint('═══════════════════════════════════════════════════');
    debugPrint('🔄 PROCESSING RESPONSE...');
    debugPrint('═══════════════════════════════════════════════════');

    Map<String, dynamic>? routeInfo = response['route_information'] ??
        response['data']?['route_information'] ??
        response['data'] ??
        response;

    if (routeInfo != null) {
      permitType.value = routeInfo['permit_type']?.toString() ?? '';
      startLocation.value = routeInfo['start_location']?.toString() ?? '';
      endLocation.value = routeInfo['end_location']?.toString() ?? '';

      List<dynamic>? segments = routeInfo['route_segments'] ??
          routeInfo['segments'] ??
          routeInfo['directions'];

      routeSegments.clear();
      if (segments != null) {
        for (var segment in segments) {
          routeSegments.add(segment.toString());
        }
      }

      extractedFilename.value = response['filename']?.toString() ?? '';

      debugPrint('✅ Start: ${startLocation.value}');
      debugPrint('✅ End: ${endLocation.value}');
      debugPrint('✅ Segments: ${routeSegments.length}');

      // ✅ NOW GEOCODE ALL LOCATIONS
      await _geocodeAllLocations();

      Get.snackbar('Success', 'Directions extracted successfully!',
          backgroundColor: Colors.green, colorText: Colors.white);
    }
  }

  // ═══════════════════════════════════════════════════
  // 🌍 GEOCODING - Convert text locations to lat/lng
  // ═══════════════════════════════════════════════════
  Future<void> _geocodeAllLocations() async {
    debugPrint('');
    debugPrint('═══════════════════════════════════════════════════');
    debugPrint('🌍 GEOCODING LOCATIONS TO LAT/LNG...');
    debugPrint('═══════════════════════════════════════════════════');

    isGeocodingLoading.value = true;
    routeWithCoordinates.clear();

    // Build list of all locations to geocode
    List<String> allLocations = [];

    // Add start location
    if (startLocation.value.isNotEmpty) {
      allLocations.add(startLocation.value);
    }

    // Add all segments
    for (String segment in routeSegments) {
      if (!allLocations.contains(segment)) {
        allLocations.add(segment);
      }
    }

    // Add end location if different from last segment
    if (endLocation.value.isNotEmpty && !allLocations.contains(endLocation.value)) {
      allLocations.add(endLocation.value);
    }

    debugPrint('📍 Locations to geocode: ${allLocations.length}');

    // Geocode each location
    for (int i = 0; i < allLocations.length; i++) {
      String location = allLocations[i];
      debugPrint('');
      debugPrint('🔍 Geocoding ${i + 1}/${allLocations.length}: "$location"');

      Map<String, double>? coords = await _geocodeLocation(location);

      if (coords != null) {
        routeWithCoordinates.add({
          'location': location,
          'lat': coords['lat'],
          'lng': coords['lng'],
          'index': i,
        });

        debugPrint('   ✅ Found: ${coords['lat']}, ${coords['lng']}');
      } else {
        debugPrint('   ❌ Not found, skipping...');
      }

      // Small delay to avoid rate limiting
      await Future.delayed(Duration(milliseconds: 500));
    }

    isGeocodingLoading.value = false;

    // Print final results
    debugPrint('');
    debugPrint('═══════════════════════════════════════════════════');
    debugPrint('✅ GEOCODING COMPLETE');
    debugPrint('═══════════════════════════════════════════════════');
    debugPrint('📍 Total locations with coordinates: ${routeWithCoordinates.length}');
    debugPrint('');

    for (var item in routeWithCoordinates) {
      debugPrint('📍 ${item['location']}');
      debugPrint('   LAT: ${item['lat']}');
      debugPrint('   LNG: ${item['lng']}');
      debugPrint('');
    }

    debugPrint('═══════════════════════════════════════════════════');
  }

  // ═══════════════════════════════════════════════════
  // 🔍 GEOCODE SINGLE LOCATION (using Nominatim)
  // ═══════════════════════════════════════════════════
  Future<Map<String, double>?> _geocodeLocation(String location) async {
    try {
      // Clean up location string for better results
      String searchQuery = _cleanLocationForSearch(location);

      // Using OpenStreetMap Nominatim (FREE, no API key needed)
      String url = 'https://nominatim.openstreetmap.org/search'
          '?q=${Uri.encodeComponent(searchQuery)}'
          '&format=json'
          '&limit=1'
          '&countrycodes=us';  // Limit to USA

      debugPrint('   🌐 Search query: "$searchQuery"');

      final response = await http.get(
        Uri.parse(url),
        headers: {
          'User-Agent': 'RightRoutes/1.0',  // Required by Nominatim
        },
      ).timeout(Duration(seconds: 10));

      if (response.statusCode == 200) {
        List<dynamic> results = json.decode(response.body);

        if (results.isNotEmpty) {
          double lat = double.parse(results[0]['lat']);
          double lng = double.parse(results[0]['lon']);
          return {'lat': lat, 'lng': lng};
        } else {
          // Try alternate search strategies
          return await _tryAlternateSearch(location);
        }
      }
    } catch (e) {
      debugPrint('   ❌ Geocoding error: $e');
    }
    return null;
  }

  // Clean location string for better search results
  String _cleanLocationForSearch(String location) {
    String cleaned = location;

    // Remove "MP" (mile post) references - they confuse geocoder
    cleaned = cleaned.replaceAll(RegExp(r'at MP.*?\d+\.?\d*'), '');
    cleaned = cleaned.replaceAll(RegExp(r'MP.*?\d+\.?\d*'), '');

    // Remove directional suffixes for the search, but keep highway name
    cleaned = cleaned.replaceAll(' Southbound', '');
    cleaned = cleaned.replaceAll(' Northbound', '');
    cleaned = cleaned.replaceAll(' Eastbound', '');
    cleaned = cleaned.replaceAll(' Westbound', '');

    // Add state context for South Dakota highways
    if (cleaned.contains('SD-') || cleaned.contains('I-29') || cleaned.contains('I-90')) {
      cleaned = '$cleaned, South Dakota, USA';
    }

    // Clean up extra spaces
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();

    return cleaned;
  }

  // Try alternate search strategies
  Future<Map<String, double>?> _tryAlternateSearch(String location) async {
    debugPrint('   🔄 Trying alternate search...');

    // Extract just the highway name
    RegExp highwayPattern = RegExp(r'(I-\d+|SD-\d+|US-\d+)');
    Match? match = highwayPattern.firstMatch(location);

    if (match != null) {
      String highway = match.group(0)!;
      String searchQuery = '$highway, South Dakota, USA';

      debugPrint('   🔄 Alternate query: "$searchQuery"');

      try {
        String url = 'https://nominatim.openstreetmap.org/search'
            '?q=${Uri.encodeComponent(searchQuery)}'
            '&format=json'
            '&limit=1'
            '&countrycodes=us';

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
        debugPrint('   ❌ Alternate search failed: $e');
      }
    }

    return null;
  }

  // ═══════════════════════════════════════════════════
  // 📤 GET DATA FOR NEXT SCREEN
  // ═══════════════════════════════════════════════════
  Map<String, dynamic> getRouteDataForNavigation() {
    return {
      'routeSegments': routeSegments.toList(),
      'startLocation': startLocation.value,
      'endLocation': endLocation.value,
      'permitType': permitType.value,
      'routeWithCoordinates': routeWithCoordinates.toList(),  // ✅ Include coordinates
    };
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
                                ? AppColors.orange.withOpacity(0.6)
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
                          '🌍 Getting coordinates...',
                          style: TextStyle(color: Colors.yellow, fontSize: 14.sp),
                        ),
                      )
                          : SizedBox.shrink()),

                      // Extracted Data List
                      Obx(() => Container(
                        width: double.infinity,
                        constraints: BoxConstraints(minHeight: 246.h),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border(
                              left: BorderSide(color: Color(0xFF1A2332), width: 3)),
                        ),
                        padding: EdgeInsets.all(15.w),
                        child: controller.routeSegments.isEmpty &&
                            controller.startLocation.isEmpty
                            ? Center(
                            child: Text('No directions extracted yet',
                                style: TextStyle(color: Colors.grey)))
                            : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (controller.startLocation.isNotEmpty)
                              Text('Start: ${controller.startLocation}',
                                  style: TextStyle(
                                      fontSize: 16.sp,
                                      fontWeight: FontWeight.bold)),
                            ...controller.routeSegments
                                .asMap()
                                .entries
                                .map((e) => Padding(
                              padding: EdgeInsets.only(top: 8.h),
                              child: Text('${e.key + 1}. ${e.value}',
                                  style: TextStyle(fontSize: 16.sp)),
                            )),
                            if (controller.endLocation.isNotEmpty)
                              Padding(
                                padding: EdgeInsets.only(top: 8.h),
                                child: Text(
                                    'End: ${controller.endLocation}',
                                    style: TextStyle(
                                        fontSize: 16.sp,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.red)),
                              ),
                          ],
                        ),
                      )),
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
                                      ? AppColors.orange.withOpacity(0.6)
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
//```
//
//---
//
//**Terminal Output dekhbe:**
//```
//═══════════════════════════════════════════════════
//🌍 GEOCODING LOCATIONS TO LAT/LNG...
//═══════════════════════════════════════════════════
//📍 Locations to geocode: 5
//
//🔍 Geocoding 1/5: "I-29 Southbound at MP Roberts 252.65"
//🌐 Search query: "I-29, South Dakota, USA"
//✅ Found: 45.4231, -96.8574
//
//🔍 Geocoding 2/5: "I-90 Eastbound"
//🌐 Search query: "I-90, South Dakota, USA"
//✅ Found: 43.7294, -99.3465
//
//🔍 Geocoding 3/5: "SD-11 Southbound"
//🌐 Search query: "SD-11, South Dakota, USA"
//✅ Found: 43.5832, -96.7284
//
//🔍 Geocoding 4/5: "SD-42 Eastbound"
//🌐 Search query: "SD-42, South Dakota, USA"
//✅ Found: 43.5461, -96.7312
//
//═══════════════════════════════════════════════════
//✅ GEOCODING COMPLETE
//═══════════════════════════════════════════════════
//📍 Total locations with coordinates: 4
//
//📍 I-29 Southbound at MP Roberts 252.65
//LAT: 45.4231
//LNG: -96.8574
//
//📍 I-90 Eastbound
//LAT: 43.7294
//LNG: -99.3465
//...
//
//
























// import 'dart:async';
// import 'dart:convert';
// import 'dart:io';
// import 'package:file_picker/file_picker.dart';
// import 'package:flutter/material.dart';
// import 'package:flutter_screenutil/flutter_screenutil.dart';
// import 'package:flutter_svg/svg.dart';
// import 'package:get/get.dart';
// import 'package:http/http.dart' as http;
// import 'package:right_routes/core/routes/all_routes.dart';
// import 'package:right_routes/global_widgets/custom_navbar.dart';
// import 'package:right_routes/utils/assets_manager.dart';
// import 'package:right_routes/utils/colors.dart';
// import '../../../../core/constants/services/auth_service.dart';
//
// // ========== CONTROLLER ==========
// class ImportYourPermitController extends GetxController {
//   RxBool isLoading = false.obs;
//   RxString permitType = ''.obs;
//   RxString startLocation = ''.obs;
//   RxString endLocation = ''.obs;
//   RxList<String> routeSegments = <String>[].obs;
//   RxString extractedFilename = ''.obs;
//
//   static const String API_URL = 'http://10.10.7.64:8001/api/ocr/extract';
//
//   Future<void> pickAndProcessPDF() async {
//     try {
//       FilePickerResult? result = await FilePicker.platform.pickFiles(
//         type: FileType.custom,
//         allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg'],
//         allowMultiple: false,
//       );
//
//       if (result != null && result.files.isNotEmpty) {
//         PlatformFile file = result.files.first;
//         if (file.path != null) {
//           isLoading.value = true;
//           await uploadAndExtract(file.path!, file.name);
//         }
//       }
//     } catch (e) {
//       Get.snackbar('Error', 'Failed to pick file: $e', backgroundColor: Colors.red, colorText: Colors.white);
//     } finally {
//       isLoading.value = false;
//     }
//   }
//
//   Future<void> uploadAndExtract(String filePath, String fileName) async {
//     try {
//       final uri = Uri.parse(API_URL);
//       var request = http.MultipartRequest('POST', uri);
//       request.files.add(await http.MultipartFile.fromPath('file', filePath, filename: fileName));
//
//       String? accessToken = await AuthService.getAccessToken();
//       request.headers.addAll({
//         'Accept': 'application/json',
//         if (accessToken != null) 'Authorization': 'Bearer $accessToken',
//       });
//
//       var streamedResponse = await request.send().timeout(Duration(seconds: 60));
//       var response = await http.Response.fromStream(streamedResponse);
//
//       if (response.statusCode == 200) {
//         var jsonResponse = json.decode(response.body);
//         if (jsonResponse['success'] == true) {
//           _processSuccessResponse(jsonResponse);
//         } else {
//           Get.snackbar('Error', jsonResponse['message'] ?? 'Extraction failed', backgroundColor: Colors.red, colorText: Colors.white);
//         }
//       } else {
//         Get.snackbar('Error', 'Server Error: ${response.statusCode}', backgroundColor: Colors.red, colorText: Colors.white);
//       }
//     } catch (e) {
//       Get.snackbar('Error', 'Failed to connect: $e', backgroundColor: Colors.red, colorText: Colors.white);
//     }
//   }
//
//   void _processSuccessResponse(Map<String, dynamic> response) {
//     var routeInfo = response['route_information'];
//     if (routeInfo != null) {
//       permitType.value = routeInfo['permit_type'] ?? '';
//       startLocation.value = routeInfo['start_location'] ?? '';
//       endLocation.value = routeInfo['end_location'] ?? '';
//
//       List<dynamic> segments = routeInfo['route_segments'] ?? [];
//       routeSegments.clear();
//       for (var segment in segments) {
//         routeSegments.add(segment.toString());
//       }
//       extractedFilename.value = response['filename'] ?? '';
//       Get.snackbar('Success', 'Directions extracted successfully!', backgroundColor: Colors.green, colorText: Colors.white);
//     }
//   }
// }
//
// // ========== SCREEN ==========
// class ImportYourPermit extends StatelessWidget {
//   const ImportYourPermit({super.key});
//
//   @override
//   Widget build(BuildContext context) {
//     final controller = Get.put(ImportYourPermitController());
//
//     return Scaffold(
//       body: Container(
//         width: double.infinity,
//         height: double.infinity,
//         decoration: BoxDecoration(
//           image: DecorationImage(
//             image: AssetImage(ImageManager.mapBackground),
//             fit: BoxFit.cover,
//           ),
//         ),
//         child: SafeArea(
//           child: Column(
//             children: [
//               SizedBox(height: 20.h),
//               Center(
//                 child: Container(
//                   width: 225.w,
//                   height: 112.h,
//                   decoration: BoxDecoration(
//                     image: DecorationImage(
//                       image: AssetImage(ImageManager.splashScreenLogo),
//                       fit: BoxFit.contain,
//                     ),
//                   ),
//                 ),
//               ),
//               SizedBox(height: 29.h),
//               Expanded(
//                 child: SingleChildScrollView(
//                   padding: EdgeInsets.symmetric(horizontal: 19.w),
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       Row(
//                         mainAxisAlignment: MainAxisAlignment.center,
//                         children: [
//                           Text(
//                             'IMPORT YOUR PERMIT',
//                             style: TextStyle(
//                               color: Colors.white,
//                               fontSize: 32.sp,
//                               fontFamily: 'League Gothic',
//                               fontWeight: FontWeight.w400,
//                               height: 0.88,
//                             ),
//                           ),
//                           SizedBox(width: 4.w),
//                           SvgPicture.asset("assets/icons/Question-Box-gray.svg", width: 18.w, height: 18.h),
//                         ],
//                       ),
//                       SizedBox(height: 10.h),
//                       Text(
//                         'Tap Import to select your permit PDF/Image. Directions will appear below.',
//                         style: TextStyle(color: Colors.white, fontSize: 18.sp, fontFamily: 'Lato', fontWeight: FontWeight.w500),
//                       ),
//                       SizedBox(height: 22.h),
//
//                       // Import Button
//                       Obx(() => GestureDetector(
//                         onTap: controller.isLoading.value ? null : () => controller.pickAndProcessPDF(),
//                         child: Container(
//                           width: 80.w,
//                           height: 30.h,
//                           decoration: BoxDecoration(
//                             color: controller.isLoading.value ? AppColors.orange.withOpacity(0.6) : AppColors.orange,
//                             borderRadius: BorderRadius.circular(5.r),
//                           ),
//                           child: Center(
//                             child: controller.isLoading.value
//                                 ? SizedBox(width: 14.w, height: 14.h, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
//                                 : Text('Import', style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w700, color: Colors.white)),
//                           ),
//                         ),
//                       )),
//
//                       SizedBox(height: 15.h),
//
//                       // Extracted Data List
//                       Obx(() => Container(
//                         width: double.infinity,
//                         constraints: BoxConstraints(minHeight: 246.h),
//                         decoration: BoxDecoration(
//                           color: Colors.white,
//                           border: Border(left: BorderSide(color: Color(0xFF1A2332), width: 3)),
//                         ),
//                         padding: EdgeInsets.all(15.w),
//                         child: controller.routeSegments.isEmpty && controller.startLocation.isEmpty
//                             ? Center(child: Text('No directions extracted yet', style: TextStyle(color: Colors.grey)))
//                             : Column(
//                           crossAxisAlignment: CrossAxisAlignment.start,
//                           children: [
//                             if(controller.startLocation.isNotEmpty) Text('Start: ${controller.startLocation}', style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold)),
//                             ...controller.routeSegments.asMap().entries.map((e) => Padding(
//                               padding: EdgeInsets.only(top: 8.h),
//                               child: Text('${e.key + 1}. ${e.value}', style: TextStyle(fontSize: 16.sp)),
//                             )),
//                             if(controller.endLocation.isNotEmpty) Padding(
//                               padding: EdgeInsets.only(top: 8.h),
//                               child: Text('End: ${controller.endLocation}', style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold, color: Colors.red)),
//                             ),
//                           ],
//                         ),
//                       )),
//                       SizedBox(height: 13.h),
//
//                       // Bottom Buttons
//                       Row(
//                         mainAxisAlignment: MainAxisAlignment.spaceBetween,
//                         children: [
//                           GestureDetector(
//                             onTap: () => Get.back(),
//                             child: Container(
//                               width: 70.w, height: 30.h,
//                               decoration: BoxDecoration(color: AppColors.orange, borderRadius: BorderRadius.circular(5.r)),
//                               child: Center(child: Text('Back', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
//                             ),
//                           ),
//
//                           // Continue Button -> Goes to Confirm Route
//                           GestureDetector(
//                             onTap: () {
//                               // PASS DATA TO NEXT SCREEN
//                               Get.toNamed(
//                                 AppRoutes.editConfirmStartYourRoute,
//                                 arguments: {
//                                   'routeSegments': controller.routeSegments.toList(),
//                                   'startLocation': controller.startLocation.value,
//                                   'endLocation': controller.endLocation.value,
//                                   'permitType': controller.permitType.value,
//                                 },
//                               );
//                             },
//                             child: Container(
//                               width: 90.w, height: 30.h,
//                               decoration: BoxDecoration(color: AppColors.orange, borderRadius: BorderRadius.circular(8.r)),
//                               child: Center(child: Text('Continue', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
//                             ),
//                           ),
//                         ],
//                       ),
//                     ],
//                   ),
//                 ),
//               ),
//             ],
//           ),
//         ),
//       ),
//       bottomNavigationBar: CustomNavbar(),
//     );
//   }
// }
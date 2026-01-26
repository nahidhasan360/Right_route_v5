import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/svg.dart';
import 'package:get/get.dart';
import 'package:right_routes/core/routes/all_routes.dart';
import 'package:right_routes/global_widgets/custom_navbar.dart';
import 'package:right_routes/utils/assets_manager.dart';
import 'package:right_routes/utils/colors.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import '../../../../core/constants/services/auth_service.dart';

// ========== CONTROLLER ==========
class ImportYourPermitController extends GetxController {
  RxBool isLoading = false.obs;
  RxString permitType = ''.obs;
  RxString startLocation = ''.obs;
  RxString endLocation = ''.obs;
  RxList<String> routeSegments = <String>[].obs;
  RxString extractedFilename = ''.obs;

  // ✅ NEW API ENDPOINT (Hardcoded for simplicity)
  static const String API_URL = 'http://10.10.7.64:8001/api/ocr/extract';

  // ========== Get Authentication Token ==========
  Future<String?> _getAuthToken() async {
    try {
      print('');
      print('═══════════════════════════════════════════════════');
      print('🔍 TOKEN RETRIEVAL DEBUG');
      print('═══════════════════════════════════════════════════');

      // ✅ Try Access Token First
      String? accessToken = await AuthService.getAccessToken();

      if (accessToken != null && accessToken.isNotEmpty) {
        print('✅ Access Token Found!');
        print('📏 Length: ${accessToken.length} chars');
        print('🔤 First 30 chars: ${accessToken.substring(0, accessToken.length > 30 ? 30 : accessToken.length)}...');

        // Detect token type
        bool isJWT = accessToken.contains('.') && accessToken.split('.').length == 3;
        print('🔍 Token Type: ${isJWT ? "JWT (3 parts) - Use Bearer" : "Simple String (40 chars) - Use Token"}');
        print('═══════════════════════════════════════════════════');
        return accessToken;
      }

      print('⚠️ Access Token NOT found, checking Email Token...');

      // ✅ Fallback to Email Token
      String? emailToken = await AuthService.getEmailToken();

      if (emailToken != null && emailToken.isNotEmpty) {
        print('✅ Email Token Found (fallback)!');
        print('📏 Length: ${emailToken.length} chars');
        print('═══════════════════════════════════════════════════');
        return emailToken;
      }

      print('❌ NO TOKEN FOUND!');
      print('💡 User needs to login');
      print('═══════════════════════════════════════════════════');
      return null;
    } catch (e) {
      print('❌ Token Retrieval Error: $e');
      print('═══════════════════════════════════════════════════');
      return null;
    }
  }

  // ========== Check Authentication Status ==========
  Future<bool> _checkAuthentication() async {
    print('');
    print('🔐 Checking Authentication...');

    bool isLoggedIn = AuthService.isLoggedIn();
    print('📊 Login Status: $isLoggedIn');

    if (!isLoggedIn) {
      print('❌ User not logged in');
      _showErrorSnackbar('Please login to import permits.');
      Get.toNamed(AppRoutes.enterEmailScreen);
      return false;
    }

    String? token = await AuthService.getAccessToken();

    if (token == null || token.isEmpty) {
      print('❌ Token missing or empty');
      _showErrorSnackbar('Session expired. Please login again.');
      await AuthService.logout();
      Get.offAllNamed(AppRoutes.enterEmailScreen);
      return false;
    }

    print('✅ Authentication check PASSED');
    return true;
  }

  // ========== Pick and Process File ==========
  Future<void> pickAndProcessPDF() async {
    try {
      print('');
      print('═══════════════════════════════════════════════════');
      print('📁 FILE PICKER STARTING');
      print('═══════════════════════════════════════════════════');

      bool isAuthenticated = await _checkAuthentication();
      if (!isAuthenticated) {
        print('⛔ Authentication failed, stopping...');
        return;
      }

      print('📂 Opening file picker...');
      print('📋 Allowed: pdf, png, jpg, jpeg');

      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg'],
        allowMultiple: false,
      );

      if (result != null && result.files.isNotEmpty) {
        PlatformFile file = result.files.first;

        print('✅ File selected!');
        print('📄 Name: ${file.name}');
        print('📏 Size: ${file.size} bytes (${(file.size / 1024).toStringAsFixed(2)} KB)');
        print('📂 Extension: ${file.extension}');

        if (file.path != null) {
          print('📍 Path: ${file.path}');
          isLoading.value = true;
          await uploadAndExtract(file.path!, file.name);
        } else {
          print('❌ File path is null!');
          _showErrorSnackbar('Could not access file path');
        }
      } else {
        print('⚠️ No file selected (user cancelled)');
      }

      print('═══════════════════════════════════════════════════');
    } catch (e) {
      print('❌ File Picker Error: $e');
      print('❌ Error Type: ${e.runtimeType}');
      _showErrorSnackbar('Failed to pick file: ${e.toString()}');
    } finally {
      isLoading.value = false;
    }
  }

  // ========== Upload File and Extract Directions ==========
  Future<void> uploadAndExtract(String filePath, String fileName) async {
    try {
      print('');
      print('═══════════════════════════════════════════════════');
      print('🚀 UPLOAD & EXTRACT STARTING');
      print('═══════════════════════════════════════════════════');

      // ✅ NEW API ENDPOINT
      final uri = Uri.parse(API_URL);

      print('📍 API URL: $API_URL');
      print('📁 File Name: $fileName');
      print('📂 File Path: $filePath');
      print('📏 File Extension: ${fileName.split('.').last}');

      // ========== CREATE MULTIPART REQUEST ==========
      print('');
      print('📦 Creating multipart request...');
      var request = http.MultipartRequest('POST', uri);

      // ========== ADD FILE ==========
      print('📎 Adding file to request...');
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          filePath,
          filename: fileName,
        ),
      );
      print('✅ File added: key="file", filename="$fileName"');

      // ========== GET TOKEN ==========
      String? authToken = await _getAuthToken();

      // ========== ADD HEADERS ==========
      print('');
      print('📋 Setting up headers...');

      // ✅ JWT TOKEN = Use Bearer
      request.headers.addAll({
        'Accept': 'application/json',
        if (authToken != null) 'Authorization': 'Bearer $authToken',
      });

      print('📋 Headers:');
      print('   - Accept: application/json');
      if (authToken != null) {
        bool isJWT = authToken.contains('.') && authToken.split('.').length == 3;
        print('   - Authorization: ${isJWT ? "Bearer" : "Token"} ${authToken.substring(0, 20)}...');
        print('');
        print('🔑 Using ${isJWT ? "Bearer" : "Token"} format (Auto-detected)');
      } else {
        print('   - Authorization: NOT SET (no token)');
      }

      // ========== SEND REQUEST ==========
      print('');
      print('📤 Sending request...');
      print('⏱️ Timeout: 60 seconds');

      var streamedResponse = await request.send().timeout(
        Duration(seconds: 60),
        onTimeout: () {
          throw TimeoutException('Request timeout after 60 seconds');
        },
      );

      var response = await http.Response.fromStream(streamedResponse);

      print('');
      print('📥 RESPONSE RECEIVED');
      print('═══════════════════════════════════════════════════');
      print('📊 Status Code: ${response.statusCode}');
      print('📄 Response Body:');
      print(response.body);
      print('═══════════════════════════════════════════════════');

      // ========== HANDLE RESPONSE ==========
      if (response.statusCode == 200) {
        print('✅ SUCCESS! Status 200');
        var jsonResponse = json.decode(response.body);

        if (jsonResponse['success'] == true) {
          print('✅ Extraction successful!');
          _processSuccessResponse(jsonResponse);
        } else {
          print('⚠️ Success=false in response');
          _showErrorSnackbar('Extraction failed: ${jsonResponse['message'] ?? 'Unknown error'}');
        }

      } else if (response.statusCode == 401) {
        print('❌ 401 UNAUTHORIZED');
        print('🔍 Possible reasons:');
        print('   1. Token expired');
        print('   2. Token invalid');
        print('   3. Wrong token format');

        bool isLoggedIn = AuthService.isLoggedIn();

        if (isLoggedIn) {
          _showErrorSnackbar('Session expired. Please login again.');
          await AuthService.logout();
          Get.offAllNamed(AppRoutes.enterEmailScreen);
        } else {
          _showErrorSnackbar('Please login to continue.');
          Get.toNamed(AppRoutes.enterEmailScreen);
        }

      } else if (response.statusCode == 415) {
        print('❌ 415 UNSUPPORTED MEDIA TYPE');
        print('🔍 Possible reasons:');
        print('   1. Backend does not accept this file type');
        print('   2. Missing additional field');
        print('   3. Content-Type header issue');
        print('');
        print('💡 File type: ${fileName.split('.').last}');

        try {
          var errorBody = json.decode(response.body);
          _showErrorSnackbar('Format error: ${errorBody['error'] ?? 'Invalid format'}');
        } catch (e) {
          _showErrorSnackbar('Format error: Invalid file format');
        }

      } else {
        print('❌ ERROR: Status ${response.statusCode}');
        _showErrorSnackbar('Server error: ${response.statusCode}');
      }

    } on SocketException catch (e) {
      print('');
      print('❌ SOCKET EXCEPTION (Network Error)');
      print('📡 Cannot connect to server');
      print('🔍 Check:');
      print('   1. Backend running at $API_URL?');
      print('   2. Correct IP address?');
      print('   3. Same WiFi network?');
      print('Error: $e');
      _showErrorSnackbar('Cannot connect to server');

    } on TimeoutException catch (e) {
      print('');
      print('❌ TIMEOUT EXCEPTION');
      print('⏱️ Request took more than 60 seconds');
      print('Error: $e');
      _showErrorSnackbar('Request timeout - Server taking too long');

    } on http.ClientException catch (e) {
      print('');
      print('❌ CLIENT EXCEPTION');
      print('🌐 Network/HTTP error');
      print('Error: $e');
      _showErrorSnackbar('Network error - Check internet connection');

    } catch (e) {
      print('');
      print('❌ UNKNOWN ERROR');
      print('Type: ${e.runtimeType}');
      print('Error: $e');
      _showErrorSnackbar('Failed to extract: ${e.toString()}');
    }
  }

  // ========== Process Success Response ==========
  void _processSuccessResponse(Map<String, dynamic> response) {
    try {
      print('');
      print('🔄 Processing success response...');

      var routeInfo = response['route_information'];

      if (routeInfo != null) {
        print('✅ Route information found!');

        permitType.value = routeInfo['permit_type'] ?? '';
        print('📋 Permit Type: ${permitType.value}');

        startLocation.value = routeInfo['start_location'] ?? '';
        endLocation.value = routeInfo['end_location'] ?? '';
        print('📍 Start: ${startLocation.value}');
        print('📍 End: ${endLocation.value}');

        List<dynamic> segments = routeInfo['route_segments'] ?? [];
        print('🛣️ Route Segments: ${segments.length}');

        for (var segment in segments) {
          if (!routeSegments.contains(segment.toString())) {
            routeSegments.add(segment.toString());
            print('   - $segment');
          }
        }

        extractedFilename.value = response['filename'] ?? '';
        print('📄 Extracted Filename: ${extractedFilename.value}');

        _showSuccessSnackbar('Directions extracted successfully!');
        print('✅ Processing complete!');
      } else {
        print('⚠️ No route_information in response');
        _showErrorSnackbar('No route information found in permit');
      }
    } catch (e) {
      print('❌ Error processing response: $e');
      _showErrorSnackbar('Failed to process extracted data');
    }
  }

  // ========== Clear All Data ==========
  void clearAllData() {
    routeSegments.clear();
    permitType.value = '';
    startLocation.value = '';
    endLocation.value = '';
    extractedFilename.value = '';
    print('🗑️ All data cleared');
  }

  // ========== Show Success Snackbar ==========
  void _showSuccessSnackbar(String message) {
    Get.snackbar(
      '✅ Success',
      message,
      backgroundColor: Colors.green,
      colorText: Colors.white,
      snackPosition: SnackPosition.TOP,
      duration: Duration(seconds: 3),
      margin: EdgeInsets.all(10),
    );
  }

  // ========== Show Error Snackbar ==========
  void _showErrorSnackbar(String message) {
    Get.snackbar(
      '❌ Error',
      message,
      backgroundColor: Colors.red,
      colorText: Colors.white,
      snackPosition: SnackPosition.TOP,
      duration: Duration(seconds: 4),
      margin: EdgeInsets.all(10),
    );
  }

  @override
  void onClose() {
    clearAllData();
    super.onClose();
  }
}

// ========== SCREEN ==========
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
              SizedBox(height: 20),
              Center(
                child: Container(
                  width: 225,
                  height: 112,
                  decoration: BoxDecoration(
                    image: DecorationImage(
                      image: AssetImage(ImageManager.splashScreenLogo),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
              SizedBox(height: 29),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(left: 19, right: 19, bottom: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'IMPORT YOUR PERMIT',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 32,
                              fontFamily: 'League Gothic',
                              fontWeight: FontWeight.w400,
                              height: 0.88,
                            ),
                          ),
                          SizedBox(width: 4),
                          GestureDetector(
                            onTap: () => showImportPermitInfoDialog(context),
                            child: SvgPicture.asset(
                              "assets/icons/Question-Box-gray.svg",
                              width: 18,
                              height: 18,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 10),
                      Text(
                        'Tap the Import button and select your permit from whatever storage location it is sitting in.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontFamily: 'Lato',
                          fontWeight: FontWeight.w500,
                          height: 1.44,
                        ),
                      ),
                      Text(
                        'When selected, tap Open to start the extraction. It will take a few seconds for your directions to appear below.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontFamily: 'Lato',
                          fontWeight: FontWeight.w500,
                          height: 1.44,
                        ),
                      ),
                      Text(
                        'Edit as needed or import another permit before tapping Continue.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontFamily: 'Lato',
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(height: 22),
                      Obx(() => GestureDetector(
                        onTap: controller.isLoading.value
                            ? null
                            : () => controller.pickAndProcessPDF(),
                        child: Container(
                          width: 67,
                          height: 24,
                          decoration: BoxDecoration(
                            color: controller.isLoading.value
                                ? AppColors.orange.withOpacity(0.6)
                                : AppColors.orange,
                            borderRadius: BorderRadius.circular(5.r),
                          ),
                          child: Center(
                            child: controller.isLoading.value
                                ? SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor:
                                AlwaysStoppedAnimation<Color>(
                                    Colors.white),
                              ),
                            )
                                : Text(
                              'Import',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      )),
                      SizedBox(height: 15),
                      Obx(() => controller.permitType.value.isNotEmpty
                          ? Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.orange,
                            borderRadius: BorderRadius.circular(5.r),
                          ),
                          child: Text(
                            '📋 ${controller.permitType.value}',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              fontFamily: 'Lato',
                            ),
                          ),
                        ),
                      )
                          : SizedBox.shrink()),
                      Obx(() => Container(
                        width: double.infinity,
                        constraints: BoxConstraints(minHeight: 246),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border(
                            left: BorderSide(
                                color: Color(0xFF1A2332), width: 3),
                          ),
                        ),
                        padding: EdgeInsets.only(
                            left: 15, top: 17, bottom: 12, right: 16),
                        child: controller.routeSegments.isEmpty
                            ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.upload_file,
                                  size: 48, color: Colors.grey[400]),
                              SizedBox(height: 12),
                              Text(
                                'No directions extracted yet',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.grey[700],
                                  fontSize: 16,
                                  fontFamily: 'Lato',
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Tap Import to select a permit',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.grey[500],
                                  fontSize: 14,
                                  fontFamily: 'Lato',
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        )
                            : Column(
                          crossAxisAlignment:
                          CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (controller.startLocation.value
                                .isNotEmpty) ...[
                              Row(
                                children: [
                                  Icon(Icons.location_on,
                                      size: 16, color: Colors.green),
                                  SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Start: ${controller.startLocation.value}',
                                      style: TextStyle(
                                        color: const Color(0xFF141414),
                                        fontSize: 16,
                                        fontFamily: 'Lato',
                                        fontWeight: FontWeight.w700,
                                        height: 1.40,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 8),
                            ],
                            ...controller.routeSegments
                                .asMap()
                                .entries
                                .map((entry) {
                              int index = entry.key;
                              String segment = entry.value;
                              return Padding(
                                padding: const EdgeInsets.only(
                                    bottom: 8, left: 8),
                                child: Row(
                                  crossAxisAlignment:
                                  CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${index + 1}.',
                                      style: TextStyle(
                                        color: const Color(0xFF141414),
                                        fontSize: 18,
                                        fontFamily: 'Lato',
                                        fontWeight: FontWeight.w600,
                                        height: 1.40,
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        segment,
                                        style: TextStyle(
                                          color: const Color(
                                              0xFF141414),
                                          fontSize: 18,
                                          fontFamily: 'Lato',
                                          fontWeight: FontWeight.w500,
                                          height: 1.40,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                            if (controller.endLocation.value
                                .isNotEmpty) ...[
                              SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(Icons.location_on,
                                      size: 16, color: Colors.red),
                                  SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'End: ${controller.endLocation.value}',
                                      style: TextStyle(
                                        color: const Color(0xFF141414),
                                        fontSize: 16,
                                        fontFamily: 'Lato',
                                        fontWeight: FontWeight.w700,
                                        height: 1.40,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      )),
                      SizedBox(height: 13),
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () => Get.back(),
                            child: Container(
                              width: 57,
                              height: 24,
                              decoration: BoxDecoration(
                                color: AppColors.orange,
                                borderRadius: BorderRadius.circular(5.r),
                              ),
                              child: Center(
                                child: Text(
                                  'Back',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Spacer(),

                          // ✅ UPDATED CONTINUE BUTTON - Passes data to Confirm Route
                          GestureDetector(
                            onTap: () {
                              // Pass extracted data to Confirm Route screen
                              Get.toNamed(
                                AppRoutes.editConfirmStartYourRoute,
                                arguments: {
                                  'routeSegments': controller.routeSegments.toList(),
                                  'startLocation': controller.startLocation.value,
                                  'endLocation': controller.endLocation.value,
                                  'permitType': controller.permitType.value,
                                },
                              );

                              print('');
                              print('📤 PASSING DATA TO CONFIRM ROUTE:');
                              print('   ✅ Route Segments: ${controller.routeSegments.length}');
                              print('   ✅ Permit Type: ${controller.permitType.value}');
                              print('   ✅ Start: ${controller.startLocation.value}');
                              print('   ✅ End: ${controller.endLocation.value}');
                            },
                            child: Container(
                              width: 76,
                              height: 24,
                              decoration: BoxDecoration(
                                color: AppColors.orange,
                                borderRadius: BorderRadius.circular(8.r),
                              ),
                              child: Center(
                                child: Text(
                                  'Continue',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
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
      bottomNavigationBar: SafeArea(
        child: CustomNavbar(),
      ),

    );
  }
}

void showImportPermitInfoDialog(BuildContext context) {
  showDialog(
    context: context,
    barrierDismissible: true,
    builder: (context) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.symmetric(horizontal: 16),
        child: Container(
          width: MediaQuery.of(context).size.width,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.6,
          ),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.medGray),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    SvgPicture.asset("assets/icons/Import_white.svg",
                        width: 29, height: 29),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: SvgPicture.asset(
                          "assets/icons/Close-X-Circle.svg",
                          width: 30,
                          height: 30),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'To use this option, your permit must be imported from your device storage or online storage such as iCloud, Google Drive or DropBox. The permit cannot be imported directly from your email attachment.\n\nYou can import multiple permits one at at time. Each permit must be processed and directions appear in the editing text field before importing the next.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontFamily: 'Lato',
                    fontWeight: FontWeight.w500,
                    height: 1.44,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
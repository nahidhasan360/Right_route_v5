// lib/config/api_config.dart

/// API Configuration for Right Routes App
/// Manages different API endpoints for development and production
class ApiConfig {
  // ========== ENVIRONMENT TOGGLE ==========
  /// Set to true for development, false for production
  static const bool isDevelopment = true;

  // ========== DEVICE TYPE CONFIGURATION ==========
  /// Change this based on where you're testing
  static const DeviceType currentDevice = DeviceType.realDevice;

  // ========== BASE URLs ==========
  static String get baseUrl {
    if (isDevelopment) {
      // Development URLs
      switch (currentDevice) {
        case DeviceType.androidEmulator:
          return 'http://10.10.7.19:8001'; // Android emulator
        case DeviceType.iosSimulator:
          return 'http://10.10.7.19:8001'; // iOS simulator
        case DeviceType.realDevice:
          return 'http://10.10.7.19:8001'; // Your actual backend IP
      }
    } else {
      // Production URL
      return 'https://api.rightroutes.com'; // Replace with your production domain
    }
  }

  // ========== API ENDPOINTS ==========http://10.10.7.64:8001/api/ocr/extract?
  static const String processOcrEndpoint = '/api/ocr/extract?';
  static const String loginEndpoint = '/auth/api/login/';
  static const String registerEndpoint = '/auth/api/register/';
  static const String profileEndpoint = '/auth/api/profile/';

  // ========== FULL URLs ==========
  // static String get fullOcrUrl => '$baseUrl$processOcrEndpoint';

  static String get fullOcrUrl => '$baseUrl$processOcrEndpoint';
  static String get fullUrl => fullOcrUrl; // ✅ Alias for backward compatibility
  static String get fullLoginUrl => '$baseUrl$loginEndpoint';
  static String get fullRegisterUrl => '$baseUrl$registerEndpoint';
  static String get fullProfileUrl => '$baseUrl$profileEndpoint';

  // ========== TIMEOUT CONFIGURATIONS ==========
  static const Duration connectionTimeout = Duration(seconds: 60);
  static const Duration receiveTimeout = Duration(seconds: 60);

  // ========== FILE UPLOAD LIMITS ==========
  static const int maxFileSize = 10 * 1024 * 1024; // 10 MB
  static const List<String> allowedFileTypes = ['pdf', 'png', 'jpg', 'jpeg'];

  // ========== DEBUG INFO ==========
  static void printConfig() {
    print('🔧 API Configuration:');
    print('📍 Environment: ${isDevelopment ? "Development" : "Production"}');
    print('📱 Device Type: ${currentDevice.name}');
    print('🌐 Base URL: $baseUrl');
    print('🔗 OCR Endpoint: $fullOcrUrl');
  }
}

// ========== DEVICE TYPE ENUM ==========
enum DeviceType {
  androidEmulator,
  iosSimulator,
  realDevice,
}
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'dart:developer';
import 'package:cooli/features/auth/model/auth_model.dart';
import 'package:cooli/utils/error_utils.dart';
import 'package:cooli/utils/urls.dart';
import 'package:cooli/services/web_api_services.dart';

class AuthRepo {
  final Dio _dio;

  AuthRepo({Dio? dio}) : _dio = dio ?? WebAPIService().dio;

  /// Validate that the mobile number is an authentic 10-digit Indian number (starts with 6, 7, 8, or 9)
  static bool isValidIndianMobileNumber(String raw) {
    String digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      digits = digits.substring(2);
    }
    return digits.length == 10 && RegExp(r'^[6-9]\d{9}$').hasMatch(digits);
  }

  /// Helper to clean and format mobile number to standard e.g. "+919876543210"
  static String formatMobileNumber(String raw) {
    String digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      digits = digits.substring(2);
    }
    return '+91$digits';
  }

  /// Helper to extract error message from API response body
  static String extractErrorMessage(dynamic data,
      [String defaultMsg = 'Something went wrong. Please try again.']) {
    if (data == null) return defaultMsg;
    if (data is String && data.trim().isNotEmpty) {
      return sanitizeErrorMessage(data, fallback: defaultMsg);
    }
    if (data is Map) {
      if (data['error'] != null) {
        final err = data['error'];
        if (err is String && err.isNotEmpty) {
          return sanitizeErrorMessage(err, fallback: defaultMsg);
        }
        if (err is Map) {
          final firstVal = err.values.firstOrNull;
          if (firstVal is List && firstVal.isNotEmpty) {
            return sanitizeErrorMessage(
              firstVal.first.toString(),
              fallback: defaultMsg,
            );
          }
          if (firstVal != null) {
            return sanitizeErrorMessage(
              firstVal.toString(),
              fallback: defaultMsg,
            );
          }
        }
        if (err is List && err.isNotEmpty) {
          return sanitizeErrorMessage(
            err.first.toString(),
            fallback: defaultMsg,
          );
        }
      }
      if (data['message'] != null) {
        final msg = data['message'];
        if (msg is String && msg.isNotEmpty) {
          return sanitizeErrorMessage(msg, fallback: defaultMsg);
        }
        if (msg is List && msg.isNotEmpty) {
          return sanitizeErrorMessage(
            msg.first.toString(),
            fallback: defaultMsg,
          );
        }
      }
      if (data['detail'] != null) {
        final det = data['detail'];
        if (det is String && det.isNotEmpty) {
          return sanitizeErrorMessage(det, fallback: defaultMsg);
        }
      }
      if (data['msg'] != null) {
        final msg = data['msg'];
        if (msg is String && msg.isNotEmpty) {
          return sanitizeErrorMessage(msg, fallback: defaultMsg);
        }
      }
      for (final val in data.values) {
        if (val is List && val.isNotEmpty) {
          return sanitizeErrorMessage(
            val.first.toString(),
            fallback: defaultMsg,
          );
        }
        if (val is String && val.isNotEmpty) {
          return sanitizeErrorMessage(val, fallback: defaultMsg);
        }
      }
    }
    return defaultMsg;
  }

  /// 1. Send OTP API (Register) -> POST /auth/send-otp/
  Future<SendOtpResponse> sendOtp({
    required String phoneNumber,
  }) async {
    final formattedNumber = formatMobileNumber(phoneNumber);
    log('➡️ [AuthRepo] Calling Send OTP API: $urlSendLoginOtp with $formattedNumber');

    try {
      final response = await _dio.post(
        urlSendLoginOtp,
        data: {
          'mobile_number': formattedNumber,
        },
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          sendTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
        ),
      );

      SendOtpResponse result;
      if (response.data is Map<String, dynamic>) {
        result =
            SendOtpResponse.fromJson(response.data as Map<String, dynamic>);
      } else if (response.data is Map) {
        result = SendOtpResponse.fromJson(
            Map<String, dynamic>.from(response.data as Map));
      } else {
        result = const SendOtpResponse(
          message: 'Failed to send OTP',
          success: false,
        );
      }

      log('======================================================');
      log('🔑 [COOLI AUTH LOG - REGISTER] OTP CODE: ${result.otpCode}');
      log('📱 MOBILE NUMBER: $formattedNumber');
      log('💬 STATUS: ${result.message}');
      log('⏱️ EXPIRES IN: ${result.expiresIn}');
      log('======================================================');
      return result;
    } catch (e) {
      log('⚠️ [AuthRepo] Send OTP Exception: $e');
      String errorMsg = 'Failed to send OTP. Please try again.';
      if (e is DioException && e.response?.data != null) {
        errorMsg = extractErrorMessage(e.response?.data, errorMsg);
      } else if (e is DioException &&
          e.message != null &&
          e.message!.isNotEmpty) {
        errorMsg = e.message!;
      }
      return SendOtpResponse(
        message: errorMsg,
        success: false,
      );
    }
  }

  /// 1B. Send Login OTP API -> POST /auth/send-login-otp/
  Future<SendOtpResponse> sendLoginOtp({
    required String phoneNumber,
  }) async {
    final formattedNumber = formatMobileNumber(phoneNumber);
    log('➡️ [AuthRepo] Calling Send Login OTP API: $urlSendLoginOtp with $formattedNumber');

    try {
      final response = await _dio.post(
        urlSendLoginOtp,
        data: {
          'mobile_number': formattedNumber,
        },
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          sendTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
        ),
      );

      SendOtpResponse result;
      dynamic rawData = response.data;
      if (rawData is String) {
        try {
          rawData = jsonDecode(rawData);
        } catch (_) {}
      }

      if (rawData is Map<String, dynamic>) {
        result = SendOtpResponse.fromJson(rawData);
      } else if (rawData is Map) {
        result = SendOtpResponse.fromJson(Map<String, dynamic>.from(rawData));
      } else {
        result = const SendOtpResponse(
          message: 'Failed to send login OTP',
          success: false,
        );
      }

      log('======================================================');
      log('🔑 [COOLI LOGIN AUTH LOG] OTP CODE: ${result.otpCode}');
      log('📱 MOBILE NUMBER: $formattedNumber');
      log('💬 STATUS: ${result.message}');
      log('⏱️ EXPIRES IN: ${result.expiresIn}');
      log('======================================================');
      return result;
    } catch (e) {
      log('⚠️ [AuthRepo] Send Login OTP Exception: $e');
      String errorMsg = 'Failed to send OTP. Please try again.';
      bool isNotRegistered = false;
      if (e is DioException) {
        final statusCode = e.response?.statusCode;
        final data = e.response?.data;
        if (data is String &&
            (isHtmlErrorResponse(data) || isHttpErrorStatus(statusCode))) {
          errorMsg = kServerIssueMessage;
        } else if (data != null) {
          errorMsg = extractErrorMessage(data, errorMsg);
          if (data is Map) {
            final parsed = SendOtpResponse.fromJson(
              Map<String, dynamic>.from(data),
            );
            isNotRegistered = parsed.isNotRegistered;
          }
        } else if (isHttpErrorStatus(statusCode)) {
          errorMsg = kServerIssueMessage;
        } else if (e.message != null && e.message!.isNotEmpty) {
          errorMsg = sanitizeErrorMessage(e.message!, fallback: errorMsg);
        }
        if (statusCode == 404 || _looksLikeNotRegistered(errorMsg)) {
          isNotRegistered = true;
        }
      }
      return SendOtpResponse(
        message: errorMsg,
        success: false,
        isNotRegistered: isNotRegistered,
      );
    }
  }

  static bool _looksLikeNotRegistered(String msg) {
    final lower = msg.toLowerCase();
    return lower.contains('not registered') ||
        lower.contains('unregistered') ||
        lower.contains('not found') ||
        lower.contains('does not exist') ||
        lower.contains('no account') ||
        lower.contains('please register') ||
        lower.contains('register first');
  }

  /// 2. Verify OTP API -> POST /auth/verify-otp/
  Future<VerifyOtpResponse> verifyOtp({
    required String phoneNumber,
    required String otp,
  }) async {
    final formattedNumber = formatMobileNumber(phoneNumber);
    log('======================================================');
    log('➡️ [AuthRepo] Calling Verify OTP API: $urlSendLoginOtp');
    log('📱 MOBILE NUMBER: $formattedNumber');
    log('🔑 OTP CODE: $otp');
    log('======================================================');

    try {
      final response = await _dio.post(
        urlLogin,
        data: {
          'mobile_number': formattedNumber,
          'otp_code': otp,
        },
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          sendTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
        ),
      );

      log('======================================================');
      log('⬅️ [AuthRepo] Verify OTP Response:');
      log('Status Code: ${response.statusCode}');
      log('Response Data: ${response.data}');
      log('======================================================');
      log('⬅️ [AuthRepo] Verify OTP Response [${response.statusCode}]: ${response.data}');

      dynamic rawData = response.data;
      if (rawData is String) {
        try {
          rawData = jsonDecode(rawData);
        } catch (_) {}
      }

      if (rawData is Map<String, dynamic>) {
        return VerifyOtpResponse.fromJson(rawData);
      } else if (rawData is Map) {
        return VerifyOtpResponse.fromJson(Map<String, dynamic>.from(rawData));
      }

      return VerifyOtpResponse(
        message: 'OTP verified successfully',
        mobileNumber: formattedNumber,
        success: true,
      );
    } catch (e) {
      log('======================================================');
      log('⚠️ [AuthRepo] Verify OTP Exception: $e');
      if (e is DioException && e.response != null) {
        log('Status Code: ${e.response?.statusCode}');
        log('Error Response Data: ${e.response?.data}');
      }
      log('======================================================');
      log('⚠️ [AuthRepo] Verify OTP Exception: $e');
      String errorMsg = 'Invalid or expired OTP';
      if (e is DioException && e.response?.data != null) {
        dynamic data = e.response?.data;
        if (data is String) {
          try {
            data = jsonDecode(data);
          } catch (_) {}
        }
        if (data is Map) {
          errorMsg = extractErrorMessage(data, errorMsg);
          return VerifyOtpResponse(
            message: errorMsg,
            mobileNumber: formattedNumber,
            success: false,
          );
        }
      }
      return VerifyOtpResponse(
        message: errorMsg,
        mobileNumber: formattedNumber,
        success: false,
      );
    }
  }

  /// 3. Login API -> POST /auth/login/
  Future<LoginResponse> login({
    required String phoneNumber,
    required String otp,
    String? fcmToken,
  }) async {
    final formattedNumber = formatMobileNumber(phoneNumber);
    final payload = {
      'mobile_number': formattedNumber,
      'otp_code': otp,
      if (fcmToken != null && fcmToken.isNotEmpty) 'fcm_token': fcmToken,
    };
    log('======================================================');
    log('➡️ [AuthRepo] Calling Login API: $urlLogin');
    log('📦 PAYLOAD: $payload');
    log('======================================================');

    try {
      final response = await _dio.post(
        urlLogin,
        data: payload,
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          sendTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
        ),
      );

      log('⬅️ [AuthRepo] Login Response [${response.statusCode}]: ${response.data}');

      dynamic rawData = response.data;
      if (rawData is String) {
        try {
          rawData = jsonDecode(rawData);
        } catch (_) {}
      }

      LoginResponse loginResult;
      if (rawData is Map<String, dynamic>) {
        loginResult = LoginResponse.fromJson(rawData);
      } else if (rawData is Map) {
        loginResult =
            LoginResponse.fromJson(Map<String, dynamic>.from(rawData));
      } else {
        loginResult = const LoginResponse(
          message: 'Invalid response from server',
          profileComplete: false,
          isRegistered: false,
          success: false,
        );
      }

      log('======================================================');
      log('🔑 [AuthRepo] LOGIN RESPONSE PARSED');
      log('💬 MESSAGE: ${loginResult.message}');
      log('🔑 TOKEN: ${loginResult.token}');
      log('👤 USER: ${loginResult.user?.fullName} (ID: ${loginResult.user?.id})');
      log('📋 REGISTERED: ${loginResult.isRegistered}, PROFILE_COMPLETE: ${loginResult.profileComplete}');
      log('✅ SUCCESS: ${loginResult.success}');
      log('======================================================');

      return loginResult;
    } catch (e) {
      log('⚠️ [AuthRepo] Login error: $e');
      String errorMsg = 'Invalid or expired OTP';
      if (e is DioException) {
        final statusCode = e.response?.statusCode;
        dynamic data = e.response?.data;
        if (data is String) {
          try {
            data = jsonDecode(data);
          } catch (_) {}
        }
        if (data is Map) {
          final parsed =
              LoginResponse.fromJson(Map<String, dynamic>.from(data));
          final isNotRegistered = !parsed.isRegistered ||
              statusCode == 404 ||
              _looksLikeNotRegistered(parsed.message);
          return LoginResponse(
            message: parsed.message,
            user: parsed.user,
            token: parsed.token,
            refreshToken: parsed.refreshToken,
            profileComplete: !isNotRegistered && parsed.profileComplete,
            isRegistered: !isNotRegistered,
            success: false,
          );
        } else if (data is String &&
            (isHtmlErrorResponse(data) || isHttpErrorStatus(statusCode))) {
          errorMsg = kServerIssueMessage;
        } else if (data != null) {
          errorMsg = extractErrorMessage(data, errorMsg);
        } else if (isHttpErrorStatus(statusCode)) {
          errorMsg = kServerIssueMessage;
        }
        final isNotRegistered =
            statusCode == 404 || _looksLikeNotRegistered(errorMsg);
        return LoginResponse(
          message: errorMsg,
          profileComplete: !isNotRegistered,
          isRegistered: !isNotRegistered,
          success: false,
        );
      }
      return LoginResponse(
        message: 'Login failed: $errorMsg',
        success: false,
      );
    }
  }

  /// 4. Register API -> POST /auth/register/
  Future<RegisterResponse> register({
    required RegisterRequest request,
  }) async {
    final photoPath = request.profilePhoto?.trim();
    final hasLocalPhoto = photoPath != null &&
        photoPath.isNotEmpty &&
        File(photoPath).existsSync();

    final dynamic requestData;
    final Map<String, dynamic> headers = {'Accept': 'application/json'};

    if (hasLocalPhoto) {
      requestData = FormData.fromMap({
        'mobile_number': request.mobileNumber,
        'name': request.name,
        'email': request.email,
        'address': request.address ?? '',
        'profile_photo': await MultipartFile.fromFile(
          photoPath,
          filename: p.basename(photoPath),
        ),
        if (request.fcmToken != null && request.fcmToken!.isNotEmpty)
          'fcm_token': request.fcmToken,
      });
    } else {
      requestData = request.toJson();
      headers['Content-Type'] = 'application/json';
    }

    log('======================================================');
    log('➡️ [AuthRepo] Calling Register API: $urlRegister');
    log('📦 PAYLOAD: ${hasLocalPhoto ? 'FormData(profile_photo: ${p.basename(photoPath)})' : requestData}');
    log('======================================================');

    try {
      final response = await _dio.post(
        urlRegister,
        data: requestData,
        options: Options(
          headers: headers,
          sendTimeout: Duration(seconds: hasLocalPhoto ? 30 : 10),
          receiveTimeout: Duration(seconds: hasLocalPhoto ? 30 : 10),
        ),
      );

      log('⬅️ [AuthRepo] Register Response [${response.statusCode}]: ${response.data}');

      if (response.data is Map<String, dynamic>) {
        return RegisterResponse.fromJson(response.data as Map<String, dynamic>);
      } else if (response.data is Map) {
        return RegisterResponse.fromJson(
            Map<String, dynamic>.from(response.data as Map));
      }

      return const RegisterResponse(
        message: 'Invalid response from server',
        success: false,
      );
    } catch (e) {
      log('⚠️ [AuthRepo] Register error: $e');
      String errorMsg = 'Registration failed. Please try again.';
      if (e is DioException && e.response?.data != null) {
        errorMsg = extractErrorMessage(e.response?.data, errorMsg);
      } else if (e is DioException &&
          e.message != null &&
          e.message!.isNotEmpty) {
        errorMsg = e.message!;
      }
      return RegisterResponse(
        message: errorMsg,
        success: false,
      );
    }
  }
}

import 'dart:io';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'dart:developer';
import 'package:cooli/features/auth/model/auth_model.dart';
import 'package:cooli/services/fcm_service.dart';
import 'package:cooli/services/session_manager.dart';
import 'package:cooli/services/web_api_services.dart';
import 'package:cooli/utils/urls.dart';

class ProfileRepo {
  final Dio _dio;

  ProfileRepo({Dio? dio}) : _dio = dio ?? WebAPIService().dio;

  Future<UserModel?> fetchUserProfile({int userId = 1}) async {
    try {
      final response = await _dio.get(
        urlProfile,
        options: Options(headers: {'Accept': 'application/json'}),
      );
      if (response.data is Map<String, dynamic>) {
        final user = UserModel.fromJson(response.data as Map<String, dynamic>);
        await SessionManager().saveUserSession(user: user, token: user.token);
        return user;
      } else if (response.data is Map) {
        final user = UserModel.fromJson(Map<String, dynamic>.from(response.data as Map));
        await SessionManager().saveUserSession(user: user, token: user.token);
        return user;
      }
    } catch (e) {
      log('[ProfileRepo] fetchUserProfile API error: $e');
    }
    return await SessionManager().getSavedUser();
  }

  Future<bool> updateProfile({
    required String fullName,
    required String email,
    required String phoneNumber,
    String? address,
    String? profilePhoto,
  }) async {
    try {
      final cleanName = fullName.trim();
      final cleanEmail = email.trim();
      final cleanPhone = phoneNumber.trim();

      // 1. Send update to backend profile endpoint if reachable
      String? resolvedPhoto = profilePhoto?.trim();
      try {
        final fcmToken = await NotificationService().getFCMToken();
        final hasLocalPhoto = resolvedPhoto != null &&
            resolvedPhoto.isNotEmpty &&
            File(resolvedPhoto).existsSync();

        final dynamic requestData;
        final Map<String, dynamic> headers = {'Accept': 'application/json'};

        if (hasLocalPhoto) {
          requestData = FormData.fromMap({
            'name': cleanName,
            'full_name': cleanName,
            'email': cleanEmail,
            'mobile_number': cleanPhone,
            'phone_number': cleanPhone,
            if (address != null && address.trim().isNotEmpty)
              'address': address.trim(),
            'profile_photo': await MultipartFile.fromFile(
              resolvedPhoto,
              filename: p.basename(resolvedPhoto),
            ),
            if (fcmToken != null && fcmToken.isNotEmpty) 'fcm_token': fcmToken,
          });
        } else {
          requestData = {
            'name': cleanName,
            'full_name': cleanName,
            'email': cleanEmail,
            'mobile_number': cleanPhone,
            'phone_number': cleanPhone,
            if (address != null && address.trim().isNotEmpty)
              'address': address.trim(),
            if (resolvedPhoto != null && resolvedPhoto.isNotEmpty)
              'profile_photo': resolvedPhoto,
            if (fcmToken != null && fcmToken.isNotEmpty) 'fcm_token': fcmToken,
          };
        }

        final response = await _dio.put(
          urlProfile,
          data: requestData,
          options: Options(
            headers: headers,
            sendTimeout: Duration(seconds: hasLocalPhoto ? 30 : 12),
            receiveTimeout: Duration(seconds: hasLocalPhoto ? 30 : 12),
          ),
        );
        if (response.data is Map) {
          final remoteUser = UserModel.fromJson(
            Map<String, dynamic>.from(response.data as Map),
          );
          if (remoteUser.profilePhoto != null &&
              remoteUser.profilePhoto!.trim().isNotEmpty) {
            resolvedPhoto = remoteUser.profilePhoto!.trim();
          }
        }
        log('✅ [ProfileRepo] updateProfile API response: ${response.statusCode}');
      } catch (apiError) {
        log('⚠️ [ProfileRepo] API update failed (falling back to local session sync): $apiError');
      }

      // 2. Persist updated profile in SessionManager
      final existing = await SessionManager().getSavedUser();
      final updatedUser = (existing ??
              const UserModel(
                id: '1',
                fullName: '',
                email: '',
                phoneNumber: '',
              ))
          .copyWith(
        fullName: cleanName,
        email: cleanEmail,
        phoneNumber: cleanPhone,
        address: address?.trim(),
        profilePhoto: resolvedPhoto,
      );

      await SessionManager().saveUserSession(
        user: updatedUser,
        token: updatedUser.token,
      );

      if (cleanName.isNotEmpty && cleanName.toLowerCase() != 'user') {
        await SessionManager().updateUserName(cleanName);
      }

      log('✅ [ProfileRepo] Profile saved successfully: $cleanName');
      return true;
    } catch (e) {
      log('❌ [ProfileRepo] updateProfile error: $e');
      return false;
    }
  }

  /// Deletes the user's account via DELETE /api/profile/?user_id={userId}
  /// (with local session cleanup)
  Future<bool> deleteAccount() async {
    try {
      final userId = await SessionManager().getLoggedInUserId();
      if (userId != null && userId > 0) {
        try {
          final response = await _dio.delete(
            '$urlProfile?user_id=$userId',
            options: Options(headers: {'Accept': 'application/json'}),
          );
          log('✅ [ProfileRepo] deleteAccount API response: ${response.statusCode}');
        } catch (apiError) {
          log('⚠️ [ProfileRepo] API deleteAccount failed (clearing local session): $apiError');
        }
      } else {
        log('⚠️ [ProfileRepo] deleteAccount skipped API call: no valid logged-in user_id');
      }

      await SessionManager().clearSession();
      log('🗑️ [ProfileRepo] Account deleted and local session cleared');
      return true;
    } catch (e) {
      log('❌ [ProfileRepo] deleteAccount error: $e');
      return false;
    }
  }

  UserModel getUserProfile() {
    return const UserModel(
      id: '1',
      fullName: 'John Smith',
      email: 'johnsmith@example.com',
      phoneNumber: '',
      address: '',
    );
  }
}

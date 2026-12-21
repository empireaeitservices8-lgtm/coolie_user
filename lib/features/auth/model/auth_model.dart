import 'dart:io';
import 'package:cooli/helpers/url_helpers.dart';

class UserModel {
  final String id;
  final String fullName;
  final String email;
  final String phoneNumber;
  final String? address;
  final String? profilePhoto;
  final bool isVerified;
  final String? token;

  const UserModel({
    required this.id,
    required this.fullName,
    required this.email,
    required this.phoneNumber,
    this.address,
    this.profilePhoto,
    this.isVerified = true,
    this.token,
  });

  UserModel copyWith({
    String? id,
    String? fullName,
    String? email,
    String? phoneNumber,
    String? address,
    String? profilePhoto,
    bool? isVerified,
    String? token,
  }) {
    return UserModel(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      address: address ?? this.address,
      profilePhoto: profilePhoto ?? this.profilePhoto,
      isVerified: isVerified ?? this.isVerified,
      token: token ?? this.token,
    );
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    String? pickFirstNonEmpty(List<dynamic> candidates,
        {bool allowUser = false}) {
      for (final c in candidates) {
        if (c != null && c.toString().trim().isNotEmpty) {
          final s = c.toString().trim();
          if (allowUser || s.toLowerCase() != 'user') {
            return s;
          }
        }
      }
      return null;
    }

    final userMap = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : (json['user'] is Map
            ? Map<String, dynamic>.from(json['user'] as Map)
            : (json['data'] is Map<String, dynamic>
                ? json['data'] as Map<String, dynamic>
                : (json['data'] is Map
                    ? Map<String, dynamic>.from(json['data'] as Map)
                    : json)));

    final profileMap = userMap['profile'] is Map<String, dynamic>
        ? userMap['profile'] as Map<String, dynamic>
        : (userMap['profile'] is Map
            ? Map<String, dynamic>.from(userMap['profile'] as Map)
            : (json['profile'] is Map<String, dynamic>
                ? json['profile'] as Map<String, dynamic>
                : (json['profile'] is Map
                    ? Map<String, dynamic>.from(json['profile'] as Map)
                    : null)));

    final rawName = pickFirstNonEmpty([
          profileMap?['name'],
          profileMap?['full_name'],
          profileMap?['user_name'],
          profileMap?['username'],
          profileMap?['first_name'],
          userMap['name'],
          userMap['full_name'],
          userMap['user_name'],
          userMap['username'],
          userMap['first_name'],
          json['name'],
          json['full_name'],
          json['user_name'],
          json['username'],
          json['first_name'],
        ]) ??
        'User';

    final resolvedPhone = pickFirstNonEmpty([
          userMap['mobile_number'],
          userMap['phone_number'],
          userMap['phone'],
          userMap['user_mobile'],
          profileMap?['mobile_number'],
          profileMap?['phone_number'],
          profileMap?['phone'],
          json['mobile_number'],
          json['phone_number'],
          json['phone'],
        ], allowUser: true) ??
        '';

    final resolvedId = pickFirstNonEmpty([
          userMap['id'],
          profileMap?['user'],
          profileMap?['id'],
          json['user_id'],
          json['id'],
          if (json['user'] is! Map) json['user'],
        ], allowUser: true) ??
        '1';

    return UserModel(
      id: (resolvedId != 'usr_1001' && resolvedId != '1001') ? resolvedId : '1',
      fullName: rawName,
      email: pickFirstNonEmpty([
            profileMap?['email'],
            userMap['email'],
            json['email'],
          ], allowUser: true) ??
          '',
      phoneNumber: resolvedPhone,
      address: pickFirstNonEmpty([
        profileMap?['address_line1'],
        profileMap?['address'],
        userMap['address_line1'],
        userMap['address'],
        json['address_line1'],
        json['address'],
      ], allowUser: true),
      profilePhoto: () {
        final raw = pickFirstNonEmpty([
          profileMap?['profile_pic'],
          profileMap?['profile_photo'],
          userMap['profile_pic'],
          userMap['profile_photo'],
          json['profile_pic'],
          json['profile_photo'],
        ], allowUser: true);
        if (raw == null || raw.toLowerCase() == 'null') return null;
        if (raw.startsWith('http://') || raw.startsWith('https://')) {
          return raw;
        }
        if (File(raw).existsSync()) {
          return raw;
        }
        final baseUri = Uri.parse(UrlHelpers.baseURL);
        final origin =
            '${baseUri.scheme}://${baseUri.host}${baseUri.hasPort ? ':${baseUri.port}' : ''}';
        return raw.startsWith('/') ? '$origin$raw' : '$origin/$raw';
      }(),
      isVerified: userMap['is_verified'] == true || json['is_verified'] == true,
      token: extractTokenFromMap(json) ??
          extractTokenFromMap(userMap) ??
          pickFirstNonEmpty([
            json['token'],
            json['access_token'],
            json['access'],
            json['key'],
            userMap['token'],
            userMap['access_token'],
            userMap['access'],
          ], allowUser: true),
    );
  }
}

/// Helper function to reliably extract an auth token from any dynamic payload
String? extractTokenFromMap(Map<dynamic, dynamic>? map) {
  if (map == null) return null;

  // 1. Direct token field names across common frameworks (Django SimpleJWT, Knox, DRF TokenAuth, FastAPI, Node)
  final tokenKeys = [
    'token',
    'access_token',
    'access',
    'key',
    'auth_token',
    'authToken',
    'jwt',
    'authorization',
  ];
  for (final k in tokenKeys) {
    if (map.containsKey(k) && map[k] != null) {
      final val = map[k].toString().trim();
      if (val.isNotEmpty && val.toLowerCase() != 'null') {
        return val;
      }
    }
  }

  // 2. Check nested objects (e.g. { "data": { "token": "..." } } or { "tokens": { "access": "..." } })
  final nestedContainers = [
    'data',
    'user',
    'tokens',
    'response',
    'auth',
    'result'
  ];
  for (final containerKey in nestedContainers) {
    if (map[containerKey] is Map) {
      final nestedToken = extractTokenFromMap(map[containerKey] as Map);
      if (nestedToken != null && nestedToken.isNotEmpty) {
        return nestedToken;
      }
    }
  }

  return null;
}

bool _isExplicitFalse(dynamic value) {
  if (value is bool) return !value;
  if (value is String) {
    final lower = value.trim().toLowerCase();
    return lower == 'false' || lower == '0' || lower == 'no';
  }
  if (value is num) return value == 0;
  return false;
}

bool _isExplicitTrue(dynamic value) {
  if (value is bool) return value;
  if (value is String) {
    final lower = value.trim().toLowerCase();
    return lower == 'true' || lower == '1' || lower == 'yes';
  }
  if (value is num) return value == 1;
  return false;
}

bool _messageIndicatesNotRegistered(String? message) {
  if (message == null || message.trim().isEmpty) return false;
  final lower = message.toLowerCase();
  return lower.contains('not registered') ||
      lower.contains('unregistered') ||
      lower.contains('not found') ||
      lower.contains('does not exist') ||
      lower.contains('no account') ||
      lower.contains('please register') ||
      lower.contains('register first');
}

class SendOtpResponse {
  final String message;
  final String? otpCode;
  final String? expiresIn;
  final bool success;
  final bool isNotRegistered;

  const SendOtpResponse({
    required this.message,
    this.otpCode,
    this.expiresIn,
    this.success = true,
    this.isNotRegistered = false,
  });

  factory SendOtpResponse.fromJson(Map<String, dynamic> json) {
    final bool hasError = json.containsKey('error') ||
        json['status'] == false ||
        json['success'] == false;
    final message = json['error']?.toString() ??
        json['message']?.toString() ??
        (hasError ? 'Failed to send OTP' : 'OTP sent successfully');
    final isNotRegistered = _isExplicitFalse(json['is_registered']) ||
        _isExplicitFalse(json['user_exists']) ||
        _isExplicitTrue(json['is_new_user']) ||
        (hasError && _messageIndicatesNotRegistered(message));

    return SendOtpResponse(
      message: message,
      otpCode: json['otp_code']?.toString(),
      expiresIn: json['expires_in']?.toString(),
      success: !hasError,
      isNotRegistered: isNotRegistered,
    );
  }
}

class VerifyOtpResponse {
  final String message;
  final String? mobileNumber;
  final String? token;
  final UserModel? user;
  final bool success;
  final bool isRegistered;

  const VerifyOtpResponse({
    required this.message,
    this.mobileNumber,
    this.token,
    this.user,
    this.success = true,
    this.isRegistered = false,
  });

  factory VerifyOtpResponse.fromJson(Map<String, dynamic> json) {
    final bool hasError = json.containsKey('error') ||
        json['status'] == false ||
        json['status'] == 'error' ||
        json['success'] == false;
    final message = json['error']?.toString() ??
        json['message']?.toString() ??
        (hasError ? 'Invalid or expired OTP' : 'OTP verified successfully');

    final extractedToken = extractTokenFromMap(json);

    UserModel? parsedUser;
    if (json['user'] is Map) {
      parsedUser =
          UserModel.fromJson(Map<String, dynamic>.from(json['user'] as Map));
    } else if (json['data'] is Map &&
        (json['data']['id'] != null ||
            json['data']['mobile_number'] != null ||
            json['data']['name'] != null)) {
      parsedUser =
          UserModel.fromJson(Map<String, dynamic>.from(json['data'] as Map));
    }

    if (parsedUser != null &&
        extractedToken != null &&
        (parsedUser.token == null || parsedUser.token!.isEmpty)) {
      parsedUser = parsedUser.copyWith(token: extractedToken);
    }

    bool resolvedIsRegistered;
    if (json.containsKey('is_registered')) {
      resolvedIsRegistered = _isExplicitTrue(json['is_registered']);
    } else if (json.containsKey('user_exists')) {
      resolvedIsRegistered = _isExplicitTrue(json['user_exists']);
    } else if (json.containsKey('is_new_user')) {
      resolvedIsRegistered = !_isExplicitTrue(json['is_new_user']);
    } else if (json.containsKey('profile_complete')) {
      resolvedIsRegistered = _isExplicitTrue(json['profile_complete']);
    } else {
      final hasNamedUser = parsedUser != null &&
          parsedUser.fullName.trim().isNotEmpty &&
          parsedUser.fullName.trim().toLowerCase() != 'user';
      resolvedIsRegistered =
          hasNamedUser && (extractedToken != null && extractedToken.isNotEmpty);
    }

    return VerifyOtpResponse(
      message: message,
      mobileNumber: json['mobile_number']?.toString(),
      token: extractedToken ?? parsedUser?.token,
      user: parsedUser,
      success: !hasError,
      isRegistered: resolvedIsRegistered,
    );
  }

  @override
  String toString() =>
      'VerifyOtpResponse(message: $message, mobileNumber: $mobileNumber, token: $token, success: $success, isRegistered: $isRegistered)';
}

class RegisterRequest {
  final String name;
  final String mobileNumber;
  final String email;
  final String? address;
  final String? profilePhoto;
  final String? fcmToken;

  const RegisterRequest({
    required this.name,
    required this.mobileNumber,
    required this.email,
    required this.address,
    this.profilePhoto,
    this.fcmToken,
  });

  RegisterRequest copyWith({
    String? name,
    String? mobileNumber,
    String? email,
    String? address,
    String? profilePhoto,
    String? fcmToken,
  }) {
    return RegisterRequest(
      name: name ?? this.name,
      mobileNumber: mobileNumber ?? this.mobileNumber,
      email: email ?? this.email,
      address: address ?? this.address,
      profilePhoto: profilePhoto ?? this.profilePhoto,
      fcmToken: fcmToken ?? this.fcmToken,
    );
  }

  Map<String, dynamic> toJson() => {
        'mobile_number': mobileNumber,
        'name': name,
        'email': email,
        'profile_photo': profilePhoto,
        'address': address,
        if (fcmToken != null && fcmToken!.isNotEmpty) 'fcm_token': fcmToken,
      };
}

class RegisterResponse {
  final String message;
  final UserModel? user;
  final String? token;
  final bool success;

  const RegisterResponse({
    required this.message,
    this.user,
    this.token,
    this.success = true,
  });

  factory RegisterResponse.fromJson(Map<String, dynamic> json) {
    final bool hasError = json.containsKey('error') ||
        json['status'] == false ||
        json['status'] == 'error' ||
        json['success'] == false;
    final message = json['error']?.toString() ??
        json['message']?.toString() ??
        (hasError ? 'Registration failed' : 'Registration successful');

    final extractedToken = extractTokenFromMap(json);

    UserModel? parsedUser;
    if (json['user'] is Map) {
      parsedUser =
          UserModel.fromJson(Map<String, dynamic>.from(json['user'] as Map));
    } else if (json['data'] is Map &&
        (json['data']['id'] != null ||
            json['data']['mobile_number'] != null ||
            json['data']['name'] != null)) {
      parsedUser =
          UserModel.fromJson(Map<String, dynamic>.from(json['data'] as Map));
    } else if (json['id'] != null ||
        json['mobile_number'] != null ||
        json['name'] != null) {
      parsedUser = UserModel.fromJson(json);
    }

    if (parsedUser != null &&
        extractedToken != null &&
        (parsedUser.token == null || parsedUser.token!.isEmpty)) {
      parsedUser = parsedUser.copyWith(token: extractedToken);
    }

    return RegisterResponse(
      message: message,
      user: parsedUser,
      token: extractedToken ?? parsedUser?.token,
      success: !hasError,
    );
  }
}

class LoginResponse {
  final String message;
  final UserModel? user;
  final String? token;
  final String? refreshToken;
  final bool profileComplete;
  final bool isRegistered;
  final bool success;

  const LoginResponse({
    required this.message,
    this.user,
    this.token,
    this.refreshToken,
    this.profileComplete = true,
    this.isRegistered = true,
    this.success = true,
  });

  bool get needsRegistration => !isRegistered || !profileComplete;

  factory LoginResponse.fromJson(Map<String, dynamic> json) {
    final bool hasError = json.containsKey('error') ||
        json.containsKey('detail') &&
            !json.containsKey('user') &&
            !json.containsKey('token') &&
            !json.containsKey('access') ||
        json['status'] == false ||
        json['status'] == 'error' ||
        json['success'] == false;
    final message = json['error']?.toString() ??
        json['detail']?.toString() ??
        json['message']?.toString() ??
        (hasError ? 'Login failed' : 'Login successful');

    final extractedToken = extractTokenFromMap(json);

    UserModel? parsedUser;
    if (json['user'] is Map) {
      parsedUser =
          UserModel.fromJson(Map<String, dynamic>.from(json['user'] as Map));
    } else if (json['data'] is Map &&
        (json['data']['id'] != null ||
            json['data']['mobile_number'] != null ||
            json['data']['phone'] != null ||
            json['data']['name'] != null)) {
      parsedUser =
          UserModel.fromJson(Map<String, dynamic>.from(json['data'] as Map));
    } else if (json['id'] != null ||
        json['name'] != null ||
        json['profile'] is Map) {
      parsedUser = UserModel.fromJson(json);
    }

    if (parsedUser != null &&
        extractedToken != null &&
        (parsedUser.token == null || parsedUser.token!.isEmpty)) {
      parsedUser = parsedUser.copyWith(token: extractedToken);
    }

    final refreshToken = json['refresh']?.toString() ??
        (json['tokens'] is Map ? json['tokens']['refresh']?.toString() : null);

    final bool resolvedProfileComplete = json.containsKey('profile_complete')
        ? _isExplicitTrue(json['profile_complete'])
        : true;

    bool resolvedIsRegistered;
    if (json.containsKey('is_registered')) {
      resolvedIsRegistered = _isExplicitTrue(json['is_registered']);
    } else if (json.containsKey('user_exists')) {
      resolvedIsRegistered = _isExplicitTrue(json['user_exists']);
    } else if (json.containsKey('registered')) {
      resolvedIsRegistered = _isExplicitTrue(json['registered']);
    } else if (json.containsKey('is_new_user')) {
      resolvedIsRegistered = !_isExplicitTrue(json['is_new_user']);
    } else if (json.containsKey('profile_complete')) {
      resolvedIsRegistered = resolvedProfileComplete;
    } else if (hasError) {
      resolvedIsRegistered = !_messageIndicatesNotRegistered(message);
    } else {
      final hasNamedProfile = parsedUser != null &&
          parsedUser.fullName.trim().isNotEmpty &&
          parsedUser.fullName.trim().toLowerCase() != 'user';
      resolvedIsRegistered = hasNamedProfile;
    }

    return LoginResponse(
      message: message,
      user: parsedUser,
      token: extractedToken ?? parsedUser?.token,
      refreshToken: refreshToken,
      profileComplete: resolvedProfileComplete,
      isRegistered: resolvedIsRegistered,
      success: !hasError,
    );
  }
}

class OtpVerificationArgs {
  final String phoneNumber;
  final bool isRegisterFlow;
  final RegisterRequest? registerData;
  final String? serverOtp;

  const OtpVerificationArgs({
    required this.phoneNumber,
    required this.isRegisterFlow,
    this.registerData,
    this.serverOtp,
  });
}

class RegisterDetailsArgs {
  final String phoneNumber;
  final String? verifiedOtp;

  const RegisterDetailsArgs({
    required this.phoneNumber,
    this.verifiedOtp,
  });
}

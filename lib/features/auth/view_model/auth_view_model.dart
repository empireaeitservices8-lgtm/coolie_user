import 'package:flutter/foundation.dart';
import 'package:cooli/features/auth/model/auth_model.dart';
import 'package:cooli/features/auth/repo/auth_repo.dart';
import 'package:cooli/providers/view_model.dart';
import 'package:cooli/services/fcm_service.dart';
import 'package:cooli/services/session_manager.dart';
import 'package:cooli/services/web_api_services.dart';

class AuthViewModel extends ViewModel {
  final AuthRepo _repo;

  AuthViewModel({AuthRepo? repo}) : _repo = repo ?? AuthRepo();

  UserModel? _currentUser;
  UserModel? get currentUser => _currentUser;

  bool _obscurePassword = true;
  bool get obscurePassword => _obscurePassword;

  bool _obscureConfirmPassword = true;
  bool get obscureConfirmPassword => _obscureConfirmPassword;

  bool _agreeToTerms = true;
  bool get agreeToTerms => _agreeToTerms;

  String _otpCode = '';
  String get otpCode => _otpCode;

  void togglePasswordVisibility() {
    _obscurePassword = !_obscurePassword;
    notifyListeners();
  }

  void toggleConfirmPasswordVisibility() {
    _obscureConfirmPassword = !_obscureConfirmPassword;
    notifyListeners();
  }

  void setAgreeToTerms(bool value) {
    _agreeToTerms = value;
    notifyListeners();
  }

  void setOtpCode(String code) {
    _otpCode = code;
    notifyListeners();
  }

  SendOtpResponse? _lastOtpResponse;
  SendOtpResponse? get lastOtpResponse => _lastOtpResponse;

  Future<SendOtpResponse> sendOtp(String phone) async {
    isLoading = true;
    notifyListeners();
    try {
      final res = await _repo.sendOtp(phoneNumber: phone);
      _lastOtpResponse = res;
      return res;
    } catch (e) {
      final fallback = SendOtpResponse(
        message: 'Failed to send OTP',
        success: false,
      );
      _lastOtpResponse = fallback;
      return fallback;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<SendOtpResponse> sendLoginOtp(String phone) async {
    isLoading = true;
    notifyListeners();
    try {
      final res = await _repo.sendLoginOtp(phoneNumber: phone);
      _lastOtpResponse = res;
      return res;
    } catch (e) {
      final fallback = SendOtpResponse(
        message: 'Failed to send OTP',
        success: false,
      );
      _lastOtpResponse = fallback;
      return fallback;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _persistSession({
    required UserModel user,
    String? token,
  }) async {
    var resolvedUser = user;
    if (token != null &&
        (resolvedUser.token == null || resolvedUser.token!.isEmpty)) {
      resolvedUser = resolvedUser.copyWith(token: token);
    }

    _currentUser = resolvedUser;

    await SessionManager().saveUserSession(
      user: resolvedUser,
      token: token,
    );

    if (resolvedUser.fullName.isNotEmpty && resolvedUser.fullName != 'User') {
      await SessionManager().updateUserName(resolvedUser.fullName);
    }

    debugPrint('======================================================');
    debugPrint('🔐 [AuthViewModel] SESSION ESTABLISHED');
    debugPrint('🔑 Token: $token');
    debugPrint(
        '👤 User: ${resolvedUser.fullName} (${resolvedUser.phoneNumber})');
    debugPrint('======================================================');

    notifyListeners();
  }

  Future<VerifyOtpResponse> verifyOtp(String phone, String otp) async {
    isLoading = true;
    notifyListeners();
    try {
      final res = await _repo.verifyOtp(phoneNumber: phone, otp: otp);
      debugPrint('✅ [AuthViewModel] Verify OTP Response: $res');
      if (res.success && res.isRegistered) {
        final tokenToSave = res.token ?? res.user?.token;
        final user = res.user ??
            UserModel(
              id: '1',
              fullName: 'User',
              email: '',
              phoneNumber: res.mobileNumber ?? phone,
              token: tokenToSave,
            );
        await _persistSession(user: user, token: tokenToSave);
      }
      return res;
    } catch (e) {
      debugPrint('❌ [AuthViewModel] Verify OTP Exception: $e');
      return const VerifyOtpResponse(
        message: 'OTP verification failed',
        success: false,
      );
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Logs in with mobile and OTP, saving the token and user session only for registered users
  Future<LoginResponse> login(String phone, {required String otp}) async {
    isLoading = true;
    notifyListeners();
    try {
      final fcmToken = await NotificationService().getFCMToken();
      final res = await _repo.login(
        phoneNumber: phone,
        otp: otp,
        fcmToken: fcmToken,
      );
      if (res.success && !res.needsRegistration) {
        final tokenToSave = res.token ?? res.user?.token;
        final user = res.user ??
            UserModel(
              id: '1',
              fullName: 'User',
              email: '',
              phoneNumber: phone,
              token: tokenToSave,
            );
        await _persistSession(user: user, token: tokenToSave);
      }
      return res;
    } catch (_) {
      return const LoginResponse(
        message: 'Login failed. Please try again.',
        success: false,
      );
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Automatically restores the session and logs in using the saved token
  Future<bool> tryAutoLogin() async {
    try {
      final isLoggedIn = await SessionManager().isLoggedIn();
      final token = await SessionManager().getToken();
      if (isLoggedIn && token != null && token.isNotEmpty) {
        // 1. Ensure Dio headers have Bearer <token>
        await WebAPIService().initTokenToHeader();

        // 2. Restore user profile from storage
        final savedUser = await SessionManager().getSavedUser();
        if (savedUser != null) {
          _currentUser = savedUser.copyWith(token: token);
        } else {
          final userName = await SessionManager().getUserName();
          _currentUser = UserModel(
            id: '1',
            fullName: userName ?? 'User',
            email: '',
            phoneNumber: '',
            token: token,
          );
        }

        debugPrint('======================================================');
        debugPrint('🚀 [AuthViewModel] AUTO-LOGIN SUCCESSFUL WITH SAVED TOKEN');
        debugPrint('🔑 Token: $token');
        debugPrint('👤 User: ${_currentUser?.fullName}');
        debugPrint('======================================================');

        notifyListeners();
        return true;
      }
    } catch (e) {
      debugPrint('⚠️ [AuthViewModel] tryAutoLogin error: $e');
    }
    return false;
  }

  /// Direct login using an explicit token string
  Future<bool> loginWithToken(String token, {UserModel? user}) async {
    final clean = token.trim();
    if (clean.isEmpty) return false;

    isLoading = true;
    notifyListeners();
    try {
      await SessionManager().saveToken(clean);

      final restoredUser = user ??
          await SessionManager().getSavedUser() ??
          UserModel(
            id: '1',
            fullName: await SessionManager().getUserName() ?? 'User',
            email: '',
            phoneNumber: '',
            token: clean,
          );

      _currentUser = restoredUser.copyWith(token: clean);
      await SessionManager().saveUserSession(user: _currentUser!, token: clean);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('⚠️ [AuthViewModel] loginWithToken error: $e');
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<RegisterResponse> register({
    required RegisterRequest request,
  }) async {
    isLoading = true;
    notifyListeners();
    try {
      final fcmToken =
          request.fcmToken ?? await NotificationService().getFCMToken();
      final payloadRequest = (fcmToken != null && fcmToken.isNotEmpty)
          ? request.copyWith(fcmToken: fcmToken)
          : request;

      print("payload");
      print(payloadRequest);
      final res = await _repo.register(request: payloadRequest);
      if (res.success) {
        final tokenToSave = res.token ?? res.user?.token;
        var user = res.user ??
            UserModel(
              id: '1',
              fullName: payloadRequest.name,
              email: payloadRequest.email,
              phoneNumber: payloadRequest.mobileNumber,
              address: payloadRequest.address,
              profilePhoto: payloadRequest.profilePhoto,
              token: tokenToSave,
            );
        if (user.fullName.isEmpty || user.fullName == 'User') {
          user = user.copyWith(fullName: payloadRequest.name);
        }
        if ((user.profilePhoto == null || user.profilePhoto!.isEmpty) &&
            payloadRequest.profilePhoto != null &&
            payloadRequest.profilePhoto!.isNotEmpty) {
          user = user.copyWith(profilePhoto: payloadRequest.profilePhoto);
        }
        await _persistSession(user: user, token: tokenToSave);
      }
      return res;
    } catch (_) {
      return const RegisterResponse(
        message: 'Registration failed. Please try again.',
        success: false,
      );
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    await NotificationService().deleteFCMToken();
    _currentUser = null;
    await SessionManager().clearSession();
    notifyListeners();
  }
}

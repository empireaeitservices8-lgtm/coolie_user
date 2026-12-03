import 'package:flutter_test/flutter_test.dart';
import 'package:cooli/features/auth/model/auth_model.dart';

void main() {
  group('Auth registration detection models', () {
    test('VerifyOtpResponse treats verify-only payload as unregistered', () {
      final res = VerifyOtpResponse.fromJson({
        'message': 'OTP verified successfully',
        'mobile_number': '+919876543299',
      });

      expect(res.success, isTrue);
      expect(res.isRegistered, isFalse);
      expect(res.mobileNumber, '+919876543299');
    });

    test('VerifyOtpResponse detects registered user via flag or user+token', () {
      final byFlag = VerifyOtpResponse.fromJson({
        'message': 'OTP verified successfully',
        'is_registered': true,
        'token': 'abc.jwt.token',
        'user': {
          'id': 54,
          'mobile_number': '+919876543290',
          'profile': {'name': 'Rahul Nair', 'email': 'rahul@example.com'},
        },
      });
      expect(byFlag.success, isTrue);
      expect(byFlag.isRegistered, isTrue);
      expect(byFlag.token, 'abc.jwt.token');

      final byUserToken = VerifyOtpResponse.fromJson({
        'message': 'OTP verified successfully',
        'token': 'abc.jwt.token',
        'user': {
          'id': 54,
          'mobile_number': '+919876543290',
          'profile': {'name': 'Rahul Nair', 'email': 'rahul@example.com'},
        },
      });
      expect(byUserToken.success, isTrue);
      expect(byUserToken.isRegistered, isTrue);
    });

    test('LoginResponse detects unregistered or incomplete users', () {
      final phoneOnly = LoginResponse.fromJson({
        'message': 'OTP verified successfully',
        'mobile_number': '+919876543299',
      });
      expect(phoneOnly.isRegistered, isFalse);
      expect(phoneOnly.needsRegistration, isTrue);

      final stubUser = LoginResponse.fromJson({
        'message': 'Login successful',
        'user': {
          'id': 54,
          'mobile_number': '+919876543299',
          'profile': null,
        },
      });
      expect(stubUser.isRegistered, isFalse);
      expect(stubUser.needsRegistration, isTrue);

      final incompleteProfile = LoginResponse.fromJson({
        'message': 'Complete your profile',
        'profile_complete': false,
        'token': 'temp-token',
      });
      expect(incompleteProfile.success, isTrue);
      expect(incompleteProfile.profileComplete, isFalse);
      expect(incompleteProfile.needsRegistration, isTrue);

      final unregisteredError = LoginResponse.fromJson({
        'error': 'User is not registered',
      });
      expect(unregisteredError.success, isFalse);
      expect(unregisteredError.isRegistered, isFalse);
      expect(unregisteredError.needsRegistration, isTrue);
    });

    test('LoginResponse marks complete user with profile as registered', () {
      final res = LoginResponse.fromJson({
        'message': 'Login successful',
        'access': 'jwt-access-token',
        'user': {
          'id': 54,
          'mobile_number': '+919876543290',
          'is_verified': true,
          'profile': {
            'id': 25,
            'user': 54,
            'name': 'Rahul Nair',
            'email': 'rahul@example.com',
            'profile_photo': null,
            'address_line1': 'MG Road, Ernakulam, Kochi',
          },
        },
      });

      expect(res.success, isTrue);
      expect(res.isRegistered, isTrue);
      expect(res.profileComplete, isTrue);
      expect(res.needsRegistration, isFalse);
      expect(res.token, 'jwt-access-token');
      expect(res.user?.fullName, 'Rahul Nair');
    });

    test('SendOtpResponse detects not-registered error message', () {
      final res = SendOtpResponse.fromJson({
        'error': 'Mobile number not registered',
      });

      expect(res.success, isFalse);
      expect(res.isNotRegistered, isTrue);
    });

    test('RegisterRequest.toJson matches expected payload shape', () {
      const req = RegisterRequest(
        name: 'Rahul Nair',
        mobileNumber: '+919876543299',
        email: 'rahul@example.com',
        address: 'MG Road, Ernakulam, Kochi',
      );

      expect(req.toJson(), {
        'mobile_number': '+919876543299',
        'name': 'Rahul Nair',
        'email': 'rahul@example.com',
        'profile_photo': null,
        'address': 'MG Road, Ernakulam, Kochi',
      });
    });
  });
}

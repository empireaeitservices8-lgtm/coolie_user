import 'dart:convert';

import 'package:cooli/features/profile/repo/profile_repo.dart';
import 'package:cooli/services/fcm_service.dart';
import 'package:cooli/utils/sp_keys.dart' as sp_keys;
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _StubAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _StubAdapter(this.handler);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('NotificationService saves, retrieves, and clears FCM token in SharedPreferences',
      () async {
    final service = NotificationService();

    expect(await service.getSavedFCMToken(), isNull);
    expect(await service.getFCMToken(), isNull);

    await service.saveFCMToken('  fcm_cached_token_123  ');

    final sp = await SharedPreferences.getInstance();
    expect(sp.getString(sp_keys.keyFcmToken), 'fcm_cached_token_123');

    // Reads directly from SharedPreferences without Firebase initialization
    expect(await service.getSavedFCMToken(), 'fcm_cached_token_123');
    expect(await service.getFCMToken(), 'fcm_cached_token_123');

    await service.deleteFCMToken();
    expect(await service.getSavedFCMToken(), isNull);
    expect(sp.getString(sp_keys.keyFcmToken), isNull);
  });

  test('ProfileRepo.updateProfile sends FCM token read from SharedPreferences',
      () async {
    SharedPreferences.setMockInitialValues({
      sp_keys.keyFcmToken: 'fcm_from_prefs_999',
    });

    Map<String, dynamic>? capturedPayload;
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      if (options.data is Map) {
        capturedPayload = Map<String, dynamic>.from(options.data as Map);
      } else if (options.data is String) {
        capturedPayload =
            Map<String, dynamic>.from(jsonDecode(options.data as String) as Map);
      }
      return ResponseBody.fromString(
        '{"status":"ok"}',
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    });

    final repo = ProfileRepo(dio: dio);
    final ok = await repo.updateProfile(
      fullName: 'Alice',
      email: 'alice@example.com',
      phoneNumber: '+919876543210',
    );

    expect(ok, isTrue);
    expect(capturedPayload, isNotNull);
    expect(capturedPayload!['fcm_token'], 'fcm_from_prefs_999');
  });
}

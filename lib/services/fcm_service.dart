import 'dart:async';

import 'package:cooli/utils/sp_keys.dart' as sp_keys;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Top-level background handler required by Firebase Messaging.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
    debugPrint('🔔 [FCM Background] Message ID: ${message.messageId}');
  } catch (e) {
    debugPrint('⚠️ [FCM Background] Error: $e');
  }
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;
  StreamSubscription<String>? _tokenRefreshSub;

  /// Read cached FCM token from SharedPreferences without initializing Firebase.
  Future<String?> getSavedFCMToken() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final token = sp.getString(sp_keys.keyFcmToken);
      if (token != null && token.trim().isNotEmpty) {
        return token.trim();
      }
    } catch (e) {
      debugPrint('Error reading saved FCM token: $e');
    }
    return null;
  }

  /// Persist FCM token in SharedPreferences.
  Future<void> saveFCMToken(String token) async {
    final clean = token.trim();
    if (clean.isEmpty) return;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(sp_keys.keyFcmToken, clean);
    } catch (e) {
      debugPrint('Error saving FCM token: $e');
    }
  }

  /// Remove cached FCM token from SharedPreferences.
  Future<void> clearSavedFCMToken() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove(sp_keys.keyFcmToken);
    } catch (e) {
      debugPrint('Error clearing saved FCM token: $e');
    }
  }

  void _listenToTokenRefresh() {
    if (_tokenRefreshSub != null || Firebase.apps.isEmpty) return;
    _tokenRefreshSub = _messaging.onTokenRefresh.listen((newToken) {
      saveFCMToken(newToken);
    });
  }

  /// Returns the cached FCM token from SharedPreferences if present;
  /// otherwise initializes permission, fetches the token from Firebase,
  /// and stores it in SharedPreferences for subsequent sends.
  Future<String?> getFCMToken({bool forceRefresh = false}) async {
    try {
      if (!forceRefresh) {
        final cachedToken = await getSavedFCMToken();
        if (cachedToken != null && cachedToken.isNotEmpty) {
          _listenToTokenRefresh();
          return cachedToken;
        }
      }

      if (Firebase.apps.isEmpty) return null;

      _listenToTokenRefresh();

      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        debugPrint('Notification permission denied');
        return null;
      }

      final token = await _messaging.getToken();
      debugPrint('FCM Token: $token');
      if (token != null && token.trim().isNotEmpty) {
        await saveFCMToken(token);
        return token.trim();
      }
      return null;
    } catch (e) {
      debugPrint('Error getting FCM token: $e');
      return null;
    }
  }

  /// Delete the FCM token from this device and SharedPreferences so it stops
  /// receiving push notifications for the logged-out user.
  Future<void> deleteFCMToken() async {
    await clearSavedFCMToken();
    try {
      if (Firebase.apps.isEmpty) return;

      await _messaging.deleteToken();
      debugPrint('FCM Token deleted');
    } catch (e) {
      debugPrint('Error deleting FCM token: $e');
    }
  }
}

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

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

  /// Request notification permission and retrieve FCM token.
  /// Returns null if permission is denied or token retrieval fails.
  Future<String?> getFCMToken() async {
    try {
      if (Firebase.apps.isEmpty) return null;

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
      return token;
    } catch (e) {
      debugPrint('Error getting FCM token: $e');
      return null;
    }
  }

  /// Delete the FCM token from this device so it stops receiving
  /// push notifications for the logged-out user.
  Future<void> deleteFCMToken() async {
    try {
      if (Firebase.apps.isEmpty) return;

      await _messaging.deleteToken();
      debugPrint('FCM Token deleted');
    } catch (e) {
      debugPrint('Error deleting FCM token: $e');
    }
  }
}

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

// Top-level background handler – required to be outside any class
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Handle notification when app is in background or closed
  print('🔔 Background message received: ${message.notification?.title}');
  print('📤 Data: ${message.data}');
  // Firebase Messaging automatically displays the notification - no need to do anything here
}

class FcmService {
  FcmService._();
  static final FcmService instance = FcmService._();

  final _fcm = FirebaseMessaging.instance;
  final _localNotifications = FlutterLocalNotificationsPlugin();
  StreamSubscription<User?>? _authSubscription;

  static const _channelId = 'neighbourly_channel';
  static const _channelName = 'Neighbourly Alerts';

  // Global key to access navigator from anywhere
  static GlobalKey<NavigatorState>? navigatorKey;

  Future<void> init() async {
    // Register background message handler
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // Request notification permission
    await _fcm.requestPermission(alert: true, badge: true, sound: true);

    // Initialize local notifications
    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings();
    await _localNotifications.initialize(
      const InitializationSettings(android: androidSettings, iOS: iosSettings),
      onDidReceiveNotificationResponse: _handleNotificationClick,
    );

    // Create the Android notification channel
    const channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      importance: Importance.max,
    );
    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    // Show a local notification when a message arrives while app is in foreground
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print('📱 Foreground message received: ${message.notification?.title}');
      print('📊 Message data: ${message.data}');
      
      final notification = message.notification;
      if (notification != null) {
        _localNotifications.show(
          notification.hashCode,
          notification.title ?? 'New Message',
          notification.body ?? 'You have a new notification',
          const NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              _channelName,
              icon: '@mipmap/ic_launcher',
              importance: Importance.max,
              priority: Priority.high,
            ),
          ),
          payload: message.data['type'] ?? '',
        );
      }
    });

    // Handle notification when app is opened from notification
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      print('👆 Notification opened: ${message.notification?.title}');
      _handleRemoteMessageClick(message);
    });

    // Handle notification that opened the app from terminated state
    final initialMessage = await _fcm.getInitialMessage();
    if (initialMessage != null) {
      print('🚀 App opened from terminated state notification');
      _handleRemoteMessageClick(initialMessage);
    }

    // Save token as soon as user logs in or changes
    _authSubscription ??= FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        saveToken();
      }
    });

    // Save FCM token to Firestore (non-blocking, errors are swallowed)
    saveToken();

    // Keep token refreshed
    _fcm.onTokenRefresh.listen((token) => _writeToken(token));
  }

  void _handleNotificationClick(NotificationResponse response) {
    // Handle local notification click
    try {
      print('🔔 Local notification clicked: ${response.payload}');
      final notificationType = response.payload as String? ?? '';
      if (notificationType == 'emergency_alert') {
        print('🚨 Emergency alert notification clicked - navigating to map');
        _navigateToDashboardMap();
      } else {
        print('⚠️ Unknown notification type: $notificationType');
      }
    } catch (e) {
      print('❌ Error handling notification click: $e');
    }
  }

  void _handleRemoteMessageClick(RemoteMessage message) {
    // Handle FCM notification click
    try {
      final notificationType = message.data['type'] as String?;
      print('📨 Remote message click - Type: $notificationType');
      
      if (notificationType == 'emergency_alert') {
        print('🚨 Emergency alert remote message - navigating to map');
        _navigateToDashboardMap();
      } else if (notificationType == 'emergency_message' || 
                 notificationType == 'responder_accepted') {
        print('💬 Emergency message/responder notification - navigating to chat');
        // Could navigate to chat here if needed
      }
    } catch (e) {
      print('❌ Error handling remote message click: $e');
    }
  }

  void _navigateToDashboardMap() {
    // Navigate to dashboard with map tab selected (index 0)
    try {
      navigatorKey?.currentState?.pushNamedAndRemoveUntil(
        '/dashboard',
        (route) => route.isFirst,
        arguments: {'initialTab': 0}, // 0 = Map tab
      );
    } catch (_) {}
  }

  Future<void> saveToken() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) {
        print('⚠️ No user logged in - skipping token save');
        return;
      }
      final token = await _fcm.getToken();
      if (token == null) {
        print('⚠️ FCM token is null');
        return;
      }
      print('🔐 FCM Token: $token');
      await _writeToken(token);
      print('✅ FCM token saved for user: $uid');
    } catch (e) {
      print('❌ Error saving FCM token: $e');
    }
  }

  Future<void> _writeToken(String token) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .set({'fcmToken': token}, SetOptions(merge: true));
      print('✅ Token written to Firestore for user: $uid');
    } catch (e) {
      print('❌ Error writing token to Firestore: $e');
    }
  }

}

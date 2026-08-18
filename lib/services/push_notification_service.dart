import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;

import '../firebase_options.dart';

@pragma('vm:entry-point')
Future<void> pushNotificationBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
}

class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  static final FlutterLocalNotificationsPlugin _localNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static const String channelId = 'stayfix_messages_channel';
  static const String channelName = 'Stayfix Messages';

  static const AndroidNotificationChannel _messagesChannel =
      AndroidNotificationChannel(
    channelId,
    channelName,
    description: 'Channel for Stayfix chat message notifications',
    importance: Importance.max,
    playSound: true,
  );

  static bool _initialized = false;
  static StreamSubscription<String>? _tokenRefreshSubscription;
  static StreamSubscription<User?>? _authSubscription;

  static Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    await _initializeLocalNotifications();
    await _initializeFirebaseMessaging();
    _setupTokenSavingListeners();
  }

  static Future<void> _initializeLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/launcher_icon',
    );
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const initializationSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    await _localNotificationsPlugin.initialize(
      settings: initializationSettings,
    );

    final androidPlatform = _localNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlatform?.createNotificationChannel(_messagesChannel);
    await androidPlatform?.requestNotificationsPermission();
  }

  static Future<void> _initializeFirebaseMessaging() async {
    final messaging = FirebaseMessaging.instance;
    if (!kIsWeb) {
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    }

    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
  }

  static Future<void> _handleForegroundMessage(RemoteMessage message) async {
    final data = message.data;

    // Ignore foreground notifications intended for a different application
    final targetApp = data['targetApp']?.toString().trim().toLowerCase();
    if (targetApp != null &&
        targetApp.isNotEmpty &&
        targetApp != 'all' &&
        targetApp != 'stayfix_job') {
      return; // This notification is for the Stayfix (manager) app, not Job
    }

    final notification = message.notification;

    final title = notification?.title?.trim().isNotEmpty == true
        ? notification!.title!.trim()
        : data['title']?.toString().trim().isNotEmpty == true
        ? data['title'].toString().trim()
        : 'Nouveau message';

    final body = notification?.body?.trim().isNotEmpty == true
        ? notification!.body!.trim()
        : data['body']?.toString().trim().isNotEmpty == true
        ? data['body'].toString().trim()
        : '';

    try {
      SystemSound.play(SystemSoundType.alert);
    } catch (_) {}

    final notificationId = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    const androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: 'Channel for Stayfix chat message notifications',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      icon: '@mipmap/launcher_icon',
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _localNotificationsPlugin.show(
      id: notificationId,
      title: title,
      body: body,
      notificationDetails: details,
      payload: data['conversationId']?.toString(),
    );
  }

  static Future<void> saveTokenForUser([String? uid]) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    final targetUid = uid ?? currentUser?.uid;
    if (targetUid == null || targetUid.trim().isEmpty) return;

    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.trim().isEmpty) return;
      final cleanToken = token.trim();

      await FirebaseFirestore.instance
          .collection('users')
          .doc(targetUid)
          .set({
            'fcmToken': cleanToken,
            'fcmTokens': FieldValue.arrayUnion([cleanToken]),
            'fcmTokensByApp.stayfix_job': FieldValue.arrayUnion([cleanToken]),
            'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('PushNotificationService: Error saving FCM token: $e');
    }
  }

  static void _setupTokenSavingListeners() {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      unawaited(saveTokenForUser(user.uid));
    }

    _tokenRefreshSubscription?.cancel();
    _tokenRefreshSubscription = FirebaseMessaging.instance.onTokenRefresh.listen(
      (token) {
        final currentUser = FirebaseAuth.instance.currentUser;
        if (currentUser != null) {
          unawaited(saveTokenForUser(currentUser.uid));
        }
      },
    );

    _authSubscription?.cancel();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((
      user,
    ) {
      if (user != null) {
        unawaited(saveTokenForUser(user.uid));
      }
    });
  }


  /// Removes the device FCM token on logout so it no longer receives pushes.
  static Future<void> removeTokenForCurrentUser() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.trim().isEmpty) return;
      final cleanToken = token.trim();
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'fcmTokens': FieldValue.arrayRemove([cleanToken]),
        'fcmTokensByApp.stayfix_job': FieldValue.arrayRemove([cleanToken]),
      });
    } catch (e) {
      debugPrint('PushNotificationService: Error removing FCM token: \$e');
    }
  }

  static Future<void> sendNotificationToParticipants({
    required List<String> participantIds,
    required String senderName,
    required String messageText,
    required String conversationId,
    List<String>? mutedBy,
  }) async {
    try {
      final currentUid = FirebaseAuth.instance.currentUser?.uid;
      final mutedList = mutedBy ?? const <String>[];

      final targetParticipantIds = participantIds.where((id) {
        if (currentUid != null && id == currentUid) return false;
        if (mutedList.contains(id)) return false;
        return true;
      }).toList();

      if (targetParticipantIds.isEmpty) return;

      final Set<String> tokensSet = <String>{};

      for (final participantId in targetParticipantIds) {
        try {
          final userDoc = await FirebaseFirestore.instance
              .collection('users')
              .doc(participantId)
              .get();
          if (!userDoc.exists || userDoc.data() == null) continue;

          final data = userDoc.data()!;

          // Prefer app-scoped tokens for stayfix_job
          var addedScopedToken = false;
          final fcmTokensByApp = data['fcmTokensByApp'];
          if (fcmTokensByApp is Map) {
            final appTokens = fcmTokensByApp['stayfix_job'];
            if (appTokens is List && appTokens.isNotEmpty) {
              for (final t in appTokens) {
                final str = t?.toString().trim();
                if (str != null && str.isNotEmpty) {
                  tokensSet.add(str);
                  addedScopedToken = true;
                }
              }
            }
          }
          // Fallback to legacy flat tokens if no scoped token found
          if (!addedScopedToken) {
            final singleToken = data['fcmToken']?.toString().trim();
            if (singleToken != null && singleToken.isNotEmpty) {
              tokensSet.add(singleToken);
            }
            final arrayTokens = data['fcmTokens'];
            if (arrayTokens is List) {
              for (final t in arrayTokens) {
                final str = t?.toString().trim();
                if (str != null && str.isNotEmpty) {
                  tokensSet.add(str);
                }
              }
            }
          }
        } catch (e) {
          debugPrint(
            'PushNotificationService: Error fetching token for participant $participantId: $e',
          );
        }
      }

      if (tokensSet.isEmpty) return;

      final url = Uri.parse('https://media.stayfix.co/api/push/send');
      final body = jsonEncode({
        'tokens': tokensSet.toList(),
        'title': senderName,
        'body': messageText,
        'conversationId': conversationId,
        'targetApp': 'stayfix_job',
      });

      final response = await http
          .post(
            url,
            headers: const {'Content-Type': 'application/json'},
            body: body,
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        debugPrint(
          'PushNotificationService: push send returned HTTP ${response.statusCode} - ${response.body}',
        );
      }
    } catch (e) {
      debugPrint('PushNotificationService: Failed to send push notification: $e');
    }
  }
}

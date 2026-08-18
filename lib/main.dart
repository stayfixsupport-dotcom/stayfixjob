import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'screens/app_launch_screen.dart';
import 'screens/auth_screen.dart';
import 'screens/main_shell.dart';
import 'services/app_env.dart';
import 'services/app_notification_service.dart';
import 'services/location_tracking_service.dart';
import 'services/push_notification_service.dart';
import 'widgets/device_lock_gate.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppEnv.load();
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    await PushNotificationService.initialize();
  } catch (error, stackTrace) {
    debugPrint('Firebase initialization failed: $error');
    debugPrintStack(stackTrace: stackTrace);
    rethrow;
  }

  FirebaseMessaging.onBackgroundMessage(pushNotificationBackgroundHandler);

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool _notificationsBootstrapped = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_notificationsBootstrapped) return;
    _notificationsBootstrapped = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_initializeNotifications());
    });
  }

  Future<void> _initializeNotifications() async {
    try {
      await AppNotificationService.initialize(navigatorKey: appNavigatorKey);
      LocationTrackingService.instance.initialize();
    } catch (error, stackTrace) {
      debugPrint('Notification/Location initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  @override
  Widget build(BuildContext context) {
    final initialScreen = FirebaseAuth.instance.currentUser == null
        ? const AuthScreen()
        : const DeviceLockGate(child: MainShell());

    return MaterialApp(
      title: 'Stayfix Job',
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigatorKey,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blueGrey,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: AppLaunchScreen(nextScreen: initialScreen),
    );
  }
}

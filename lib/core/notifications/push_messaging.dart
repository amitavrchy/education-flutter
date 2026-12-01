import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/auth_controller.dart';
import '../../features/notifications/data/remote_notifications.dart';
import '../../firebase_options.dart';
import '../config/env.dart';
import '../network/network_providers.dart';

/// Server push (Firebase Cloud Messaging) in API mode: registers this device's token with the
/// backend (`POST /notifications/devices`) after sign-in, shows pushes that arrive while the app
/// is open, and opens the matching screen when a push is tapped.
class PushMessaging {
  PushMessaging._();

  static final instance = PushMessaging._();

  static const _channel = AndroidNotificationDetails(
    'shikkhaai_updates',
    'আপডেট',
    channelDescription: 'ফল, অ্যাসাইনমেন্ট, শিক্ষকের মতামত ও অন্যান্য আপডেট',
    importance: Importance.high,
    priority: Priority.high,
  );

  final _local = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  String? _registered;
  void Function(String route)? _open;
  StreamSubscription<String>? _refresh;

  static bool get supported => !Env.useMockApi && !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Called once from `main` before `runApp`.
  Future<void> init() async {
    if (!supported || _ready) return;
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
        ),
        onDidReceiveNotificationResponse: (r) => _route(r.payload),
      );
      await _local
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(const AndroidNotificationChannel('shikkhaai_updates', 'আপডেট', importance: Importance.high));
      // While the app is open the OS does not show the push, so show it ourselves.
      FirebaseMessaging.onMessage.listen((m) {
        final n = m.notification;
        if (n == null) return;
        _local.show(
          id: m.hashCode,
          title: n.title,
          body: n.body,
          notificationDetails: const NotificationDetails(android: _channel, iOS: DarwinNotificationDetails()),
          payload: m.data['href'] as String?,
        );
      });
      FirebaseMessaging.onMessageOpenedApp.listen((m) => _route(m.data['href'] as String?));
      _ready = true;
    } on Object catch (e) {
      debugPrint('Push init failed: $e');
    }
  }

  void _route(String? href) {
    final route = RemoteNotifications.routeOf(href);
    if (route != null) _open?.call(route);
  }

  /// Sets how a tapped push opens a screen (the app passes its router).
  Future<void> attach(void Function(String route) open) async {
    if (_open != null) {
      _open = open;
      return;
    }
    _open = open;
    if (!_ready) return;
    // A push tapped while the app was closed.
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) _route(initial.data['href'] as String?);
  }

  Future<void> onSignedIn(Ref ref) async {
    if (!_ready) return;
    try {
      final messaging = FirebaseMessaging.instance;
      // Register first: the token does not depend on the permission, and the permission prompt
      // waits for the user (a pending dialog must not hold back the registration).
      // Registration tokens (not FIDs): the backend sends with firebase-admin multicast, which takes tokens.
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null) await _register(ref, token);
      // ignore: deprecated_member_use
      _refresh ??= messaging.onTokenRefresh.listen((t) => _register(ref, t));
      unawaited(messaging.requestPermission());
    } on Object catch (e) {
      debugPrint('Push registration failed: $e');
    }
  }

  Future<void> _register(Ref ref, String token) async {
    if (_registered == token) return;
    await ref.read(apiClientProvider).post(
      '/notifications/devices',
      body: {'token': token, 'platform': Platform.isIOS ? 'ios' : 'android'},
      parse: (d) => d,
    );
    _registered = token;
  }

  /// Drops the token so this device stops getting the previous user's pushes.
  Future<void> onSignedOut() async {
    if (!_ready || _registered == null) return;
    _registered = null;
    await _refresh?.cancel();
    _refresh = null;
    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } on Object {
      // Best effort; the server prunes dead tokens on the next send.
    }
  }
}

/// Watched by the app shell: keeps push registration in step with the session.
final pushBootstrapProvider = Provider<void>((ref) {
  if (!PushMessaging.supported) return;
  ref.listen<AuthState>(authControllerProvider, (prev, next) {
    if (next is Authenticated && prev is! Authenticated) {
      unawaited(PushMessaging.instance.onSignedIn(ref));
    } else if (next is! Authenticated && prev is Authenticated) {
      unawaited(PushMessaging.instance.onSignedOut());
    }
  }, fireImmediately: true);
});

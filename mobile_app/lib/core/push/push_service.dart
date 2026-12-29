import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api_client.dart';

const _canalAndroid = AndroidNotificationChannel(
  'redevita_push',
  'Notificações RedeVita',
  description: 'Alertas de doações, campanhas e feed comunitário',
  importance: Importance.high,
);

class PushService {
  PushService(this._api);

  final ApiClient _api;
  final FlutterLocalNotificationsPlugin _local = FlutterLocalNotificationsPlugin();
  StreamSubscription<String>? _tokenSub;
  StreamSubscription<RemoteMessage>? _msgSub;
  StreamSubscription<RemoteMessage>? _openSub;
  bool _initialized = false;
  bool _fcmAtivo = false;

  bool get fcmAtivo => _fcmAtivo;

  String get _plataforma {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.macOS:
        return 'macos';
      case TargetPlatform.windows:
        return 'windows';
      case TargetPlatform.linux:
        return 'linux';
      default:
        return 'android';
    }
  }

  Future<void> init({void Function()? onEvent}) async {
    if (_initialized || kIsWeb) return;
    _initialized = true;
    try {
      await _configurarNotificacoesLocais();
    } catch (_) {}
    final suportado = defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
    if (!suportado) return;
    try {
      await Firebase.initializeApp();
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      final token = await messaging.getToken();
      if (token != null) await _registrarToken(token);
      _tokenSub = messaging.onTokenRefresh.listen(_registrarToken);
      _msgSub = FirebaseMessaging.onMessage.listen((msg) async {
        onEvent?.call();
        final n = msg.notification;
        if (n != null) {
          await _local.show(
            n.hashCode,
            n.title,
            n.body,
            NotificationDetails(
              android: AndroidNotificationDetails(
                _canalAndroid.id,
                _canalAndroid.name,
                channelDescription: _canalAndroid.description,
                importance: Importance.high,
                priority: Priority.high,
                icon: '@mipmap/ic_launcher',
              ),
              iOS: const DarwinNotificationDetails(),
              macOS: const DarwinNotificationDetails(),
            ),
          );
        }
      });
      _openSub = FirebaseMessaging.onMessageOpenedApp.listen((_) => onEvent?.call());
      _fcmAtivo = true;
    } catch (_) {
      _fcmAtivo = false;
    }
  }

  Future<void> _configurarNotificacoesLocais() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings();
    await _local.initialize(
      const InitializationSettings(android: android, iOS: darwin, macOS: darwin),
    );
    final androidPlugin = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();
    await androidPlugin?.createNotificationChannel(_canalAndroid);
  }

  Future<void> notificarLocal(String titulo, String corpo) async {
    try {
      await _local.show(
        titulo.hashCode,
        titulo,
        corpo,
        const NotificationDetails(),
      );
    } catch (_) {}
  }

  Future<void> _registrarToken(String token) async {
    try {
      await _api.post('/api/v1/devices/register', body: {'token': token, 'plataforma': _plataforma});
    } catch (_) {}
  }

  Future<void> dispose() async {
    await _tokenSub?.cancel();
    await _msgSub?.cancel();
    await _openSub?.cancel();
  }
}

final pushServiceProvider = Provider<PushService>((ref) {
  final service = PushService(ref.watch(apiClientProvider));
  ref.onDispose(service.dispose);
  return service;
});

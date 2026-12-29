import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api_client.dart';

class PendingItem {
  final String id;
  final String path;
  final Map<String, dynamic> body;
  final Map<String, String> headers;
  int tentativas;

  PendingItem({
    required this.id,
    required this.path,
    required this.body,
    required this.headers,
    this.tentativas = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': path,
        'body': body,
        'headers': headers,
        'tentativas': tentativas,
      };

  factory PendingItem.fromJson(Map<String, dynamic> json) => PendingItem(
        id: json['id']?.toString() ?? '',
        path: json['path']?.toString() ?? '',
        body: (json['body'] as Map?)?.cast<String, dynamic>() ?? {},
        headers: (json['headers'] as Map?)?.cast<String, String>() ?? {},
        tentativas: json['tentativas'] is int ? json['tentativas'] as int : 0,
      );
}

enum SubmitResult { enviado, enfileirado }

class OfflineQueue {
  OfflineQueue(this._api);

  final ApiClient _api;
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _key = 'redevita_offline_queue';

  final List<PendingItem> _items = [];
  final _countController = StreamController<int>.broadcast();
  bool _carregou = false;
  bool _enviando = false;

  Stream<int> get pendingCount => _countController.stream;
  int get length => _items.length;

  String _novoId() => '${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(1 << 32)}';

  Future<void> _garantirCarga() async {
    if (_carregou) return;
    _carregou = true;
    try {
      final raw = await _storage.read(key: _key);
      if (raw != null && raw.isNotEmpty) {
        final lista = jsonDecode(raw) as List;
        _items.addAll(lista.map((e) => PendingItem.fromJson((e as Map).cast<String, dynamic>())));
      }
    } catch (_) {}
    _emitir();
  }

  void _emitir() => _countController.add(_items.length);

  Future<void> _persistir() async {
    try {
      await _storage.write(key: _key, value: jsonEncode(_items.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  bool _erroDeRede(Object e) {
    if (e is DioException) {
      return e.type != DioExceptionType.badResponse;
    }
    if (e is ApiException) return e.statusCode == 0;
    return false;
  }

  Future<SubmitResult> submit(String path, Map<String, dynamic> body) async {
    await _garantirCarga();
    final headers = {'Idempotency-Key': _novoId()};
    try {
      await _api.post(path, body: body, headers: headers);
      return SubmitResult.enviado;
    } catch (e) {
      if (!_erroDeRede(e)) rethrow;
      _items.add(PendingItem(id: headers['Idempotency-Key']!, path: path, body: body, headers: headers));
      await _persistir();
      _emitir();
      return SubmitResult.enfileirado;
    }
  }

  Future<void> flush() async {
    await _garantirCarga();
    if (_enviando || _items.isEmpty) return;
    _enviando = true;
    try {
      var i = 0;
      while (i < _items.length) {
        final item = _items[i];
        item.tentativas++;
        try {
          await _api.post(item.path, body: item.body, headers: item.headers);
          _items.removeAt(i);
        } catch (e) {
          if (_erroDeRede(e)) break;
          _items.removeAt(i);
        }
      }
      await _persistir();
      _emitir();
    } finally {
      _enviando = false;
    }
  }
}

final offlineQueueProvider = Provider<OfflineQueue>((ref) {
  return OfflineQueue(ref.watch(apiClientProvider));
});

final pendingCountProvider = StreamProvider<int>((ref) {
  return ref.watch(offlineQueueProvider).pendingCount;
});

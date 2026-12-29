import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final String? code;
  final dynamic details;

  ApiException({
    required this.statusCode,
    required this.message,
    this.code,
    this.details,
  });

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;

  @override
  String toString() => message;
}

class TokenStorage {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _tokenKey = 'redevita_token';
  static const _userKey = 'redevita_user';

  static Future<String?> readToken() => _storage.read(key: _tokenKey);
  static Future<void> writeToken(String token) => _storage.write(key: _tokenKey, value: token);
  static Future<void> deleteToken() => _storage.delete(key: _tokenKey);

  static Future<Map<String, dynamic>?> readUser() async {
    final raw = await _storage.read(key: _userKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> writeUser(Map<String, dynamic> user) =>
      _storage.write(key: _userKey, value: jsonEncode(user));

  static Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _userKey);
  }
}

class ApiClient {
  static String get baseUrl {
    const defined = String.fromEnvironment('API_BASE_URL');
    if (defined.isNotEmpty) return defined;
    if (kIsWeb) return '';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'http://10.0.2.2:5000';
      case TargetPlatform.iOS:
        return 'http://localhost:5000';
      default:
        return 'http://127.0.0.1:5000';
    }
  }

  late final Dio dio;

  ApiClient() {
    dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 30),
        headers: {'Accept': 'application/json'},
      ),
    );
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await TokenStorage.readToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final status = error.response?.statusCode;
          final path = error.requestOptions.path;
          final jaTentou = error.requestOptions.extra['retry_401'] == true;
          final rotasAuth = path.contains('/auth/login') || path.contains('/auth/register') || path.contains('/auth/refresh');
          if (status == 401 && !jaTentou && !rotasAuth && await _tentarRefresh()) {
            error.requestOptions.extra['retry_401'] = true;
            try {
              final response = await dio.fetch(error.requestOptions);
              return handler.resolve(response);
            } catch (e) {
              if (e is DioException) return handler.next(_normalizeError(e));
              return handler.next(error);
            }
          }
          handler.next(_normalizeError(error));
        },
      ),
    );
  }

  Future<bool> _tentarRefresh() async {
    final token = await TokenStorage.readToken();
    if (token == null || token.isEmpty) return false;
    try {
      final dioSimples = Dio(BaseOptions(baseUrl: baseUrl));
      final response = await dioSimples.post(
        '/api/v1/auth/refresh',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      final data = response.data;
      String? novoToken;
      if (data is Map<String, dynamic>) {
        final dados = data['dados'];
        if (dados is Map<String, dynamic>) novoToken = dados['token']?.toString();
        novoToken ??= data['token']?.toString();
      }
      if (novoToken != null && novoToken.isNotEmpty) {
        await TokenStorage.writeToken(novoToken);
        return true;
      }
    } catch (_) {}
    return false;
  }

  DioException _normalizeError(DioException error) {
    final response = error.response;
    if (response == null) {
      return DioException(
        requestOptions: error.requestOptions,
        type: error.type,
        error: ApiException(
          statusCode: 0,
          message: 'Sem conexão com o servidor. Verifique a URL da API.',
        ),
      );
    }
    String message = 'Erro ao processar requisição.';
    String? code;
    dynamic details;
    final data = response.data;
    if (data is Map<String, dynamic>) {
      final erro = data['erro'];
      if (erro is Map<String, dynamic>) {
        message = erro['mensagem']?.toString() ?? message;
        code = erro['codigo']?.toString();
        details = erro['detalhes'];
      } else if (data['mensagem'] != null) {
        message = data['mensagem'].toString();
      }
    }
    return DioException(
      requestOptions: error.requestOptions,
      response: response,
      type: error.type,
      error: ApiException(
        statusCode: response.statusCode ?? 500,
        message: message,
        code: code,
        details: details,
      ),
    );
  }

  dynamic unwrap(dynamic data) {
    if (data is Map<String, dynamic>) {
      final ok = data['sucesso'] == true || data['success'] == true;
      if (data.containsKey('dados')) return data['dados'];
      if (data.containsKey('data')) return data['data'];
      return ok ? data : data;
    }
    return data;
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    final response = await dio.get(path, queryParameters: query);
    return unwrap(response.data);
  }

  Future<dynamic> post(String path, {dynamic body, Map<String, String>? headers}) async {
    final response = await dio.post(path, data: body, options: Options(headers: headers));
    return unwrap(response.data);
  }

  Future<dynamic> delete(String path) async {
    final response = await dio.delete(path);
    return unwrap(response.data);
  }
}

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  final AuthStatus status;
  final Map<String, dynamic>? usuario;
  final String? error;

  const AuthState({
    this.status = AuthStatus.unknown,
    this.usuario,
    this.error,
  });

  String get cargo => usuario?['cargo']?.toString() ?? '';
  String get nome => usuario?['nome']?.toString() ?? '';
  String get email => usuario?['email']?.toString() ?? '';
  bool get isAdmin => cargoNormalizado(cargo) == 'admin';
  bool get isFarmacia => usuario?['farmacia_id'] != null;
  String? get farmaciaNome => usuario?['farmacia_nome']?.toString();
  bool get canDispense =>
      isAdmin || cargoNormalizado(cargo) == 'farmaceutico';
  bool get canPrescribe =>
      isAdmin || cargoNormalizado(cargo) == 'medico';
  bool get canApprove => canDispense;

  AuthState copyWith({AuthStatus? status, Map<String, dynamic>? usuario, String? error}) {
    return AuthState(
      status: status ?? this.status,
      usuario: usuario ?? this.usuario,
      error: error,
    );
  }
}

String cargoNormalizado(String cargo) {
  const mapa = {
    'admin': 'admin',
    'operador': 'operador',
    'receptor': 'operador',
    'voluntario': 'voluntario',
    'medico': 'medico',
    'farmaceutico': 'farmaceutico',
    'doador': 'doador',
  };
  final chave = cargo.trim().toLowerCase();
  return mapa[chave] ?? chave;
}

class AuthController extends StateNotifier<AuthState> {
  final ApiClient _api;

  AuthController(this._api) : super(const AuthState()) {
    _restore();
  }

  Future<void> _restore() async {
    final token = await TokenStorage.readToken();
    final user = await TokenStorage.readUser();
    if (token != null && token.isNotEmpty && user != null) {
      state = AuthState(status: AuthStatus.authenticated, usuario: user);
      try {
        final fresh = await _api.get('/api/v1/auth/me');
        if (fresh is Map<String, dynamic>) {
          await TokenStorage.writeUser(fresh);
          state = AuthState(status: AuthStatus.authenticated, usuario: fresh);
        }
      } catch (_) {}
    } else {
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  Future<bool> login(String cpf, String senha) async {
    try {
      final data = await _api.post('/api/v1/auth/login', body: {'cpf': cpf, 'senha': senha});
      if (data is Map<String, dynamic>) {
        final token = data['token']?.toString();
        final usuario = data['usuario'];
        if (token != null && usuario is Map<String, dynamic>) {
          await TokenStorage.writeToken(token);
          await TokenStorage.writeUser(Map<String, dynamic>.from(usuario));
          state = AuthState(status: AuthStatus.authenticated, usuario: Map<String, dynamic>.from(usuario));
          return true;
        }
      }
      state = state.copyWith(error: 'Resposta inesperada do servidor.');
      return false;
    } on DioException catch (e) {
      state = state.copyWith(error: _extractMessage(e));
      return false;
    } catch (e) {
      state = state.copyWith(error: 'Erro de conexão. Tente novamente.');
      return false;
    }
  }

  Future<bool> register({
    required String nome,
    required String cpf,
    required String email,
    required String senha,
    required String confirmarSenha,
  }) async {
    try {
      await _api.post('/api/v1/auth/register', body: {
        'nome': nome,
        'cpf': cpf,
        'email': email,
        'senha': senha,
        'confirmar_senha': confirmarSenha,
      });
      return await login(cpf, senha);
    } on DioException catch (e) {
      state = state.copyWith(error: _extractMessage(e));
      return false;
    } catch (_) {
      state = state.copyWith(error: 'Erro de conexão. Tente novamente.');
      return false;
    }
  }

  Future<void> logout() async {
    try {
      await _api.post('/api/v1/auth/logout');
    } catch (_) {}
    await TokenStorage.clear();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  String _extractMessage(DioException e) {
    final err = e.error;
    if (err is ApiException) return err.message;
    return 'Erro ao autenticar.';
  }
}

final authControllerProvider = StateNotifierProvider<AuthController, AuthState>((ref) {
  return AuthController(ref.watch(apiClientProvider));
});

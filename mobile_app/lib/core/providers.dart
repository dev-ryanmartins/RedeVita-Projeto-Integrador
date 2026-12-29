import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';

final dataVersionProvider = StateProvider<int>((ref) => 0);

final dashboardProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
    ref.watch(dataVersionProvider);
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/dashboard');
  return data is Map<String, dynamic> ? data : <String, dynamic>{};
});

final inventarioProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, ({String search, String tarja, String semaforo})>((ref, params) async {
    ref.watch(dataVersionProvider);
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/inventario', query: {
    'limit': 100,
    'search': params.search,
    'tarja': params.tarja,
    'semaforo': params.semaforo,
  });
  return data is Map<String, dynamic> ? data : <String, dynamic>{'medicamentos': []};
});

final medicamentoBuscaProvider = FutureProvider.autoDispose
    .family<List<dynamic>, String>((ref, termo) async {
    ref.watch(dataVersionProvider);
  if (termo.length < 2) return [];
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/medicamentos/buscar', query: {'q': termo});
  return data is List ? data : [];
});

final doacoesProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
    ref.watch(dataVersionProvider);
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/doacoes', query: {'limit': 100});
  return data is Map<String, dynamic> ? data : <String, dynamic>{'doacoes': []};
});

final pacientesProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, search) async {
    ref.watch(dataVersionProvider);
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/pacientes', query: {'limit': 100, 'search': search});
  return data is Map<String, dynamic> ? data : <String, dynamic>{'pacientes': []};
});

final medicosProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
    ref.watch(dataVersionProvider);
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/medicos', query: {'limit': 100});
  return data is Map<String, dynamic> ? data : <String, dynamic>{'medicos': []};
});

final farmaciasProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, search) async {
    ref.watch(dataVersionProvider);
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/farmacias', query: {'limit': 100, 'search': search});
  return data is Map<String, dynamic> ? data : <String, dynamic>{'farmacias': []};
});

final instituicoesProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
    ref.watch(dataVersionProvider);
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/instituicoes', query: {'limit': 100});
  return data is Map<String, dynamic> ? data : <String, dynamic>{'instituicoes': []};
});

final prescricoesProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, status) async {
    ref.watch(dataVersionProvider);
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/prescricoes', query: {'status': status});
  return data is Map<String, dynamic> ? data : <String, dynamic>{'prescricoes': []};
});

final reservasProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, status) async {
    ref.watch(dataVersionProvider);
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/reservas', query: {'status': status});
  return data is Map<String, dynamic> ? data : <String, dynamic>{'reservas': []};
});

final mapaProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
    ref.watch(dataVersionProvider);
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/mapa/estabelecimentos');
  return data is Map<String, dynamic> ? data : <String, dynamic>{'pontos': []};
});

final usuariosProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
    ref.watch(dataVersionProvider);
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/usuarios', query: {'limit': 100});
  return data is Map<String, dynamic> ? data : <String, dynamic>{'usuarios': []};
});

final logsProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
    ref.watch(dataVersionProvider);
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/logs', query: {'limit': 100});
  return data is Map<String, dynamic> ? data : <String, dynamic>{'logs': []};
});

final genericListProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, ({String endpoint, String search})>((ref, params) async {
    ref.watch(dataVersionProvider);
  final api = ref.watch(apiClientProvider);
  final data = await api.get(params.endpoint, query: {'limit': 100, 'search': params.search});
  return data is Map<String, dynamic> ? data : <String, dynamic>{};
});

final buscaProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, termo) async {
    ref.watch(dataVersionProvider);
  if (termo.length < 2) {
    return {'medicamentos': [], 'pacientes': [], 'medicos': [], 'farmacias': []};
  }
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/busca', query: {'q': termo});
  return data is Map<String, dynamic>
      ? data
      : {'medicamentos': [], 'pacientes': [], 'medicos': [], 'farmacias': []};
});

final feedProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  ref.watch(dataVersionProvider);
  final api = ref.watch(apiClientProvider);
  final data = await api.get('/api/v1/feed', query: {'limite': 100});
  return data is Map<String, dynamic> ? data : <String, dynamic>{'itens': []};
});

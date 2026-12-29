import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/auth.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../shared/widgets/badges.dart';
import '../../shared/widgets/inputs.dart';
import '../../shared/widgets/states.dart';

class UsersPage extends ConsumerWidget {
  const UsersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usuarios = ref.watch(usuariosProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Usuários')),
      body: usuarios.when(
        loading: () => const LoadingView(message: 'Carregando usuários...'),
        error: (e, _) => ErrorView(message: 'Erro ao carregar usuários.', onRetry: () => ref.invalidate(usuariosProvider)),
        data: (data) {
          final lista = (data['usuarios'] as List?) ?? [];
          if (lista.isEmpty) return const EmptyView(message: 'Nenhum usuário encontrado.');
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(usuariosProvider),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: lista.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final u = lista[i] as Map<String, dynamic>;
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: RedeVitaColors.primary.withOpacity(0.2),
                      child: Text(
                        (u['nome']?.toString() ?? '?')[0].toUpperCase(),
                        style: const TextStyle(color: RedeVitaColors.primary, fontWeight: FontWeight.w700),
                      ),
                    ),
                    title: Text(u['nome']?.toString() ?? '—', style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      '${u['email'] ?? ''} · ${u['cargo'] ?? ''}',
                      style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 12),
                    ),
                    trailing: StatusPill(status: u['ativo'] == false ? 'inativo' : 'ativo'),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class LogsPage extends ConsumerWidget {
  const LogsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(logsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Logs de auditoria')),
      body: logs.when(
        loading: () => const LoadingView(message: 'Carregando logs...'),
        error: (e, _) => ErrorView(message: 'Erro ao carregar logs.', onRetry: () => ref.invalidate(logsProvider)),
        data: (data) {
          final lista = (data['logs'] as List?) ?? [];
          if (lista.isEmpty) return const EmptyView(message: 'Nenhum log registrado.');
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(logsProvider),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: lista.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final l = lista[i] as Map<String, dynamic>;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(l['acao']?.toString() ?? l['evento']?.toString() ?? '—',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            ),
                            Text(l['data']?.toString() ?? '',
                                style: const TextStyle(fontSize: 11, color: RedeVitaColors.textMuted)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l['detalhes']?.toString() ?? l['descricao']?.toString() ?? l['usuario']?.toString() ?? '',
                          style: const TextStyle(fontSize: 12, color: RedeVitaColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Perfil')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 36,
                    backgroundColor: RedeVitaColors.primary.withOpacity(0.2),
                    child: Text(
                      (auth.nome.isNotEmpty ? auth.nome[0] : '?').toUpperCase(),
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: RedeVitaColors.primary),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(auth.nome, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(auth.email, style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 13)),
                  const SizedBox(height: 8),
                  StatusPill(status: auth.cargo),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.badge_outlined),
                  title: const Text('Cargo'),
                  trailing: Text(auth.cargo, style: const TextStyle(color: RedeVitaColors.textMuted)),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.business_outlined),
                  title: const Text('Farmácia vinculada'),
                  trailing: Text(
                    auth.isFarmacia ? (auth.farmaciaNome ?? 'Vinculada') : '—',
                    style: const TextStyle(color: RedeVitaColors.textMuted),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.dns_outlined),
                  title: const Text('Servidor API'),
                  trailing: Text(apiBaseUrlShort, style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 11)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppButton(
            label: 'Sair',
            icon: Icons.logout,
            danger: true,
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
          ),
        ],
      ),
    );
  }
}

String get apiBaseUrlShort {
  final url = ApiClient.baseUrl;
  if (url.isEmpty) return 'mesma origem';
  return Uri.parse(url).host;
}

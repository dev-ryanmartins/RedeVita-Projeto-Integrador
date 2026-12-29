import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth.dart';
import '../../core/offline/offline_queue.dart';
import '../../core/push/push_service.dart';
import '../../core/realtime/realtime_providers.dart';
import '../../core/realtime/realtime_service.dart';
import '../../core/responsive.dart';
import '../../core/theme.dart';

class NavItem {
  final String label;
  final IconData icon;
  final String route;
  final String section;

  const NavItem(this.label, this.icon, this.route, this.section);
}

const navSections = <String, List<NavItem>>{
  'Principal': [
    NavItem('Dashboard', Icons.dashboard_outlined, '/dashboard', 'Principal'),
    NavItem('Inventário', Icons.inventory_2_outlined, '/inventario', 'Principal'),
    NavItem('Triagem', Icons.qr_code_scanner, '/triagem', 'Principal'),
    NavItem('Doações', Icons.volunteer_activism_outlined, '/doacoes', 'Principal'),
    NavItem('Pacientes', Icons.personal_injury_outlined, '/pacientes', 'Principal'),
    NavItem('Médicos', Icons.medical_services_outlined, '/medicos', 'Principal'),
    NavItem('Farmácias', Icons.local_pharmacy_outlined, '/farmacias', 'Principal'),
  ],
  'Análise': [
    NavItem('Mapa', Icons.map_outlined, '/mapa', 'Análise'),
    NavItem('IoT', Icons.sensors_outlined, '/iot', 'Análise'),
    NavItem('Relatórios', Icons.bar_chart_outlined, '/relatorios', 'Análise'),
  ],
  'Clínico': [
    NavItem('Prescrições', Icons.receipt_long_outlined, '/prescricoes', 'Clínico'),
    NavItem('Reservas', Icons.bookmark_outline, '/reservas', 'Clínico'),
    NavItem('Busca', Icons.search, '/busca', 'Clínico'),
  ],
  'Comunidade': [
    NavItem('Feed', Icons.dynamic_feed_outlined, '/feed', 'Comunidade'),
    NavItem('Campanhas', Icons.campaign_outlined, '/campanhas', 'Comunidade'),
    NavItem('Impacto Social', Icons.favorite_outline, '/impacto', 'Comunidade'),
    NavItem('Ajuda', Icons.help_outline, '/ajuda', 'Comunidade'),
  ],
  'Administração': [
    NavItem('Usuários', Icons.manage_accounts_outlined, '/admin/usuarios', 'Administração'),
    NavItem('Logs', Icons.receipt_outlined, '/admin/logs', 'Administração'),
    NavItem('Notificações', Icons.notifications_outlined, '/admin/notificacoes', 'Administração'),
  ],
};

final allNavItems = [for (final items in navSections.values) ...items];

const bottomNavRoutes = ['/dashboard', '/inventario', '/doacoes', '/mapa', '/perfil'];

class AppShell extends ConsumerStatefulWidget {
  final Widget child;

  const AppShell({super.key, required this.child});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with WidgetsBindingObserver {
  int _bottomIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(realtimeServiceProvider).start();
      ref.read(pushServiceProvider).init(onEvent: () => bumpDataVersion(ref));
      ref.read(offlineQueueProvider).flush();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(realtimeServiceProvider).start();
      ref.read(offlineQueueProvider).flush();
    }
  }

  int _indexForLocation(String location) {
    for (var i = 0; i < bottomNavRoutes.length; i++) {
      if (location.startsWith(bottomNavRoutes[i])) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    _bottomIndex = _indexForLocation(location);
    final auth = ref.watch(authControllerProvider);
    ref.listen(realtimeEventsProvider, (_, next) {
      bumpDataVersion(ref);
      final evento = next.valueOrNull;
      if (evento == null) return;
      ref.read(offlineQueueProvider).flush();
      if (defaultTargetPlatform == TargetPlatform.windows && evento.type != 'novo_evento') {
        const rotulos = {
          'medicamento_atualizado': 'Inventário atualizado',
          'doacao_atualizada': 'Doação atualizada',
          'cadastro_atualizado': 'Cadastro atualizado',
          'feed_atualizado': 'Novo item no feed',
          'receita_atualizada': 'Receita atualizada',
          'reserva_atualizada': 'Reserva atualizada',
          'oferta_atualizada': 'Oferta atualizada',
          'entrega_atualizada': 'Entrega atualizada',
          'necessidade_atualizada': 'Necessidade atualizada',
        };
        ref.read(pushServiceProvider).notificarLocal(
              'RedeVita',
              rotulos[evento.type] ?? 'Atualização em tempo real',
            );
      }
    });
    final rtStatus = ref.watch(realtimeStatusProvider).valueOrNull ?? RealtimeStatus.disconnected;

    if (Responsive.isDesktop(context)) {
      return Scaffold(
        body: Row(
          children: [
            _Sidebar(currentPath: location),
            const VerticalDivider(width: 1, color: RedeVitaColors.border),
            Expanded(
              child: Column(
                children: [
                  _RealtimeBar(status: rtStatus),
                  const _PendingBar(),
                  Expanded(child: widget.child),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      drawer: _MobileDrawer(currentPath: location, usuario: auth.usuario),
      body: Column(
        children: [
          _RealtimeBar(status: rtStatus),
          const _PendingBar(),
          Expanded(child: widget.child),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _bottomIndex,
        onDestinationSelected: (i) => context.go(bottomNavRoutes[i]),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Inventário'),
          NavigationDestination(icon: Icon(Icons.volunteer_activism_outlined), label: 'Doações'),
          NavigationDestination(icon: Icon(Icons.map_outlined), label: 'Mapa'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Perfil'),
        ],
      ),
    );
  }
}

class _Sidebar extends ConsumerWidget {
  final String currentPath;

  const _Sidebar({required this.currentPath});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return Container(
      width: 260,
      color: RedeVitaColors.bgCard,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [RedeVitaColors.primary, Color(0xFF0284C7)],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.medical_services, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('RedeVita',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: RedeVitaColors.primary)),
                      Text('Gestão de Medicamentos',
                          style: TextStyle(fontSize: 10, color: RedeVitaColors.textMuted)),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final entry in navSections.entries) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 14, 8, 4),
                      child: Text(
                        entry.key.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: RedeVitaColors.textMuted,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    for (final item in entry.value)
                      _NavTile(
                        item: item,
                        selected: currentPath.startsWith(item.route),
                        onTap: () => context.go(item.route),
                      ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            _UserFooter(auth: auth),
          ],
        ),
      ),
    );
  }
}

class _RealtimeBar extends StatelessWidget {
  final RealtimeStatus status;

  const _RealtimeBar({required this.status});

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      RealtimeStatus.connected => (RedeVitaColors.success, 'Ao vivo'),
      RealtimeStatus.connecting => (RedeVitaColors.warning, 'Conectando...'),
      RealtimeStatus.reconnecting => (RedeVitaColors.warning, 'Reconectando...'),
      RealtimeStatus.disconnected => (RedeVitaColors.danger, 'Offline'),
    };
    return Container(
      height: 22,
      width: double.infinity,
      color: RedeVitaColors.bgCard,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _PendingBar extends ConsumerWidget {
  const _PendingBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendentes = ref.watch(pendingCountProvider).valueOrNull ?? 0;
    if (pendentes <= 0) return const SizedBox.shrink();
    return Container(
      height: 22,
      width: double.infinity,
      color: RedeVitaColors.warning.withOpacity(0.15),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          const Icon(Icons.cloud_upload_outlined, size: 12, color: RedeVitaColors.warning),
          const SizedBox(width: 6),
          Text(
            '$pendentes ${pendentes == 1 ? 'publicação pendente' : 'publicações pendentes'} — enviando ao reconectar',
            style: const TextStyle(fontSize: 10, color: RedeVitaColors.warning, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  final NavItem item;
  final bool selected;
  final VoidCallback onTap;

  const _NavTile({required this.item, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: selected ? RedeVitaColors.primary.withOpacity(0.15) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  item.icon,
                  size: 19,
                  color: selected ? RedeVitaColors.primary : RedeVitaColors.textMuted,
                ),
                const SizedBox(width: 12),
                Text(
                  item.label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: selected ? RedeVitaColors.textMain : RedeVitaColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UserFooter extends ConsumerWidget {
  final AuthState auth;

  const _UserFooter({required this.auth});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: RedeVitaColors.primary.withOpacity(0.2),
            child: Text(
              (auth.nome.isNotEmpty ? auth.nome[0] : '?').toUpperCase(),
              style: const TextStyle(color: RedeVitaColors.primary, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(auth.nome, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                Text(auth.cargo, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: RedeVitaColors.textMuted)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Sair',
            icon: const Icon(Icons.logout, size: 18, color: RedeVitaColors.textMuted),
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
          ),
        ],
      ),
    );
  }
}

class _MobileDrawer extends ConsumerWidget {
  final String currentPath;
  final Map<String, dynamic>? usuario;

  const _MobileDrawer({required this.currentPath, this.usuario});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [RedeVitaColors.primary, Color(0xFF0284C7)],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.medical_services, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  const Text('RedeVita',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: RedeVitaColors.primary)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final entry in navSections.entries) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                      child: Text(entry.key.toUpperCase(),
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                              color: RedeVitaColors.textMuted, letterSpacing: 0.8)),
                    ),
                    for (final item in entry.value)
                      ListTile(
                        dense: true,
                        leading: Icon(item.icon, size: 20,
                            color: currentPath.startsWith(item.route)
                                ? RedeVitaColors.primary
                                : RedeVitaColors.textMuted),
                        title: Text(item.label,
                            style: TextStyle(
                              fontSize: 14,
                              color: currentPath.startsWith(item.route)
                                  ? RedeVitaColors.textMain
                                  : RedeVitaColors.textMuted,
                              fontWeight: currentPath.startsWith(item.route)
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            )),
                        onTap: () {
                          Navigator.of(context).pop();
                          context.go(item.route);
                        },
                      ),
                  ],
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.logout, color: RedeVitaColors.textMuted),
              title: const Text('Sair', style: TextStyle(color: RedeVitaColors.textMuted)),
              onTap: () => ref.read(authControllerProvider.notifier).logout(),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/admin/admin_pages.dart';
import '../features/auth/login_page.dart';
import '../features/auth/register_page.dart';
import '../features/clinical/clinical_pages.dart';
import '../features/dashboard/dashboard_page.dart';
import '../features/feed/feed_page.dart';
import '../features/field/field_pages.dart';
import '../features/inventory/inventory_page.dart';
import '../features/map/map_page.dart';
import '../features/modules/modules_page.dart';
import '../features/people/people_pages.dart';
import '../features/search/search_page.dart';
import '../shared/widgets/app_shell.dart';
import 'auth.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authControllerProvider);
  return GoRouter(
    initialLocation: '/dashboard',
    redirect: (context, state) {
      final logged = auth.status == AuthStatus.authenticated;
      final onAuthPage = state.matchedLocation == '/login' || state.matchedLocation == '/register';
      if (auth.status == AuthStatus.unknown) return null;
      if (!logged && !onAuthPage) return '/login';
      if (logged && onAuthPage) return '/dashboard';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginPage()),
      GoRoute(path: '/register', builder: (_, __) => const RegisterPage()),
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(path: '/dashboard', builder: (_, __) => const DashboardPage()),
          GoRoute(path: '/inventario', builder: (_, __) => const InventoryPage()),
          GoRoute(path: '/doacoes', builder: (_, __) => const DonationsPage()),
          GoRoute(path: '/feed', builder: (_, __) => const FeedPage()),
          GoRoute(path: '/triagem', builder: (_, __) => const TriagemPage()),
          GoRoute(path: '/pacientes', builder: (_, __) => const PatientsPage()),
          GoRoute(path: '/medicos', builder: (_, __) => const MedicosPage()),
          GoRoute(path: '/farmacias', builder: (_, __) => const FarmaciasPage()),
          GoRoute(path: '/prescricoes', builder: (_, __) => const PrescriptionsPage()),
          GoRoute(path: '/reservas', builder: (_, __) => const ReservationsPage()),
          GoRoute(path: '/mapa', builder: (_, __) => const MapPage()),
          GoRoute(path: '/busca', builder: (_, __) => const SearchPage()),
          GoRoute(path: '/perfil', builder: (_, __) => const ProfilePage()),
          GoRoute(path: '/admin/usuarios', builder: (_, __) => const UsersPage()),
          GoRoute(path: '/admin/logs', builder: (_, __) => const LogsPage()),
          for (final r in ['/iot', '/relatorios', '/campanhas', '/impacto', '/ajuda', '/admin/notificacoes'])
            GoRoute(
              path: r,
              builder: (_, __) => ModulesPage(route: r),
            ),
        ],
      ),
    ],
  );
});

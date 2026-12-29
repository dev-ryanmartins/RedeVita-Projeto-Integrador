import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/responsive.dart';
import '../../core/theme.dart';
import '../../shared/widgets/cards.dart';
import '../../shared/widgets/states.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboard = ref.watch(dashboardProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(dashboardProvider),
          ),
        ],
      ),
      body: dashboard.when(
        loading: () => const LoadingView(message: 'Carregando indicadores...'),
        error: (e, _) => ErrorView(
          message: 'Não foi possível carregar o dashboard.',
          onRetry: () => ref.invalidate(dashboardProvider),
        ),
        data: (data) {
          int v(String k) => (data[k] as num?)?.toInt() ?? 0;
          final cols = Responsive.gridColumns(context);
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(dashboardProvider),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const PageHeader(
                  title: 'Visão geral',
                  subtitle: 'Indicadores em tempo real da rede RedeVita.',
                ),
                GridView.count(
                  crossAxisCount: cols.clamp(2, 4),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 2.1,
                  children: [
                    KpiCard(
                      icon: Icons.medication_outlined,
                      label: 'Medicamentos',
                      value: '${v('medicamentos')}',
                      accent: RedeVitaColors.primary,
                      onTap: () => context.go('/inventario'),
                    ),
                    KpiCard(
                      icon: Icons.warning_amber_rounded,
                      label: 'Atenção (30 dias)',
                      value: '${v('atencao')}',
                      accent: RedeVitaColors.warning,
                      onTap: () => context.go('/inventario'),
                    ),
                    KpiCard(
                      icon: Icons.error_outline,
                      label: 'Vencidos',
                      value: '${v('vencidos')}',
                      accent: RedeVitaColors.danger,
                      onTap: () => context.go('/inventario'),
                    ),
                    KpiCard(
                      icon: Icons.inventory_2_outlined,
                      label: 'Unidades em estoque',
                      value: '${v('unidades_estoque')}',
                      accent: RedeVitaColors.success,
                    ),
                    KpiCard(
                      icon: Icons.volunteer_activism_outlined,
                      label: 'Doações',
                      value: '${v('doacoes')}',
                      accent: RedeVitaColors.primaryBlue,
                      onTap: () => context.go('/doacoes'),
                    ),
                    KpiCard(
                      icon: Icons.personal_injury_outlined,
                      label: 'Pacientes',
                      value: '${v('pacientes')}',
                      accent: RedeVitaColors.primary,
                      onTap: () => context.go('/pacientes'),
                    ),
                    KpiCard(
                      icon: Icons.medical_services_outlined,
                      label: 'Médicos',
                      value: '${v('medicos')}',
                      accent: RedeVitaColors.primaryDark,
                      onTap: () => context.go('/medicos'),
                    ),
                    KpiCard(
                      icon: Icons.local_pharmacy_outlined,
                      label: 'Farmácias',
                      value: '${v('farmacias')}',
                      accent: RedeVitaColors.success,
                      onTap: () => context.go('/farmacias'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _AlertCard(
                        icon: Icons.receipt_long_outlined,
                        label: 'Receitas pendentes',
                        value: v('receitas_pendentes'),
                        color: RedeVitaColors.warning,
                        onTap: () => context.go('/prescricoes'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _AlertCard(
                        icon: Icons.bookmark_outline,
                        label: 'Reservas pendentes',
                        value: v('reservas_pendentes'),
                        color: RedeVitaColors.primary,
                        onTap: () => context.go('/reservas'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final int value;
  final Color color;
  final VoidCallback onTap;

  const _AlertCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$value', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                    Text(label, style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 12)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: RedeVitaColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

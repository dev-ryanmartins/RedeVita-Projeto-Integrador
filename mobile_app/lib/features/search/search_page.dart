import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../shared/widgets/states.dart';

final _buscaQueryProvider = StateProvider<String>((ref) => '');

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(_buscaQueryProvider);
    final results = ref.watch(buscaProvider(query));
    return Scaffold(
      appBar: AppBar(title: const Text('Busca global')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _ctrl,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Buscar medicamentos, pacientes, médicos, farmácias...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: () => ref.read(_buscaQueryProvider.notifier).state = _ctrl.text.trim(),
                ),
              ),
              onSubmitted: (v) => ref.read(_buscaQueryProvider.notifier).state = v.trim(),
            ),
          ),
          Expanded(
            child: results.when(
              loading: () => const LoadingView(message: 'Buscando...'),
              error: (e, _) => const ErrorView(message: 'Erro na busca.'),
              data: (data) {
                if (query.length < 2) {
                  return const EmptyView(message: 'Digite ao menos 2 caracteres.');
                }
                return _Results(data: data);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Results extends StatelessWidget {
  final Map<String, dynamic> data;

  const _Results({required this.data});

  @override
  Widget build(BuildContext context) {
    Widget section(String title, List<dynamic> items, IconData icon, String route) {
      if (items.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                Icon(icon, size: 16, color: RedeVitaColors.primary),
                const SizedBox(width: 6),
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              ],
            ),
          ),
          for (final item in items.take(5).cast<Map<String, dynamic>>())
            ListTile(
              dense: true,
              leading: Icon(icon, size: 18, color: RedeVitaColors.textMuted),
              title: Text(
                item['nome']?.toString() ?? item['nome_fantasia']?.toString() ?? '—',
                style: const TextStyle(fontSize: 14),
              ),
              subtitle: Text(
                item['cpf']?.toString() ??
                    item['crm']?.toString() ??
                    item['lote']?.toString() ??
                    '',
                style: const TextStyle(fontSize: 11, color: RedeVitaColors.textMuted),
              ),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () => context.go(route),
            ),
        ],
      );
    }

    return ListView(
      children: [
        section('Medicamentos', (data['medicamentos'] as List?) ?? [], Icons.medication_outlined, '/inventario'),
        section('Pacientes', (data['pacientes'] as List?) ?? [], Icons.person_outline, '/pacientes'),
        section('Médicos', (data['medicos'] as List?) ?? [], Icons.medical_services_outlined, '/medicos'),
        section('Farmácias', (data['farmacias'] as List?) ?? [], Icons.local_pharmacy_outlined, '/farmacias'),
        if (((data['medicamentos'] as List?) ?? []).isEmpty &&
            ((data['pacientes'] as List?) ?? []).isEmpty &&
            ((data['medicos'] as List?) ?? []).isEmpty &&
            ((data['farmacias'] as List?) ?? []).isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('Nenhum resultado encontrado.', style: TextStyle(color: RedeVitaColors.textMuted))),
          ),
      ],
    );
  }
}

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/auth.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../shared/widgets/badges.dart';
import '../../shared/widgets/inputs.dart';
import '../../shared/widgets/modals.dart';
import '../../shared/widgets/states.dart';

class DonationsPage extends ConsumerWidget {
  const DonationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doacoes = ref.watch(doacoesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Doações')),
      body: doacoes.when(
        loading: () => const LoadingView(message: 'Carregando doações...'),
        error: (e, _) => ErrorView(message: 'Erro ao carregar doações.', onRetry: () => ref.invalidate(doacoesProvider)),
        data: (data) {
          final lista = (data['doacoes'] as List?) ?? [];
          if (lista.isEmpty) return const EmptyView(message: 'Nenhuma doação registrada.');
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(doacoesProvider),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: lista.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final d = lista[i] as Map<String, dynamic>;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(d['medicamento']?.toString() ?? '—',
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            StatusPill(status: d['cancelado'] == true ? 'cancelada' : 'confirmada'),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            _meta(Icons.inventory_2_outlined, '${d['quantidade'] ?? 0} un.'),
                            const SizedBox(width: 16),
                            _meta(Icons.person_outline, d['usuario']?.toString() ?? '—'),
                            const Spacer(),
                            _meta(Icons.schedule, d['data']?.toString() ?? '—'),
                          ],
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

  Widget _meta(IconData icon, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: RedeVitaColors.textMuted),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(fontSize: 11.5, color: RedeVitaColors.textMuted)),
        ],
      );
}

class _SimpleCrudPage extends ConsumerStatefulWidget {
  final String title;
  final String endpoint;
  final String listKey;
  final List<String> fields;
  final Map<String, String> fieldLabels;
  final List<TextInputFormatter?> masks;
  final bool canCreate;

  const _SimpleCrudPage({
    required this.title,
    required this.endpoint,
    required this.listKey,
    required this.fields,
    required this.fieldLabels,
    this.masks = const [],
    required this.canCreate,
  });

  @override
  ConsumerState<_SimpleCrudPage> createState() => _SimpleCrudPageState();
}

class _SimpleCrudPageState extends ConsumerState<_SimpleCrudPage> {
  final _searchCtrl = TextEditingController();
  String _search = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = genericListProvider((endpoint: widget.endpoint, search: _search));
    final data = ref.watch(provider);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: () => ref.invalidate(provider))],
      ),
      floatingActionButton: widget.canCreate
          ? FloatingActionButton.extended(
              onPressed: () => _showForm(context),
              icon: const Icon(Icons.add),
              label: const Text('Novo'),
            )
          : null,
      body: Column(
        children: [
          if (widget.endpoint == '/api/v1/pacientes' || widget.endpoint == '/api/v1/farmacias')
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: AppTextField(
                label: 'Buscar',
                controller: _searchCtrl,
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () => setState(() => _search = _searchCtrl.text),
                ),
              ),
            ),
          Expanded(
            child: data.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(message: 'Erro ao carregar.', onRetry: () => ref.invalidate(provider)),
              data: (map) {
                final lista = (map[widget.listKey] as List?) ?? [];
                if (lista.isEmpty) return EmptyView(message: 'Nenhum registro em ${widget.title.toLowerCase()}.');
                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(provider),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: lista.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final item = lista[i] as Map<String, dynamic>;
                      return Card(
                        child: ListTile(
                          title: Text(_primary(item), style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(_secondary(item),
                              style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 12)),
                          trailing: const Icon(Icons.chevron_right, color: RedeVitaColors.textMuted),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _primary(Map<String, dynamic> item) {
    return item['nome']?.toString() ??
        item['nome_fantasia']?.toString() ??
        item['razao_social']?.toString() ??
        '—';
  }

  String _secondary(Map<String, dynamic> item) {
    final parts = <String>[
      if ((item['cpf'] ?? '').toString().isNotEmpty) 'CPF ${item['cpf']}',
      if ((item['crm'] ?? '').toString().isNotEmpty) 'CRM ${item['crm']}',
      if ((item['cnpj'] ?? '').toString().isNotEmpty) 'CNPJ ${item['cnpj']}',
      if ((item['especialidade'] ?? '').toString().isNotEmpty) '${item['especialidade']}',
      if ((item['endereco'] ?? '').toString().isNotEmpty) '${item['endereco']}',
    ];
    return parts.join(' · ');
  }

  Future<void> _showForm(BuildContext context) async {
    final controllers = {for (final f in widget.fields) f: TextEditingController()};
    final saved = await showAppSheet<bool>(context, SheetScaffold(
      title: 'Novo registro',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < widget.fields.length; i++)
            AppTextField(
              label: widget.fieldLabels[widget.fields[i]] ?? widget.fields[i],
              controller: controllers[widget.fields[i]],
              keyboardType: widget.fields[i] == 'data_nascimento' ? TextInputType.number : null,
              inputFormatters: i < widget.masks.length && widget.masks[i] != null
                  ? [widget.masks[i]!]
                  : null,
            ),
          AppButton(
            label: 'Salvar',
            icon: Icons.save,
            onPressed: () async {
              try {
                final body = <String, dynamic>{};
                for (final f in widget.fields) {
                  body[f] = controllers[f]!.text.trim();
                }
                await ref.read(apiClientProvider).post(widget.endpoint, body: body);
                if (context.mounted) {
                  Navigator.of(context).pop(true);
                  ref.invalidate(pacientesProvider(''));
                  ref.invalidate(medicosProvider);
                  ref.invalidate(farmaciasProvider(''));
                }
              } on DioException catch (e) {
                if (context.mounted) {
                  showAppSnack(
                    context,
                    e.error is ApiException ? (e.error as ApiException).message : 'Erro ao salvar.',
                    error: true,
                  );
                }
              }
            },
          ),
        ],
      ),
    ));
    for (final c in controllers.values) {
      c.dispose();
    }
    if (saved == true && context.mounted) {
      showAppSnack(context, 'Registro criado.');
    }
  }
}

class PatientsPage extends ConsumerWidget {
  const PatientsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return _SimpleCrudPage(
      title: 'Pacientes',
      endpoint: '/api/v1/pacientes',
      listKey: 'pacientes',
      fields: const ['nome', 'cpf', 'data_nascimento', 'telefone', 'email'],
      fieldLabels: const {
        'nome': 'Nome completo',
        'cpf': 'CPF',
        'data_nascimento': 'Data de nascimento (DD/MM/AAAA)',
        'telefone': 'Telefone',
        'email': 'E-mail',
      },
      masks: [null, MaskFormatters.cpf, MaskFormatters.date, MaskFormatters.phone, null],
      canCreate: !['voluntario', 'doador'].contains(cargoNormalizado(auth.cargo)),
    );
  }
}

class MedicosPage extends ConsumerWidget {
  const MedicosPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return _SimpleCrudPage(
      title: 'Médicos',
      endpoint: '/api/v1/medicos',
      listKey: 'medicos',
      fields: const ['nome', 'crm', 'especialidade', 'contato'],
      fieldLabels: const {
        'nome': 'Nome',
        'crm': 'CRM',
        'especialidade': 'Especialidade',
        'contato': 'Contato',
      },
      masks: [null, MaskFormatters.crm, null, null],
      canCreate: auth.canPrescribe || auth.isAdmin,
    );
  }
}

class FarmaciasPage extends ConsumerWidget {
  const FarmaciasPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return _SimpleCrudPage(
      title: 'Farmácias',
      endpoint: '/api/v1/farmacias',
      listKey: 'farmacias',
      fields: const ['nome_fantasia', 'cnpj', 'endereco', 'responsavel'],
      fieldLabels: const {
        'nome_fantasia': 'Nome fantasia',
        'cnpj': 'CNPJ',
        'endereco': 'Endereço',
        'responsavel': 'Responsável',
      },
      masks: [null, MaskFormatters.cnpj, null, null],
      canCreate: auth.isAdmin,
    );
  }
}

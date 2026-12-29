import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/auth.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../shared/widgets/badges.dart';
import '../../shared/widgets/inputs.dart';
import '../../shared/widgets/modals.dart';
import '../../shared/widgets/states.dart';

final _prescStatusProvider = StateProvider<String>((ref) => '');
final _reservaStatusProvider = StateProvider<String>((ref) => '');

class PrescriptionsPage extends ConsumerWidget {
  const PrescriptionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(_prescStatusProvider);
    final prescricoes = ref.watch(prescricoesProvider(status));
    final auth = ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Receitas')),
      floatingActionButton: auth.canPrescribe || auth.isAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _showNovaReceita(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Receita'),
            )
          : null,
      body: Column(
        children: [
          _statusBar(ref, _prescStatusProvider, {'': 'Todas', 'pendente': 'Pendentes', 'validada': 'Validadas', 'dispensada': 'Dispensadas'}),
          Expanded(
            child: prescricoes.when(
              loading: () => const LoadingView(message: 'Carregando receitas...'),
              error: (e, _) => ErrorView(message: 'Erro ao carregar receitas.', onRetry: () => ref.invalidate(prescricoesProvider(status))),
              data: (data) {
                final lista = (data['prescricoes'] as List?) ?? [];
                if (lista.isEmpty) return const EmptyView(message: 'Nenhuma receita encontrada.');
                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(prescricoesProvider(status)),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                    itemCount: lista.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final p = lista[i] as Map<String, dynamic>;
                      return _ReceitaCard(prescricao: p);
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
}

class _ReceitaCard extends ConsumerWidget {
  final Map<String, dynamic> prescricao;

  const _ReceitaCard({required this.prescricao});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final status = prescricao['status']?.toString() ?? 'pendente';
    final podeValidar = (auth.canDispense || auth.isAdmin) && status == 'pendente';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(prescricao['medicamento']?.toString() ?? '—',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                ),
                StatusPill(status: status),
              ],
            ),
            const SizedBox(height: 6),
            Text(prescricao['paciente']?.toString() ?? '—',
                style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 12)),
            const SizedBox(height: 10),
            Row(
              children: [
                _meta(Icons.medical_services_outlined, prescricao['medico']?.toString() ?? '—'),
                const Spacer(),
                _meta(Icons.schedule, prescricao['data']?.toString() ?? '—'),
              ],
            ),
            if ((prescricao['quantidade'] ?? 0) != 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Quantidade: ${prescricao['quantidade']} un.',
                    style: const TextStyle(fontSize: 12, color: RedeVitaColors.textMuted)),
              ),
            if (podeValidar)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                    label: const Text('Validar e Dispensar'),
                    style: ElevatedButton.styleFrom(backgroundColor: RedeVitaColors.success),
                    onPressed: () => _validar(context, ref),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _validar(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(apiClientProvider)
          .post('/api/v1/prescricoes/${prescricao['id']}/validar');
      ref.invalidate(prescricoesProvider(''));
      if (context.mounted) showAppSnack(context, 'Receita validada e dispensada.');
    } on ApiException catch (e) {
      if (context.mounted) showAppSnack(context, e.message, error: true);
    }
  }

  Widget _meta(IconData icon, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: RedeVitaColors.textMuted),
          const SizedBox(width: 4),
          Flexible(child: Text(text, style: const TextStyle(fontSize: 11.5, color: RedeVitaColors.textMuted))),
        ],
      );
}

Future<void> _showNovaReceita(BuildContext context, WidgetRef ref) async {
  final saved = await showAppSheet<bool>(
    context,
    _NovaReceitaForm(onSaved: () => ref.invalidate(prescricoesProvider(''))),
  );
  if (saved == true && context.mounted) showAppSnack(context, 'Receita emitida.');
}

class _NovaReceitaForm extends ConsumerStatefulWidget {
  final VoidCallback onSaved;

  const _NovaReceitaForm({required this.onSaved});

  @override
  ConsumerState<_NovaReceitaForm> createState() => _NovaReceitaFormState();
}

class _NovaReceitaFormState extends ConsumerState<_NovaReceitaForm> {
  final _formKey = GlobalKey<FormState>();
  final _medicamento = TextEditingController();
  final _quantidade = TextEditingController();
  final _observacao = TextEditingController();
  Map<String, dynamic>? _paciente;
  Map<String, dynamic>? _medico;
  bool _loading = false;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _paciente == null || _medico == null) {
      showAppSnack(context, 'Selecione paciente e médico.', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(apiClientProvider).post('/api/v1/prescricoes', body: {
        'paciente_id': _paciente!['id'],
        'medico_id': _medico!['id'],
        'medicamento': _medicamento.text.trim(),
        'quantidade': int.tryParse(_quantidade.text) ?? 0,
        'observacao': _observacao.text.trim(),
      });
      if (mounted) {
        Navigator.of(context).pop(true);
        widget.onSaved();
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showAppSnack(context, e.message, error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetScaffold(
      title: 'Nova receita',
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SearchPicker(
              label: 'Paciente',
              endpoint: '/api/v1/pacientes',
              listKey: 'pacientes',
              display: (i) => '${i['nome']} · CPF ${i['cpf'] ?? ''}',
              onSelected: (v) => setState(() => _paciente = v),
            ),
            _SearchPicker(
              label: 'Médico',
              endpoint: '/api/v1/medicos',
              listKey: 'medicos',
              display: (i) => '${i['nome']} · CRM ${i['crm'] ?? ''}',
              onSelected: (v) => setState(() => _medico = v),
            ),
            AppTextField(
              label: 'Medicamento',
              controller: _medicamento,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Obrigatório' : null,
            ),
            AppTextField(
              label: 'Quantidade',
              controller: _quantidade,
              keyboardType: TextInputType.number,
            ),
            AppTextField(label: 'Observação', controller: _observacao),
            const SizedBox(height: 8),
            AppButton(label: 'Emitir receita', icon: Icons.receipt_long, loading: _loading, onPressed: _save),
          ],
        ),
      ),
    );
  }
}

class _SearchPicker extends ConsumerStatefulWidget {
  final String label;
  final String endpoint;
  final String listKey;
  final String Function(Map<String, dynamic>) display;
  final ValueChanged<Map<String, dynamic>?> onSelected;

  const _SearchPicker({
    required this.label,
    required this.endpoint,
    required this.listKey,
    required this.display,
    required this.onSelected,
  });

  @override
  ConsumerState<_SearchPicker> createState() => _SearchPickerState();
}

class _SearchPickerState extends ConsumerState<_SearchPicker> {
  final _ctrl = TextEditingController();
  List<Map<String, dynamic>> _results = [];
  Map<String, dynamic>? _selected;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search(String q) async {
    if (q.length < 2) {
      setState(() => _results = []);
      return;
    }
    try {
      final data = await ref.read(apiClientProvider).get(widget.endpoint, query: {'search': q, 'limit': 8});
      final list = ((data[widget.listKey] as List?) ?? []).cast<Map<String, dynamic>>();
      if (mounted) setState(() => _results = list);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_selected != null) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.check_circle, color: RedeVitaColors.success),
        title: Text(widget.display(_selected!), style: const TextStyle(fontSize: 13)),
        subtitle: const Text('Selecionado', style: TextStyle(fontSize: 11, color: RedeVitaColors.textMuted)),
        trailing: IconButton(
          icon: const Icon(Icons.close, size: 18),
          onPressed: () => setState(() {
            _selected = null;
            _results = [];
            _ctrl.clear();
            widget.onSelected(null);
          }),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(
          label: widget.label,
          controller: _ctrl,
          hint: 'Digite para buscar...',
          onChanged: _search,
        ),
        if (_results.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: RedeVitaColors.bgInput,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: RedeVitaColors.border),
            ),
            child: Column(
              children: [
                for (final r in _results.take(5))
                  ListTile(
                    dense: true,
                    title: Text(widget.display(r), style: const TextStyle(fontSize: 13)),
                    onTap: () => setState(() {
                      _selected = r;
                      _results = [];
                      _ctrl.text = widget.display(r);
                      widget.onSelected(r);
                    }),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class ReservationsPage extends ConsumerWidget {
  const ReservationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(_reservaStatusProvider);
    final reservas = ref.watch(reservasProvider(status));
    return Scaffold(
      appBar: AppBar(title: const Text('Reservas')),
      body: Column(
        children: [
          _statusBar(ref, _reservaStatusProvider, {'': 'Todas', 'reservada': 'Reservadas', 'aprovada': 'Aprovadas', 'confirmada': 'Confirmadas', 'despachada': 'Despachadas', 'rejeitada': 'Rejeitadas'}),
          Expanded(
            child: reservas.when(
              loading: () => const LoadingView(message: 'Carregando reservas...'),
              error: (e, _) => ErrorView(message: 'Erro ao carregar reservas.', onRetry: () => ref.invalidate(reservasProvider(status))),
              data: (data) {
                final lista = (data['reservas'] as List?) ?? [];
                if (lista.isEmpty) return const EmptyView(message: 'Nenhuma reserva encontrada.');
                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(reservasProvider(status)),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemCount: lista.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final r = lista[i] as Map<String, dynamic>;
                      return _ReservaCard(reserva: r);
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
}

class _ReservaCard extends ConsumerWidget {
  final Map<String, dynamic> reserva;

  const _ReservaCard({required this.reserva});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final status = reserva['status']?.toString() ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(reserva['medicamento']?.toString() ?? '—',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                ),
                StatusPill(status: status),
              ],
            ),
            const SizedBox(height: 8),
            Text('Paciente: ${reserva['paciente'] ?? '—'}',
                style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 12)),
            Text('Farmácia: ${reserva['farmacia'] ?? '—'}',
                style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 12)),
            if (['reservada', 'aprovada'].contains(status))
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    if (status == 'reservada' && (auth.canDispense || auth.isAdmin))
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.check, size: 16),
                          label: const Text('Aprovar'),
                          style: ElevatedButton.styleFrom(backgroundColor: RedeVitaColors.success),
                          onPressed: () => _acao(context, ref, 'aprovar'),
                        ),
                      ),
                    if (status == 'aprovada' && (auth.isFarmacia || auth.isAdmin))
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.local_shipping_outlined, size: 16),
                          label: const Text('Confirmar'),
                          onPressed: () => _acao(context, ref, 'confirmar'),
                        ),
                      ),
                    const SizedBox(width: 8),
                    if (['reservada', 'aprovada'].contains(status))
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.close, size: 16),
                          label: const Text('Rejeitar'),
                          style: OutlinedButton.styleFrom(foregroundColor: RedeVitaColors.danger),
                          onPressed: () => _acao(context, ref, 'rejeitar'),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _acao(BuildContext context, WidgetRef ref, String acao) async {
    final path = switch (acao) {
      'aprovar' => '/api/v1/reservas/${reserva['id']}/aprovar',
      'confirmar' => '/api/v1/reservas/${reserva['id']}/confirmar',
      _ => '/api/v1/reservas/${reserva['id']}/rejeitar',
    };
    try {
      await ref.read(apiClientProvider).post(path);
      ref.invalidate(reservasProvider(''));
      if (context.mounted) showAppSnack(context, 'Reserva atualizada.');
    } on ApiException catch (e) {
      if (context.mounted) showAppSnack(context, e.message, error: true);
    }
  }
}

Widget _statusBar(
  WidgetRef ref,
  StateProvider<String> provider,
  Map<String, String> options,
) {
  final selected = ref.watch(provider);
  return SizedBox(
    height: 52,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        for (final e in options.entries)
          Padding(
            padding: const EdgeInsets.only(right: 8, top: 10, bottom: 8),
            child: ChoiceChip(
              label: Text(e.value, style: const TextStyle(fontSize: 12)),
              selected: selected == e.key,
              onSelected: (_) => ref.read(provider.notifier).state = e.key,
            ),
          ),
      ],
    ),
  );
}

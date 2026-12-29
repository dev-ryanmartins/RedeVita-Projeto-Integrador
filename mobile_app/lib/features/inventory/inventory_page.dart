import 'package:dio/dio.dart';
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

final _inventarioParamsProvider = StateProvider<({String search, String tarja, String semaforo})>(
  (ref) => (search: '', tarja: '', semaforo: ''),
);

class InventoryPage extends ConsumerStatefulWidget {
  const InventoryPage({super.key});

  @override
  ConsumerState<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends ConsumerState<InventoryPage> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final params = ref.watch(_inventarioParamsProvider);
    final inventario = ref.watch(inventarioProvider(params));
    final auth = ref.watch(authControllerProvider);
    final canEdit = auth.canDispense || auth.isAdmin;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventário'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(inventarioProvider(params)),
          ),
        ],
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: () => _showMedicamentoSheet(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Medicamento'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              children: [
                AppTextField(
                  label: 'Buscar',
                  controller: _searchCtrl,
                  hint: 'Nome, princípio ativo ou lote',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.search),
                    onPressed: () => ref.read(_inventarioParamsProvider.notifier).state = (
                      search: _searchCtrl.text,
                      tarja: params.tarja,
                      semaforo: params.semaforo,
                    ),
                  ),
                  onChanged: (v) {
                    if (v.isEmpty) {
                      ref.read(_inventarioParamsProvider.notifier).state = (
                        search: '',
                        tarja: params.tarja,
                        semaforo: params.semaforo,
                      );
                    }
                  },
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChip(
                        label: 'Todas as tarjas',
                        selected: params.tarja.isEmpty,
                        onTap: () => _setTarja(ref, params, ''),
                      ),
                      _FilterChip(
                        label: 'Sem Tarja',
                        selected: params.tarja == 'Sem Tarja',
                        onTap: () => _setTarja(ref, params, 'Sem Tarja'),
                      ),
                      _FilterChip(
                        label: 'Tarja Amarela',
                        selected: params.tarja == 'Tarja Amarela',
                        onTap: () => _setTarja(ref, params, 'Tarja Amarela'),
                      ),
                      _FilterChip(
                        label: 'Tarja Vermelha',
                        selected: params.tarja == 'Tarja Vermelha',
                        onTap: () => _setTarja(ref, params, 'Tarja Vermelha'),
                      ),
                      _FilterChip(
                        label: 'Portaria 344',
                        selected: params.tarja == 'Portaria 344',
                        onTap: () => _setTarja(ref, params, 'Portaria 344'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
          Expanded(
            child: inventario.when(
              loading: () => const LoadingView(message: 'Carregando inventário...'),
              error: (e, _) => ErrorView(
                message: 'Erro ao carregar inventário.',
                onRetry: () => ref.invalidate(inventarioProvider(params)),
              ),
              data: (data) {
                final meds = (data['medicamentos'] as List?) ?? [];
                if (meds.isEmpty) {
                  return const EmptyView(message: 'Nenhum medicamento encontrado.');
                }
                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(inventarioProvider(params)),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                    itemCount: meds.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) => _MedicamentoCard(
                      med: meds[i] as Map<String, dynamic>,
                      canDelete: auth.isAdmin,
                      onChanged: () => ref.invalidate(inventarioProvider(params)),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _setTarja(
    WidgetRef ref,
    ({String search, String tarja, String semaforo}) params,
    String tarja,
  ) {
    ref.read(_inventarioParamsProvider.notifier).state = (
      search: params.search,
      tarja: tarja,
      semaforo: params.semaforo,
    );
  }

  Future<void> _showMedicamentoSheet(BuildContext context, WidgetRef ref) async {
    final saved = await showAppSheet<bool>(
      context,
      _MedicamentoForm(onSaved: () => ref.invalidate(inventarioProvider(
            ref.read(_inventarioParamsProvider),
          ))),
    );
    if (saved == true && context.mounted) {
      showAppSnack(context, 'Medicamento cadastrado.');
    }
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8, top: 8, bottom: 4),
      child: FilterChip(
        label: Text(label, style: const TextStyle(fontSize: 12)),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: RedeVitaColors.primary.withOpacity(0.25),
        checkmarkColor: RedeVitaColors.primary,
        backgroundColor: RedeVitaColors.bgInput,
        side: BorderSide(color: selected ? RedeVitaColors.primary : RedeVitaColors.border),
        labelStyle: TextStyle(
          color: selected ? RedeVitaColors.textMain : RedeVitaColors.textMuted,
        ),
      ),
    );
  }
}

class _MedicamentoCard extends ConsumerWidget {
  final Map<String, dynamic> med;
  final bool canDelete;
  final VoidCallback onChanged;

  const _MedicamentoCard({required this.med, required this.canDelete, required this.onChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nome = med['nome']?.toString() ?? '';
    final lote = med['lote']?.toString() ?? '';
    final validade = med['data_validade_fmt']?.toString() ?? '—';
    final quantidade = med['quantidade'] ?? 0;
    final semaforo = (med['status_semaforo'] as num?)?.toInt();
    final tarja = med['tarja']?.toString() ?? 'Sem Tarja';
    final principio = med['principio_ativo']?.toString() ?? '';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(nome, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      if (principio.isNotEmpty)
                        Text(principio,
                            style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 12)),
                    ],
                  ),
                ),
                if (canDelete)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 18, color: RedeVitaColors.danger),
                    onPressed: () => _confirmDelete(context, ref),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                SemaforoBadge(status: semaforo),
                TarjaBadge(tarja: tarja),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _Meta(icon: Icons.tag, text: 'Lote $lote'),
                const SizedBox(width: 16),
                _Meta(icon: Icons.event, text: 'Val. $validade'),
                const Spacer(),
                _Meta(icon: Icons.inventory_2_outlined, text: '$quantidade un.'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir medicamento'),
        content: Text('Remover "${med['nome']}" do inventário?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: RedeVitaColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar != true || !context.mounted) return;
    try {
      await ref.read(apiClientProvider).delete('/api/v1/inventario/${med['id']}');
      onChanged();
      if (context.mounted) showAppSnack(context, 'Medicamento removido.');
    } on DioException catch (e) {
      if (context.mounted) {
        showAppSnack(context, e.error is ApiException ? (e.error as ApiException).message : 'Erro ao excluir.', error: true);
      }
    }
  }
}

class _Meta extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Meta({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: RedeVitaColors.textMuted),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 11.5, color: RedeVitaColors.textMuted)),
      ],
    );
  }
}

class _MedicamentoForm extends ConsumerStatefulWidget {
  final VoidCallback onSaved;

  const _MedicamentoForm({required this.onSaved});

  @override
  ConsumerState<_MedicamentoForm> createState() => _MedicamentoFormState();
}

class _MedicamentoFormState extends ConsumerState<_MedicamentoForm> {
  final _formKey = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _lote = TextEditingController();
  final _validade = TextEditingController();
  final _quantidade = TextEditingController();
  final _principio = TextEditingController();
  String _tarja = 'Sem Tarja';
  bool _controlado = false;
  bool _loading = false;

  static const _tarjas = ['Sem Tarja', 'Tarja Amarela', 'Tarja Vermelha', 'Portaria 344'];

  @override
  void dispose() {
    _nome.dispose();
    _lote.dispose();
    _validade.dispose();
    _quantidade.dispose();
    _principio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final api = ref.read(apiClientProvider);
      final dataValidade = _validade.text.split('/').reversed.join('-');
      await api.post('/api/v1/inventario', body: {
        'nome': _nome.text.trim(),
        'lote': _lote.text.trim(),
        'data_validade': dataValidade,
        'quantidade': int.tryParse(_quantidade.text) ?? 0,
        'tarja': _tarja,
        'principio_ativo': _principio.text.trim(),
        'controlado': _controlado || _tarja == 'Portaria 344',
      });
      if (mounted) {
        Navigator.of(context).pop(true);
        widget.onSaved();
      }
    } on DioException catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showAppSnack(
          context,
          e.error is ApiException ? (e.error as ApiException).message : 'Erro ao cadastrar.',
          error: true,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        showAppSnack(context, 'Erro ao cadastrar medicamento.', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetScaffold(
      title: 'Novo medicamento',
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppTextField(
              label: 'Nome do medicamento',
              controller: _nome,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Obrigatório' : null,
            ),
            AppTextField(
              label: 'Princípio ativo',
              controller: _principio,
            ),
            AppTextField(
              label: 'Lote',
              controller: _lote,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Obrigatório' : null,
            ),
            AppTextField(
              label: 'Validade',
              controller: _validade,
              hint: 'DD/MM/AAAA',
              keyboardType: TextInputType.number,
              inputFormatters: [MaskFormatters.date],
              validator: (v) {
                final d = (v ?? '').replaceAll(RegExp(r'\D'), '');
                return d.length == 8 ? null : 'Data inválida';
              },
            ),
            AppTextField(
              label: 'Quantidade',
              controller: _quantidade,
              keyboardType: TextInputType.number,
              validator: (v) => (int.tryParse(v ?? '') ?? 0) > 0 ? null : 'Informe a quantidade',
            ),
            AppDropdown<String>(
              label: 'Tarja',
              value: _tarja,
              items: [for (final t in _tarjas) DropdownMenuItem(value: t, child: Text(t))],
              onChanged: (v) => setState(() {
                _tarja = v ?? 'Sem Tarja';
                _controlado = _tarja == 'Portaria 344';
              }),
            ),
            CheckboxListTile(
              value: _controlado,
              onChanged: (v) => setState(() => _controlado = v ?? false),
              title: const Text('Medicamento controlado (Portaria 344)', style: TextStyle(fontSize: 13)),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
            const SizedBox(height: 8),
            AppButton(label: 'Salvar', icon: Icons.save, loading: _loading, onPressed: _save),
          ],
        ),
      ),
    );
  }
}

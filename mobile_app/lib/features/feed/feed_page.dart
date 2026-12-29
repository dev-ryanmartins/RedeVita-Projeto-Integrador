import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api_client.dart';
import '../../core/offline/offline_queue.dart';
import '../../core/providers.dart';
import '../../core/realtime/realtime_providers.dart';
import '../../core/theme.dart';
import '../../shared/widgets/cards.dart';
import '../../shared/widgets/modals.dart';
import '../../shared/widgets/states.dart';

class FeedPage extends ConsumerWidget {
  const FeedPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(feedProvider);
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: 'Feed Comunitário',
            subtitle: 'Doações, campanhas e alertas da rede RedeVita',
            actions: [
              IconButton.filledTonal(
                icon: const Icon(Icons.add),
                tooltip: 'Nova publicação',
                onPressed: () => _abrirPublicacao(context, ref),
              ),
            ],
          ),
          Expanded(child: _FeedBody(feed: feed)),
        ],
      ),
    );
  }

  Future<void> _abrirPublicacao(BuildContext context, WidgetRef ref) async {
    final tituloCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    var tipo = 'informativo';
    var duracao = 0;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: RedeVitaColors.bgCard,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SheetScaffold(
            title: 'Nova publicação',
            child: Column(
              children: [
                TextField(
                  controller: tituloCtrl,
                  style: const TextStyle(color: RedeVitaColors.textMain),
                  decoration: const InputDecoration(labelText: 'Título'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: msgCtrl,
                  maxLines: 4,
                  style: const TextStyle(color: RedeVitaColors.textMain),
                  decoration: const InputDecoration(labelText: 'Mensagem'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: tipo,
                  dropdownColor: RedeVitaColors.bgCard,
                  style: const TextStyle(color: RedeVitaColors.textMain),
                  decoration: const InputDecoration(labelText: 'Tipo'),
                  items: const [
                    DropdownMenuItem(value: 'informativo', child: Text('Informativo')),
                    DropdownMenuItem(value: 'alerta', child: Text('Alerta')),
                    DropdownMenuItem(value: 'arrecadacao', child: Text('Arrecadação')),
                  ],
                  onChanged: (v) => setState(() => tipo = v ?? 'informativo'),
                ),
                if (tipo == 'alerta') ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: duracao,
                    dropdownColor: RedeVitaColors.bgCard,
                    style: const TextStyle(color: RedeVitaColors.textMain),
                    decoration: const InputDecoration(labelText: 'Status relâmpago (expira em)'),
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('Sem expiração')),
                      DropdownMenuItem(value: 24, child: Text('24 horas')),
                      DropdownMenuItem(value: 48, child: Text('48 horas')),
                      DropdownMenuItem(value: 72, child: Text('72 horas')),
                    ],
                    onChanged: (v) => setState(() => duracao = v ?? 0),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Publicar'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      final body = <String, dynamic>{
        'titulo': tituloCtrl.text.trim(),
        'mensagem': msgCtrl.text.trim(),
        'tipo': tipo,
      };
      if (duracao > 0) body['duracao_horas'] = duracao;
      final resultado = await ref.read(offlineQueueProvider).submit('/api/v1/feed/publicacoes', body);
      ref.invalidate(feedProvider);
      bumpDataVersion(ref);
      if (context.mounted) {
        showAppSnack(
          context,
          resultado == SubmitResult.enfileirado
              ? 'Sem conexão — publicação na fila, será enviada ao reconectar.'
              : 'Publicação criada.',
        );
      }
    } catch (e) {
      if (context.mounted) showAppSnack(context, 'Erro ao publicar: $e', error: true);
    }
  }
}

Future<void> _moderarItem(BuildContext context, WidgetRef ref, Map<String, dynamic> item, String acao) async {
  final tipo = item['tipo']?.toString() ?? '';
  final id = item['id'];
  if (tipo != 'campanha' || id == null) return;
  try {
    final api = ref.read(apiClientProvider);
    if (acao == 'denunciar') {
      await api.post('/api/v1/feed/$tipo/$id/denunciar', body: {'motivo': ''});
    } else {
      await api.post('/api/v1/feed/$tipo/$id/ocultar', body: {});
    }
    ref.invalidate(feedProvider);
    bumpDataVersion(ref);
    if (context.mounted) showAppSnack(context, acao == 'denunciar' ? 'Denúncia registrada.' : 'Publicação ocultada.');
  } catch (e) {
    if (context.mounted) showAppSnack(context, 'Erro: $e', error: true);
  }
}

Future<void> _reagirItem(BuildContext context, WidgetRef ref, Map<String, dynamic> item, String reacao) async {
  final id = item['id'];
  if (id == null) return;
  try {
    await ref.read(apiClientProvider).post('/api/v1/feed/campanha/$id/reagir', body: {'reacao': reacao});
    ref.invalidate(feedProvider);
    bumpDataVersion(ref);
  } catch (e) {
    if (context.mounted) showAppSnack(context, 'Erro: $e', error: true);
  }
}

Future<void> _comentarItem(BuildContext context, WidgetRef ref, Map<String, dynamic> item) async {
  final id = item['id'];
  if (id == null) return;
  final ctrl = TextEditingController();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: RedeVitaColors.bgCard,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: SheetScaffold(
        title: 'Comentar',
        child: TextField(
          controller: ctrl,
          maxLines: 3,
          style: const TextStyle(color: RedeVitaColors.textMain),
          decoration: const InputDecoration(labelText: 'Seu comentário'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enviar')),
        ],
      ),
    ),
  );
  if (ok != true || ctrl.text.trim().isEmpty) return;
  try {
    await ref.read(apiClientProvider).post('/api/v1/feed/campanha/$id/comentar', body: {'texto': ctrl.text.trim()});
    ref.invalidate(feedProvider);
    bumpDataVersion(ref);
  } catch (e) {
    if (context.mounted) showAppSnack(context, 'Erro: $e', error: true);
  }
}

class _FeedBody extends ConsumerWidget {
  final AsyncValue<Map<String, dynamic>> feed;

  const _FeedBody({required this.feed});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return feed.when(
      loading: () => const LoadingView(message: 'Carregando feed...'),
      error: (e, _) => ErrorView(
        message: 'Erro ao carregar feed',
        onRetry: () => ref.invalidate(feedProvider),
      ),
      data: (data) {
        final itens = ((data['itens'] as List?) ?? const []).cast<Map<String, dynamic>>();
        final relampagos = itens.where((i) => i['e_status_relampago'] == true).toList();
        final restantes = itens.where((i) => i['e_status_relampago'] != true).toList();
        if (itens.isEmpty) {
          return const EmptyView(icon: Icons.dynamic_feed_outlined, message: 'Feed vazio. Nenhuma publicação ainda.');
        }
        return RefreshIndicator(
          color: RedeVitaColors.primary,
          onRefresh: () async => ref.invalidate(feedProvider),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              if (relampagos.isNotEmpty) ...[
                _StatusRelampagoCarrossel(itens: relampagos),
                const SizedBox(height: 14),
              ],
              for (final item in restantes) ...[
                _FeedCard(item: item),
                const SizedBox(height: 10),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _StatusRelampagoCarrossel extends StatelessWidget {
  final List<Map<String, dynamic>> itens;

  const _StatusRelampagoCarrossel({required this.itens});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.bolt, color: RedeVitaColors.danger, size: 18),
            SizedBox(width: 6),
            Text('Status relâmpago', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 110,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: itens.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => _StatusCard(item: itens[i]),
          ),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  final Map<String, dynamic> item;

  const _StatusCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final expira = DateTime.tryParse(item['expira_em']?.toString() ?? '');
    return Container(
      width: 240,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF3D1A1A), RedeVitaColors.bgCard]),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: RedeVitaColors.danger.withOpacity(0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item['titulo']?.toString() ?? '',
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const Spacer(),
          Text(item['descricao']?.toString() ?? '',
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 11)),
          const SizedBox(height: 6),
          Text(
            expira != null ? 'Expira ${DateFormat('dd/MM HH:mm').format(expira)}' : 'Expira em breve',
            style: const TextStyle(color: RedeVitaColors.danger, fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _FeedCard extends ConsumerWidget {
  final Map<String, dynamic> item;

  const _FeedCard({required this.item});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tipo = item['tipo']?.toString() ?? '';
    final (icone, cor, rotulo) = switch (tipo) {
      'doacao' => (Icons.volunteer_activism_outlined, RedeVitaColors.success, 'Doação'),
      'campanha' => (Icons.campaign_outlined, RedeVitaColors.primary, 'Campanha'),
      _ => (Icons.campaign_outlined, RedeVitaColors.warning, 'Alerta'),
    };
    final criado = DateTime.tryParse(item['criado_em']?.toString() ?? '');
    final comentarios = (item['comentarios'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: RedeVitaColors.bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: RedeVitaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, color: cor, size: 20),
              const SizedBox(width: 8),
              _Pill(texto: rotulo, cor: cor),
              const Spacer(),
              if (item['distancia_km'] != null)
                Text('${item['distancia_km']} km', style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 12)),
              if (criado != null)
                Text(_tempoRelativo(criado), style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 12)),
              if (tipo == 'campanha')
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, size: 18, color: RedeVitaColors.textMuted),
                  color: RedeVitaColors.bgCard,
                  onSelected: (acao) => _moderarItem(context, ref, item, acao),
                  itemBuilder: (_) => [
                    if (item['proprio'] == true)
                      const PopupMenuItem(value: 'ocultar', child: Text('Ocultar')),
                    const PopupMenuItem(value: 'denunciar', child: Text('Denunciar')),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(item['titulo']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          if ((item['descricao']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(item['descricao'].toString(), style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 13, height: 1.4)),
          ],
          if ((item['autor']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('por ${item['autor']}', style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 12)),
          ],
          if (tipo == 'campanha') ...[
            const SizedBox(height: 10),
            _ReacoesRow(item: item),
            if (comentarios.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final c in comentarios)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${c['autor']}: ${c['texto']}',
                    style: const TextStyle(color: RedeVitaColors.textMuted, fontSize: 12),
                  ),
                ),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _comentarItem(context, ref, item),
                icon: const Icon(Icons.chat_bubble_outline, size: 15),
                label: const Text('Comentar', style: TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(foregroundColor: RedeVitaColors.primary),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _tempoRelativo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'agora';
    if (diff.inMinutes < 60) return '${diff.inMinutes}min';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 30) return '${diff.inDays}d';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }
}

class _ReacoesRow extends ConsumerWidget {
  final Map<String, dynamic> item;

  const _ReacoesRow({required this.item});

  static const _reacoes = [
    ('posso_retirar', 'Posso retirar', Icons.local_shipping_outlined),
    ('tenho_unidade', 'Tenho unidade', Icons.medication_outlined),
    ('confirmado', 'Confirmado', Icons.check_circle_outline),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reacoes = (item['reacoes'] as Map?)?.cast<String, dynamic>() ?? const {};
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final (valor, label, icone) in _reacoes)
          Builder(builder: (ctx) {
            final info = (reacoes[valor] as Map?)?.cast<String, dynamic>() ?? const {};
            final total = info['total'] is int ? info['total'] as int : 0;
            final euReagi = info['eu_reagi'] == true;
            return ActionChip(
              avatar: Icon(icone, size: 15, color: euReagi ? RedeVitaColors.success : RedeVitaColors.textMuted),
              label: Text('$label${total > 0 ? ' ($total)' : ''}', style: const TextStyle(fontSize: 11)),
              backgroundColor: euReagi ? RedeVitaColors.success.withOpacity(0.15) : RedeVitaColors.bgInput,
              side: BorderSide(color: euReagi ? RedeVitaColors.success : RedeVitaColors.border),
              onPressed: () => _reagirItem(ctx, ref, item, valor),
            );
          }),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  final String texto;
  final Color cor;

  const _Pill({required this.texto, required this.cor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: cor.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cor.withOpacity(0.4)),
      ),
      child: Text(texto, style: TextStyle(color: cor, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/api_client.dart';
import '../../core/offline/offline_queue.dart';
import '../../core/providers.dart';
import '../../core/realtime/realtime_providers.dart';
import '../../core/theme.dart';
import '../../shared/widgets/cards.dart';
import '../../shared/widgets/modals.dart';
import '../../shared/widgets/states.dart';

class ScannerPage extends StatefulWidget {
  const ScannerPage({super.key});

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> {
  final _controller = MobileScannerController();
  bool _processou = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_processou) return;
    final codigo = capture.barcodes.firstOrNull?.rawValue;
    if (codigo == null || codigo.isEmpty) return;
    _processou = true;
    Navigator.of(context).pop(codigo);
  }

  @override
  Widget build(BuildContext context) {
    final suportado = defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    return Scaffold(
      appBar: AppBar(title: const Text('Ler QR / Código de barras')),
      body: suportado
          ? MobileScanner(controller: _controller, onDetect: _onDetect)
          : const EmptyView(
              icon: Icons.qr_code_scanner,
              message: 'Leitor de QR disponível apenas em Android/iOS. No desktop, preencha os dados manualmente.',
            ),
    );
  }
}

class TriagemPage extends ConsumerStatefulWidget {
  const TriagemPage({super.key});

  @override
  ConsumerState<TriagemPage> createState() => _TriagemPageState();
}

class _TriagemPageState extends ConsumerState<TriagemPage> {
  final _nome = TextEditingController();
  final _lote = TextEditingController();
  final _validade = TextEditingController();
  final _quantidade = TextEditingController();
  final _principio = TextEditingController();
  final _doador = TextEditingController();
  final _obs = TextEditingController();
  String _tarja = 'Sem Tarja';
  bool _enviando = false;
  Map<String, dynamic>? _ultimoResultado;

  static const _tarjas = ['Sem Tarja', 'Amarela', 'Vermelha', 'Portaria 344'];

  @override
  void dispose() {
    for (final c in [_nome, _lote, _validade, _quantidade, _principio, _doador, _obs]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _escanear() async {
    final codigo = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const ScannerPage()),
    );
    if (codigo == null || codigo.isEmpty) return;
    try {
      final json = jsonDecode(codigo);
      if (json is Map<String, dynamic>) {
        _nome.text = (json['nome'] ?? json['nome_comercial'] ?? json['medicamento'] ?? '').toString();
        _lote.text = (json['lote'] ?? '').toString();
        _validade.text = (json['data_validade'] ?? json['validade'] ?? '').toString();
        _quantidade.text = (json['quantidade'] ?? '').toString();
        _principio.text = (json['principio_ativo'] ?? '').toString();
        final tarja = (json['tarja'] ?? '').toString();
        if (_tarjas.contains(tarja)) setState(() => _tarja = tarja);
        return;
      }
    } catch (_) {}
    if (_nome.text.isEmpty) _nome.text = codigo;
  }

  Future<void> _enviar() async {
    if (_nome.text.trim().isEmpty || _lote.text.trim().isEmpty || _validade.text.trim().isEmpty || _quantidade.text.trim().isEmpty) {
      showAppSnack(context, 'Preencha nome, lote, validade e quantidade.', error: true);
      return;
    }
    setState(() => _enviando = true);
    try {
      final resultado = await ref.read(offlineQueueProvider).submit('/api/v1/triagem', {
        'nome': _nome.text.trim(),
        'lote': _lote.text.trim(),
        'data_validade': _validade.text.trim(),
        'quantidade': _quantidade.text.trim(),
        'tarja': _tarja,
        'principio_ativo': _principio.text.trim().isEmpty ? null : _principio.text.trim(),
        'doador': _doador.text.trim().isEmpty ? 'Não informado' : _doador.text.trim(),
        'observacoes': _obs.text.trim().isEmpty ? null : _obs.text.trim(),
      });
      if (resultado == SubmitResult.enfileirado) {
        if (mounted) showAppSnack(context, 'Sem conexão — triagem na fila, será enviada ao reconectar.');
      } else {
        bumpDataVersion(ref);
        if (mounted) showAppSnack(context, 'Medicamento triado e adicionado ao inventário.');
        _limpar();
      }
    } catch (e) {
      if (mounted) showAppSnack(context, 'Erro na triagem: $e', error: true);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  void _limpar() {
    for (final c in [_nome, _lote, _validade, _quantidade, _principio, _doador, _obs]) {
      c.clear();
    }
    setState(() => _tarja = 'Sem Tarja');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: 'Triagem de Entrada',
            subtitle: 'Recebimento rápido em campo — escaneie o QR ou preencha manualmente',
            actions: [
              FilledButton.icon(
                onPressed: _enviando ? null : _enviar,
                icon: const Icon(Icons.check, size: 18),
                label: Text(_enviando ? 'Enviando...' : 'Confirmar triagem'),
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _escanear,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Escanear QR / código de barras'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: RedeVitaColors.primary,
                      side: const BorderSide(color: RedeVitaColors.primary),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Dados do medicamento',
                  child: Column(
                    children: [
                      TextField(controller: _nome, style: const TextStyle(color: RedeVitaColors.textMain), decoration: const InputDecoration(labelText: 'Nome do medicamento *')),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: TextField(controller: _lote, style: const TextStyle(color: RedeVitaColors.textMain), decoration: const InputDecoration(labelText: 'Lote *'))),
                          const SizedBox(width: 10),
                          Expanded(child: TextField(controller: _quantidade, keyboardType: TextInputType.number, style: const TextStyle(color: RedeVitaColors.textMain), decoration: const InputDecoration(labelText: 'Quantidade *'))),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: TextField(controller: _validade, style: const TextStyle(color: RedeVitaColors.textMain), decoration: const InputDecoration(labelText: 'Validade (AAAA-MM-DD) *', hintText: '2026-12-31'))),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _tarja,
                              dropdownColor: RedeVitaColors.bgCard,
                              style: const TextStyle(color: RedeVitaColors.textMain),
                              decoration: const InputDecoration(labelText: 'Tarja'),
                              items: [for (final t in _tarjas) DropdownMenuItem(value: t, child: Text(t))],
                              onChanged: (v) => setState(() => _tarja = v ?? 'Sem Tarja'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(controller: _principio, style: const TextStyle(color: RedeVitaColors.textMain), decoration: const InputDecoration(labelText: 'Princípio ativo')),
                      const SizedBox(height: 10),
                      TextField(controller: _doador, style: const TextStyle(color: RedeVitaColors.textMain), decoration: const InputDecoration(labelText: 'Doador / origem')),
                      const SizedBox(height: 10),
                      TextField(controller: _obs, maxLines: 2, style: const TextStyle(color: RedeVitaColors.textMain), decoration: const InputDecoration(labelText: 'Observações')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/widgets/cards.dart';
import '../../shared/widgets/states.dart';

class ModulesPage extends ConsumerStatefulWidget {
  final String route;

  const ModulesPage({super.key, required this.route});

  @override
  ConsumerState<ModulesPage> createState() => _ModulesPageState();
}

class _ModulesPageState extends ConsumerState<ModulesPage> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  static const _meta = <String, (String, IconData, String)>{
    '/iot': ('Radar de Integridade IoT', Icons.sensors_outlined, 'Telemetria e sensores das unidades.'),
    '/relatorios': ('Relatórios', Icons.bar_chart_outlined, 'Indicadores e exportações do sistema.'),
    '/campanhas': ('Campanhas', Icons.campaign_outlined, 'Campanhas de arrecadação e divulgação.'),
    '/impacto': ('Impacto Social', Icons.favorite_outline, 'Métricas de impacto da rede.'),
    '/ajuda': ('Central de Ajuda', Icons.help_outline, 'Suporte e documentação do sistema.'),
    '/admin/notificacoes': ('Notificações', Icons.notifications_outlined, 'Central de notificações do sistema.'),
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ref.read(apiClientProvider).get(widget.route);
      if (mounted) setState(() => _data = data is Map<String, dynamic> ? data : {'itens': data});
    } catch (_) {
      if (mounted) setState(() => _error = 'Módulo indisponível no momento.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final meta = _meta[widget.route] ?? ('Módulo', Icons.apps, '');
    return Scaffold(
      appBar: AppBar(title: Text(meta.$1)),
      body: _loading
          ? const LoadingView()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _data == null || (_data!.isEmpty)
                  ? EmptyView(message: meta.$3.isNotEmpty ? meta.$3 : 'Nenhum dado disponível.')
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        PageHeader(title: meta.$1, subtitle: meta.$3),
                        for (final e in _data!.entries)
                          if (e.value is List && (e.value as List).isNotEmpty)
                            SectionCard(
                              title: e.key,
                              icon: meta.$2,
                              child: Column(
                                children: [
                                  for (final item in (e.value as List).take(10))
                                    ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(item.toString(), style: const TextStyle(fontSize: 13)),
                                    ),
                                ],
                              ),
                            ),
                        if (_data!.entries.every((e) => e.value is! List || (e.value as List).isEmpty))
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                'Módulo "${meta.$1}" disponível via API. Acesse os dados detalhados em breve.',
                                style: const TextStyle(color: RedeVitaColors.textMuted),
                              ),
                            ),
                          ),
                      ],
                    ),
    );
  }
}

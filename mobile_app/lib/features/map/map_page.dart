import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../shared/widgets/modals.dart';
import '../../shared/widgets/states.dart';

class MapPage extends ConsumerWidget {
  const MapPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mapa = ref.watch(mapaProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Mapa')),
      body: mapa.when(
        loading: () => const LoadingView(message: 'Carregando mapa...'),
        error: (e, _) => ErrorView(message: 'Erro ao carregar estabelecimentos.', onRetry: () => ref.invalidate(mapaProvider)),
        data: (data) {
          final pontos = (data['pontos'] as List?) ?? [];
          final markers = <Marker>[];
          for (final p in pontos.cast<Map<String, dynamic>>()) {
            final latRaw = p['lat'];
            final lonRaw = p['lon'] ?? p['lng'];
            final lat = latRaw is num ? latRaw.toDouble() : double.tryParse('$latRaw');
            final lon = lonRaw is num ? lonRaw.toDouble() : double.tryParse('$lonRaw');
            if (lat == null || lon == null) continue;
            final nome = p['nome']?.toString() ?? p['nome_fantasia']?.toString() ?? 'Estabelecimento';
            final tipo = p['tipo']?.toString() ?? '';
            final parceiro = p['parceiro'] == true || p['rede_vita'] == true;
            markers.add(Marker(
              point: LatLng(lat, lon),
              width: 90,
              height: 40,
              child: GestureDetector(
                onTap: () => showAppSnack(context, '$nome${tipo.isNotEmpty ? ' · $tipo' : ''}'),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      nome.length > 18 ? '${nome.substring(0, 18)}…' : nome,
                      style: const TextStyle(fontSize: 9, color: RedeVitaColors.textMain),
                      textAlign: TextAlign.center,
                    ),
                    Icon(
                      Icons.location_on,
                      color: parceiro ? RedeVitaColors.success : RedeVitaColors.textMuted,
                      size: 30,
                    ),
                  ],
                ),
              ),
            ));
          }
          final center = markers.isNotEmpty
              ? markers.first.point
              : const LatLng(-23.5, -46.8);
          return Stack(
            children: [
              FlutterMap(
                options: MapOptions(initialCenter: center, initialZoom: 12),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.redevita.app',
                  ),
                  MarkerLayer(markers: markers),
                ],
              ),
              Positioned(
                left: 12,
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: RedeVitaColors.bgCard.withOpacity(0.9),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: RedeVitaColors.border),
                  ),
                  child: Text(
                    '${pontos.length} estabelecimento(s) · verde = parceiro',
                    style: const TextStyle(fontSize: 11, color: RedeVitaColors.textMuted),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

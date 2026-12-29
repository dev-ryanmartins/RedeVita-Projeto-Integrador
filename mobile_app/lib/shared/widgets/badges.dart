import 'package:flutter/material.dart';

import '../../core/theme.dart';

class SemaforoBadge extends StatelessWidget {
  final int? status;
  final String? label;

  const SemaforoBadge({super.key, this.status, this.label});

  @override
  Widget build(BuildContext context) {
    final (text, color, icon) = switch (status) {
      0 => ('SEGURO', RedeVitaColors.success, Icons.check_circle_outline),
      1 => ('ATENÇÃO', RedeVitaColors.warning, Icons.warning_amber_rounded),
      2 => ('VENCIDO', RedeVitaColors.danger, Icons.error_outline),
      _ => (label ?? '—', RedeVitaColors.textMuted, Icons.help_outline),
    };
    return _Pill(text: text, color: color, icon: icon);
  }
}

class TarjaBadge extends StatelessWidget {
  final String tarja;

  const TarjaBadge({super.key, required this.tarja});

  @override
  Widget build(BuildContext context) {
    final normalized = tarja.toLowerCase();
    final Color color;
    final IconData icon;
    if (normalized.contains('344') || normalized.contains('controlad')) {
      color = RedeVitaColors.danger;
      icon = Icons.dangerous;
    } else if (normalized.contains('vermelh')) {
      color = const Color(0xFFEF4444);
      icon = Icons.medical_services_outlined;
    } else if (normalized.contains('amarel')) {
      color = RedeVitaColors.warning;
      icon = Icons.medication_outlined;
    } else {
      color = RedeVitaColors.textMuted;
      icon = Icons.medication_liquid_outlined;
    }
    return _Pill(text: tarja.isEmpty ? 'SEM TARJA' : tarja.toUpperCase(), color: color, icon: icon);
  }
}

class StatusPill extends StatelessWidget {
  final String status;
  final Map<String, (String, Color, IconData)>? labels;

  const StatusPill({super.key, required this.status, this.labels});

  @override
  Widget build(BuildContext context) {
    final map = labels ??
        const {
          'pendente': ('Pendente', RedeVitaColors.warning, Icons.schedule),
          'reservada': ('Reservada', RedeVitaColors.warning, Icons.bookmark_outline),
          'aprovada': ('Aprovada', RedeVitaColors.primary, Icons.verified_outlined),
          'confirmada': ('Confirmada', RedeVitaColors.primary, Icons.check_circle_outline),
          'dispensada': ('Dispensada', RedeVitaColors.success, Icons.check_circle),
          'despachada': ('Despachada', RedeVitaColors.success, Icons.local_shipping_outlined),
          'rejeitada': ('Rejeitada', RedeVitaColors.danger, Icons.cancel_outlined),
          'cancelada': ('Cancelada', RedeVitaColors.danger, Icons.cancel_outlined),
          'expirada': ('Expirada', RedeVitaColors.textMuted, Icons.history),
          'disponivel': ('Disponível', RedeVitaColors.success, Icons.inventory_2_outlined),
          'reservado': ('Reservado', RedeVitaColors.warning, Icons.bookmark_outline),
        };
    final key = status.toLowerCase();
    final entry = map[key] ?? (status, RedeVitaColors.textMuted, Icons.info_outline);
    return _Pill(text: entry.$1, color: entry.$2, icon: entry.$3);
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData icon;

  const _Pill({required this.text, required this.color, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

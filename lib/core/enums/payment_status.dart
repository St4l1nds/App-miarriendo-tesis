import 'package:flutter/material.dart';
import '../../config/theme/app_theme.dart';

enum PaymentTimingStatus { onTime, late, overdue, pending }

extension PaymentTimingStatusExtension on PaymentTimingStatus {
  String get label {
    switch (this) {
      case PaymentTimingStatus.onTime:
        return 'A TIEMPO';
      case PaymentTimingStatus.late:
        return 'ATRASADO';
      case PaymentTimingStatus.overdue:
        return 'VENCIDO';
      case PaymentTimingStatus.pending:
        return 'PENDIENTE';
    }
  }

  Color get color {
    switch (this) {
      case PaymentTimingStatus.onTime:
        return const Color(0xFF00C853);
      case PaymentTimingStatus.late:
        return const Color(0xFFF57C00);
      case PaymentTimingStatus.overdue:
        return const Color(0xFFD32F2F);
      case PaymentTimingStatus.pending:
        return const Color(0xFF2962FF);
    }
  }

  IconData get icon {
    switch (this) {
      case PaymentTimingStatus.onTime:
        return Icons.check_circle_outline_rounded;
      case PaymentTimingStatus.late:
        return Icons.schedule_rounded;
      case PaymentTimingStatus.overdue:
        return Icons.timer_off_rounded;
      case PaymentTimingStatus.pending:
        return Icons.hourglass_top_rounded;
    }
  }
}

enum PaymentAmountStatus { complete, incomplete, advance, none }

/// Estado de sincronización de un PaymentModel con el backend remoto.
///
/// Este enum responde directamente al requerimiento de la tesis:
///   "PaymentModel (debe tener atributos críticos como id, amount, date,
///    y syncStatus). sync_status (Enum: pending, syncing, synced, conflict)"
///
/// El valor se computa dinámicamente consultando [OfflineSyncService]:
///   • synced   → el documento está consolidado en Firestore sin mutaciones locales.
///   • pending  → existe una mutación encolada esperando red.
///   • syncing  → el motor está procesando lotes que incluyen este documento.
///   • conflict → la última sincronización reportó un choque de versiones
///                (Server Wins) y la mutación local fue descartada.
enum PaymentSyncStatus { synced, pending, syncing, conflict }

extension PaymentSyncStatusExtension on PaymentSyncStatus {
  String get label {
    switch (this) {
      case PaymentSyncStatus.synced:
        return 'SINCRONIZADO';
      case PaymentSyncStatus.pending:
        return 'PENDIENTE SYNC';
      case PaymentSyncStatus.syncing:
        return 'SINCRONIZANDO';
      case PaymentSyncStatus.conflict:
        return 'CONFLICTO';
    }
  }

  Color get color {
    switch (this) {
      case PaymentSyncStatus.synced:
        return const Color(0xFF00897B);
      case PaymentSyncStatus.pending:
        return const Color(0xFFF57C00);
      case PaymentSyncStatus.syncing:
        return const Color(0xFF2962FF);
      case PaymentSyncStatus.conflict:
        return const Color(0xFFD32F2F);
    }
  }

  IconData get icon {
    switch (this) {
      case PaymentSyncStatus.synced:
        return Icons.cloud_done_rounded;
      case PaymentSyncStatus.pending:
        return Icons.cloud_queue_rounded;
      case PaymentSyncStatus.syncing:
        return Icons.cloud_sync_rounded;
      case PaymentSyncStatus.conflict:
        return Icons.cloud_off_rounded;
    }
  }
}


extension PaymentAmountStatusExtension on PaymentAmountStatus {
  String get label {
    switch (this) {
      case PaymentAmountStatus.complete:
        return 'COMPLETO';
      case PaymentAmountStatus.incomplete:
        return 'INCOMPLETO';
      case PaymentAmountStatus.advance:
        return 'A FAVOR';
      case PaymentAmountStatus.none:
        return 'SIN PAGO';
    }
  }

  Color get color {
    switch (this) {
      case PaymentAmountStatus.complete:
        return const Color(0xFF00C853);
      case PaymentAmountStatus.incomplete:
        return const Color(0xFFFF6347);
      case PaymentAmountStatus.advance:
        return AppTheme.secondaryViolet;
      case PaymentAmountStatus.none:
        return Colors.grey;
    }
  }

  IconData get icon {
    switch (this) {
      case PaymentAmountStatus.complete:
        return Icons.verified_rounded;
      case PaymentAmountStatus.incomplete:
        return Icons.pie_chart_rounded;
      case PaymentAmountStatus.advance:
        return Icons.star_rounded;
      case PaymentAmountStatus.none:
        return Icons.remove_circle_outline_rounded;
    }
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../config/theme/app_theme.dart';
import '../../../core/services/offline_sync_service.dart';
import '../../../core/sync/data_consistency_service.dart';
import '../../../core/sync/demo_data_seeder.dart';

class SyncStatusScreen extends StatelessWidget {
  const SyncStatusScreen({super.key});

  static void show(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SyncStatusScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: OfflineSyncService.instance,
      child: const _SyncStatusView(),
    );
  }
}

class _SyncStatusView extends StatelessWidget {
  const _SyncStatusView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: const Text('Estado de sincronización'),
        actions: [
          Consumer<OfflineSyncService>(
            builder: (_, sync, __) => sync.hasConflicts
                ? TextButton.icon(
                    onPressed: () => _confirmClearConflicts(context, sync),
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: const Text('Limpiar'),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
      body: Consumer<OfflineSyncService>(
        builder: (context, sync, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _ConnectionCard(sync: sync),
              const SizedBox(height: 12),
              _PendingCard(sync: sync),
              const SizedBox(height: 12),
              _EvaluationMetricsCard(sync: sync),
              const SizedBox(height: 12),
              _EvaluationTestRunnerCard(sync: sync),
              const SizedBox(height: 12),
              _EvaluationScenariosCard(sync: sync),
              if (sync.conflictLog.isNotEmpty) ...[
                const SizedBox(height: 12),
                _ConflictsCard(sync: sync),
              ],
              const SizedBox(height: 12),
              _AuditCard(sync: sync),
              const SizedBox(height: 12),
              _DemoSeederCard(sync: sync),
              const SizedBox(height: 12),
              _DangerZoneCard(sync: sync),
              const SizedBox(height: 12),
              _MetricsInfo(),
            ],
          );
        },
      ),
    );
  }

  void _confirmClearConflicts(BuildContext context, OfflineSyncService sync) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Limpiar conflictos'),
        content: const Text(
          '¿Deseas marcar todos los conflictos como revisados y eliminarlos del registro?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              // Delegamos en DataConsistencyService, que es el punto de
              // entrada documentado para la resolución de conflictos.
              DataConsistencyService.instance.clearAllConflicts();
            },
            child: const Text('Limpiar todo'),
          ),
        ],
      ),
    );
  }
}

class _ConnectionCard extends StatelessWidget {
  final OfflineSyncService sync;

  const _ConnectionCard({required this.sync});

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = switch (sync.connectionState) {
      NetworkConnectionState.online => (
        Icons.wifi_rounded,
        Colors.green,
        'Conectado',
      ),
      NetworkConnectionState.offline => (
        Icons.wifi_off_rounded,
        Colors.red,
        'Sin conexión',
      ),
      NetworkConnectionState.checking => (
        Icons.sync_rounded,
        Colors.orange,
        'Verificando...',
      ),
    };

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Estado de conexión',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 24),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                    if (sync.statusMessage.isNotEmpty)
                      SizedBox(
                        width: MediaQuery.of(context).size.width - 120,
                        child: Text(
                          sync.statusMessage,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            if (sync.isOffline) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => sync.refreshConnectionState(force: true),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Reintentar conexión'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PendingCard extends StatelessWidget {
  final OfflineSyncService sync;

  const _PendingCard({required this.sync});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'Cola de sincronización',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppTheme.primaryBlue,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: sync.pendingBatchCount > 0
                        ? Colors.orange.shade50
                        : Colors.green.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${sync.pendingBatchCount} pendiente${sync.pendingBatchCount == 1 ? '' : 's'}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: sync.pendingBatchCount > 0
                          ? Colors.orange.shade700
                          : Colors.green.shade700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (sync.pendingBatchCount == 0)
              Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    color: Colors.green.shade500,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Todo sincronizado con la nube',
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                  ),
                ],
              )
            else ...[
              Text(
                'Hay ${sync.pendingBatchCount} operación${sync.pendingBatchCount == 1 ? '' : 'es'} guardada${sync.pendingBatchCount == 1 ? '' : 's'} localmente pendiente${sync.pendingBatchCount == 1 ? '' : 's'} de enviar a la nube.',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
              if (sync.isOnline) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: sync.isProcessingQueue
                        ? null
                        : () => sync.processPendingBatches(),
                    icon: sync.isProcessingQueue
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.cloud_upload_outlined, size: 18),
                    label: Text(
                      sync.isProcessingQueue
                          ? 'Sincronizando...'
                          : 'Sincronizar ahora',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryBlue,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
            if (sync.isProcessingQueue) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: sync.syncProgress > 0 ? sync.syncProgress : null,
                  minHeight: 6,
                  backgroundColor: Colors.grey.shade200,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppTheme.primaryBlue,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${sync.syncProgressPercent}% completado',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConflictsCard extends StatelessWidget {
  final OfflineSyncService sync;

  const _ConflictsCard({required this.sync});

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy HH:mm');

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.red.shade100),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.red,
                  size: 18,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Conflictos de sincronización',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: Colors.red,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${sync.conflictLog.length}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.red.shade700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Estas operaciones no pudieron aplicarse porque otro dispositivo ya modificó el mismo dato. Revisa cada caso y decide si requiere corrección manual.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 12),
            const Divider(),
            ...sync.conflictLog.map(
              (conflict) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            conflict.description,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            conflict.conflictMessage,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.red.shade600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            fmt.format(conflict.occurredAt),
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade400,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.visibility_outlined,
                        color: AppTheme.primaryBlue,
                        size: 20,
                      ),
                      tooltip: 'Ver detalle',
                      onPressed: () => _showConflictDetail(context, conflict),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.check_circle_outline,
                        color: Colors.green.shade500,
                        size: 20,
                      ),
                      tooltip: 'Marcar como revisado',
                      onPressed: () => DataConsistencyService.instance
                          .dismissConflict(conflict.id),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showConflictDetail(BuildContext context, SyncConflictRecord conflict) {
    final fmt = DateFormat('dd/MM/yyyy HH:mm');
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            20 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Detalle del conflicto',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                _DetailRow(label: 'Operación', value: conflict.description),
                _DetailRow(
                  label: 'Fecha',
                  value: fmt.format(conflict.occurredAt),
                ),
                _DetailRow(label: 'Motivo', value: conflict.conflictMessage),
                if (conflict.documentPaths.isNotEmpty)
                  _DetailRow(
                    label: 'Documento(s)',
                    value: conflict.documentPaths.join('\n'),
                  ),
                if (conflict.mutationTypes.isNotEmpty)
                  _DetailRow(
                    label: 'Mutación',
                    value: conflict.mutationTypes.join(', '),
                  ),
                if (conflict.localPayloadPreview.isNotEmpty)
                  _DetailRow(
                    label: 'Dato offline conservado',
                    value: conflict.localPayloadPreview,
                  ),
                if (conflict.documentPaths.isNotEmpty)
                  FutureBuilder<Map<String, dynamic>?>(
                    future: sync.getDocument(conflict.documentPaths.first),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: LinearProgressIndicator(minHeight: 3),
                        );
                      }
                      final onlineData = snapshot.data;
                      if (onlineData == null) {
                        return const _DetailRow(
                          label: 'Dato online válido',
                          value:
                              'No se pudo leer el documento online/cache en este momento.',
                        );
                      }
                      return _DetailRow(
                        label: 'Dato online válido',
                        value: _formatOnlineData(onlineData),
                      );
                    },
                  ),
                _DetailRow(
                  label: 'Criterio de resolución',
                  value: conflict.resolutionPolicy.isNotEmpty
                      ? conflict.resolutionPolicy
                      : 'Revisar manualmente antes de corregir el dato en producción.',
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      // El punto de entrada para resolución manual de
                      // conflictos es DataConsistencyService (Cap. 5.6).
                      DataConsistencyService.instance.dismissConflict(
                        conflict.id,
                      );
                    },
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Marcar como revisado'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryBlue,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatOnlineData(Map<String, dynamic> data) {
    final interesting = <String, Object?>{};
    for (final key in <String>[
      'residentName',
      'unitName',
      'amount',
      'amountPaid',
      'paymentType',
      'statusLabel',
      'accountBalance',
      'name',
      'updatedBy',
      'createdBy',
      'syncVersion',
    ]) {
      if (data.containsKey(key)) interesting[key] = data[key];
    }
    return interesting.isEmpty ? data.toString() : interesting.toString();
  }
}

class _EvaluationMetricsCard extends StatelessWidget {
  final OfflineSyncService sync;

  const _EvaluationMetricsCard({required this.sync});

  @override
  Widget build(BuildContext context) {
    final metrics = sync.metrics;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'Métricas de evaluación',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppTheme.primaryBlue,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Reiniciar métricas',
                  onPressed: () => _confirmReset(context, sync),
                  icon: const Icon(Icons.restart_alt_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Bloque 1: Latencia (RNF-02 de la tesis: <3s para lote de 50)
            _MetricRow(
              icon: Icons.speed_rounded,
              label: 'Latencia promedio reciente',
              value: _formatMillis(metrics.recentAverageLatencyMillis),
              color: AppTheme.primaryBlue,
            ),
            const Divider(height: 18),
            _MetricRow(
              icon: Icons.timeline_rounded,
              label: 'Latencia mediana reciente',
              value: _formatMillis(metrics.recentMedianLatencyMillis),
              color: AppTheme.primaryBlue,
            ),
            const Divider(height: 18),
            _MetricRow(
              icon: Icons.trending_up_rounded,
              label: 'Latencia máxima registrada',
              value: _formatMillis(metrics.maxLatencyMillis ?? 0),
              color: Colors.deepOrange,
            ),
            const Divider(height: 18),
            _MetricRow(
              icon: Icons.dynamic_feed_rounded,
              label: 'Lote más grande procesado',
              value:
                  metrics.largestBatchMutationCount != null &&
                      metrics.largestBatchMutationCount! > 0
                  ? '${metrics.largestBatchMutationCount} mutaciones'
                  : 'Sin datos',
              color: Colors.indigo,
            ),
            const Divider(height: 18),
            _MetricRow(
              icon: Icons.history_rounded,
              label: 'Muestras de latencia recolectadas',
              value:
                  '${metrics.recentSamples.length} / '
                  '${SyncEvaluationMetrics.maxLatencySamples}',
              color: Colors.blueGrey,
            ),
            const Divider(height: 22, thickness: 1),
            _MetricRow(
              icon: Icons.fact_check_outlined,
              label: 'Transacciones evaluadas',
              value: '${metrics.evaluatedOperations}',
              color: Colors.blueGrey.shade700,
            ),
            const Divider(height: 18),
            _MetricRow(
              icon: Icons.check_circle_outline_rounded,
              label: 'Sincronizadas correctamente',
              value: '${metrics.successfulOperations}',
              color: Colors.green,
            ),
            const Divider(height: 18),
            _MetricRow(
              icon: Icons.error_outline_rounded,
              label: 'Fallidas',
              value: '${metrics.failedOperations}',
              color: metrics.failedOperations > 0 ? Colors.red : Colors.grey,
            ),
            const Divider(height: 22, thickness: 1),
            // Bloque 2: Convergencia (Cap. 6.6.2 y 6.6.4 de la tesis)
            _MetricRow(
              icon: Icons.cloud_done_outlined,
              label: 'Tasa de sincronización exitosa',
              value: '${metrics.syncSuccessRatePercent}%',
              color: Colors.green,
            ),
            const Divider(height: 18),
            _MetricRow(
              icon: Icons.warning_amber_rounded,
              label: 'Tasa de conflictos',
              value: '${metrics.conflictRatePercent}%',
              color: metrics.conflictRatePercent > 0
                  ? Colors.red
                  : Colors.green,
            ),
            const Divider(height: 18),
            _MetricRow(
              icon: Icons.wifi_protected_setup_rounded,
              label: 'Recuperaciones de conexión',
              value: '${metrics.recoveredConnections}',
              color: Colors.teal,
            ),
            const Divider(height: 18),
            _MetricRow(
              icon: Icons.inventory_2_outlined,
              label: 'Operaciones offline encoladas',
              value: '${metrics.queuedOperations}',
              color: Colors.orange,
            ),
            if (metrics.recentSamples.isNotEmpty) ...[
              const Divider(height: 22, thickness: 1),
              const Text(
                'Últimas muestras (más recientes primero)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 8),
              ...metrics.recentSamples.reversed
                  .take(5)
                  .map(
                    (sample) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Icon(
                            sample.appliedImmediately
                                ? Icons.bolt_rounded
                                : Icons.cloud_upload_outlined,
                            size: 14,
                            color: sample.appliedImmediately
                                ? Colors.amber.shade700
                                : AppTheme.primaryBlue,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${sample.mutationCount} mut.',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            _formatMillis(sample.latencyMillis),
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade700,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            DateFormat('HH:mm:ss').format(sample.occurredAt),
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }

  static String _formatMillis(int millis) {
    if (millis <= 0) return 'Sin datos';
    if (millis < 1000) return '${millis}ms';
    return '${(millis / 1000).toStringAsFixed(1)}s';
  }

  void _confirmReset(BuildContext context, OfflineSyncService sync) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reiniciar métricas'),
        content: const Text(
          'Esto reinicia los contadores de evaluación, sin borrar datos ni cola de sincronización.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              sync.resetEvaluationMetrics();
            },
            child: const Text('Reiniciar'),
          ),
        ],
      ),
    );
  }
}

class _AuditCard extends StatelessWidget {
  final OfflineSyncService sync;

  const _AuditCard({required this.sync});

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy HH:mm');
    final records = sync.auditLog.take(8).toList();
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'Historial de cambios',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppTheme.primaryBlue,
                  ),
                ),
                const Spacer(),
                if (sync.auditLog.isNotEmpty)
                  TextButton(
                    onPressed: sync.clearAuditLog,
                    child: const Text('Limpiar'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (records.isEmpty)
              Text(
                'Aún no hay operaciones registradas en el historial local.',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              )
            else
              ...records.map((record) {
                final (icon, color, label) = _statusInfo(record.status);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 19, color: color),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              record.description,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$label · ${record.message}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            Text(
                              fmt.format(record.occurredAt),
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade400,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  (IconData, Color, String) _statusInfo(SyncAuditStatus status) {
    return switch (status) {
      SyncAuditStatus.queued => (
        Icons.inventory_2_outlined,
        Colors.orange,
        'Pendiente',
      ),
      SyncAuditStatus.synced => (
        Icons.cloud_done_outlined,
        Colors.green,
        'Sincronizado',
      ),
      SyncAuditStatus.conflict => (
        Icons.warning_amber_rounded,
        Colors.red,
        'Conflicto',
      ),
      SyncAuditStatus.failed => (Icons.error_outline, Colors.red, 'Fallido'),
    };
  }
}

class _EvaluationScenariosCard extends StatelessWidget {
  final OfflineSyncService sync;

  const _EvaluationScenariosCard({required this.sync});

  @override
  Widget build(BuildContext context) {
    final metrics = sync.metrics;
    final scenarios = [
      _ScenarioState(
        title: 'Operación normal online',
        detail: 'Registros aplicados directamente en Firebase.',
        done: metrics.appliedOnlineOperations > 0,
        value: '${metrics.appliedOnlineOperations}',
      ),
      _ScenarioState(
        title: 'Operación sin conexión',
        detail: 'Cambios guardados localmente en cola.',
        done: metrics.queuedOperations > 0 || sync.pendingBatchCount > 0,
        value: '${metrics.queuedOperations + sync.pendingBatchCount}',
      ),
      _ScenarioState(
        title: 'Sincronización al reconectar',
        detail: 'Cola enviada a la nube tras recuperar conexión.',
        done: metrics.successfulOperations > 0,
        value: '${metrics.successfulOperations}',
      ),
      _ScenarioState(
        title: 'Conflicto de datos',
        detail: 'Operación offline retenida para revisión manual.',
        done: metrics.conflictOperations > 0 || sync.hasConflicts,
        value: '${metrics.conflictOperations + sync.conflictLog.length}',
      ),
      _ScenarioState(
        title: 'Recuperación ante fallos',
        detail: 'Reconexiones detectadas por el servicio offline-first.',
        done: metrics.recoveredConnections > 0,
        value: '${metrics.recoveredConnections}',
      ),
    ];

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Escenarios de evaluación',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Estos indicadores se activan con el uso real de la app y sirven para defender las pruebas del plan.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 12),
            ...scenarios.map((scenario) => _ScenarioRow(scenario: scenario)),
          ],
        ),
      ),
    );
  }
}

class _ScenarioState {
  final String title;
  final String detail;
  final bool done;
  final String value;

  const _ScenarioState({
    required this.title,
    required this.detail,
    required this.done,
    required this.value,
  });
}

class _ScenarioRow extends StatelessWidget {
  final _ScenarioState scenario;

  const _ScenarioRow({required this.scenario});

  @override
  Widget build(BuildContext context) {
    final color = scenario.done ? Colors.green : Colors.grey;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              scenario.done
                  ? Icons.check_circle_outline
                  : Icons.radio_button_unchecked,
              size: 17,
              color: color,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  scenario.title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  scenario.detail,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            scenario.value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _MetricRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade500,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          SelectableText(
            value,
            style: const TextStyle(fontSize: 13, height: 1.25),
          ),
        ],
      ),
    );
  }
}

class _MetricsInfo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Arquitectura offline-first',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(height: 12),
            _InfoRow(
              icon: Icons.storage_outlined,
              text:
                  'La BD local (Firestore cache) es la fuente principal durante operación sin internet.',
            ),
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.cloud_sync_outlined,
              text:
                  'Los cambios offline se encolan y sincronizan automáticamente al recuperar conexión.',
            ),
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.balance_outlined,
              text:
                  'En conflictos de datos financieros, el registro en línea tiene prioridad. El offline queda registrado aquí para revisión.',
            ),
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.manage_history_outlined,
              text:
                  'Cada operación registra el usuario que la realizó (createdBy / updatedBy) para trazabilidad completa.',
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppTheme.primaryBlue),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Ejecutor de pruebas para el Capítulo 6 de la tesis
// ─────────────────────────────────────────────────────────────────────────────

class _EvaluationTestRunnerCard extends StatefulWidget {
  final OfflineSyncService sync;
  const _EvaluationTestRunnerCard({required this.sync});

  @override
  State<_EvaluationTestRunnerCard> createState() =>
      _EvaluationTestRunnerCardState();
}

class _EvaluationTestRunnerCardState extends State<_EvaluationTestRunnerCard> {
  bool _running = false;
  int _selectedCount = 50;
  EvaluationTestResult? _lastResult;

  static const _availableSizes = [10, 25, 50, 100];

  Future<void> _runTest() async {
    setState(() {
      _running = true;
      _lastResult = null;
    });
    try {
      final result = await widget.sync.runEvaluationTest(
        transactionCount: _selectedCount,
      );
      if (!mounted) return;
      setState(() => _lastResult = result);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Prueba completada: ${result.transactionCount} transacciones '
            'en ${result.totalGenerationMillis} ms',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          content: Text('Error en la prueba: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _cleanup() async {
    setState(() => _running = true);
    try {
      await widget.sync.cleanupEvaluationTestData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.blue,
          behavior: SnackBarBehavior.floating,
          content: Text('Datos de prueba eliminados de Firestore'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
          content: Text('No se pudo limpiar: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.deepPurple.shade100),
      ),
      color: Colors.deepPurple.shade50.withValues(alpha: 0.3),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.science_outlined,
                  color: Colors.deepPurple.shade700,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  'Ejecutor de pruebas (Cap. 6 tesis)',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: Colors.deepPurple.shade700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Genera transacciones sintéticas en la colección _evaluation_test '
              'sin afectar datos reales. Útil para capturar métricas reales '
              'de latencia, tasa de éxito y conflictos para la defensa.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 14),
            Text(
              'Tamaño del lote de prueba',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: _availableSizes.map((size) {
                final selected = size == _selectedCount;
                return ChoiceChip(
                  label: Text('$size'),
                  selected: selected,
                  onSelected: _running
                      ? null
                      : (_) => setState(() => _selectedCount = size),
                  selectedColor: Colors.deepPurple,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.w600,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _running ? null : _runTest,
                    icon: _running
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.play_arrow_rounded, size: 18),
                    label: Text(_running ? 'Ejecutando...' : 'Ejecutar prueba'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Limpiar datos de prueba en Firestore',
                  onPressed: _running ? null : _cleanup,
                  icon: const Icon(Icons.cleaning_services_outlined),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white,
                    side: BorderSide(color: Colors.deepPurple.shade200),
                  ),
                ),
              ],
            ),
            if (_lastResult != null) ...[
              const SizedBox(height: 14),
              const Divider(),
              const SizedBox(height: 8),
              Text(
                'Resultado de la última ejecución',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.deepPurple.shade900,
                ),
              ),
              const SizedBox(height: 8),
              _TestResultRow(
                label: 'Transacciones generadas',
                value: '${_lastResult!.transactionCount}',
              ),
              _TestResultRow(
                label: 'Encoladas (offline)',
                value: '${_lastResult!.queued}',
              ),
              _TestResultRow(
                label: 'Aplicadas directamente (online)',
                value: '${_lastResult!.appliedDirectly}',
              ),
              _TestResultRow(
                label: 'Tiempo total de generación',
                value: '${_lastResult!.totalGenerationMillis} ms',
              ),
              _TestResultRow(
                label: 'Promedio por transacción',
                value:
                    '${_lastResult!.averageGenerationLatencyMillis.toStringAsFixed(1)} ms',
              ),
              _TestResultRow(
                label: 'Tasa de aceptación',
                value:
                    '${(_lastResult!.acceptanceRate * 100).toStringAsFixed(1)}%',
              ),
              const SizedBox(height: 6),
              Text(
                'Para latencia REAL de sincronización con servidor, '
                'activa Modo Avión antes de ejecutar la prueba, luego '
                'desactívalo y observa la tarjeta de Métricas arriba.',
                style: TextStyle(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TestResultRow extends StatelessWidget {
  final String label;
  final String value;
  const _TestResultRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Zona de peligro — Reset completo de datos de demostración
// ─────────────────────────────────────────────────────────────────────────────

class _DangerZoneCard extends StatefulWidget {
  final OfflineSyncService sync;
  const _DangerZoneCard({required this.sync});

  @override
  State<_DangerZoneCard> createState() => _DangerZoneCardState();
}

class _DangerZoneCardState extends State<_DangerZoneCard> {
  bool _expanded = false;
  bool _running = false;
  DataResetReport? _lastReport;

  Future<void> _confirmAndReset(BuildContext context) async {
    // Primera confirmación
    final firstOk = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red.shade700),
            const SizedBox(width: 8),
            const Text('Borrar todos los datos'),
          ],
        ),
        content: const Text(
          'Esta acción borrará permanentemente:\n\n'
          '• Todos los residentes\n'
          '• Todos los pagos y cargos\n'
          '• Todas las unidades habitacionales\n'
          '• Todas las ubicaciones\n'
          '• Datos compartidos con la app base (properties, repairs)\n'
          '• Cola de sincronización local\n'
          '• Conflictos registrados\n'
          '• Métricas y auditoría acumuladas\n\n'
          'Se preservarán las cuentas autorizadas y los perfiles de '
          'usuario de Firebase Auth.\n\n'
          '¿Continuar?',
          style: TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );

    if (firstOk != true || !context.mounted) return;

    // Segunda confirmación — escribir BORRAR
    final controller = TextEditingController();
    final secondOk = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text('Confirmación final'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Para confirmar el borrado total, escribe la palabra '
                'BORRAR (en mayúsculas) en el siguiente campo:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Escribe BORRAR',
                  prefixIcon: Icon(Icons.keyboard_outlined),
                ),
                onChanged: (_) => setDialogState(() {}),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
              ),
              onPressed: controller.text.trim() == 'BORRAR'
                  ? () => Navigator.pop(ctx, true)
                  : null,
              child: const Text('SÍ, BORRAR TODO'),
            ),
          ],
        ),
      ),
    );

    if (secondOk != true || !context.mounted) return;

    // Capturamos el ScaffoldMessenger ANTES del await para evitar
    // referencias inseguras a BuildContext tras async gap.
    final messenger = ScaffoldMessenger.of(context);

    setState(() {
      _running = true;
      _lastReport = null;
    });

    try {
      final report = await widget.sync.resetAllDemoData();
      if (!mounted) return;
      setState(() => _lastReport = report);
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: report.hasErrors
              ? Colors.orange.shade700
              : Colors.green.shade700,
          behavior: SnackBarBehavior.floating,
          content: Text(
            report.hasErrors
                ? 'Reset completado con ${report.errorsByCollection.length} '
                      'errores. ${report.totalDeleted} documentos borrados.'
                : 'Reset exitoso: ${report.totalDeleted} documentos borrados.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          content: Text('Error en el reset: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.red.shade200),
      ),
      color: Colors.red.shade50.withValues(alpha: 0.4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Row(
                children: [
                  Icon(
                    Icons.dangerous_outlined,
                    color: Colors.red.shade700,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Zona de peligro',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: Colors.red.shade800,
                      ),
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: Colors.red.shade700,
                  ),
                ],
              ),
            ),
            if (_expanded) ...[
              const SizedBox(height: 10),
              Text(
                'Herramientas para reiniciar el estado de la app antes de '
                'ejecutar pruebas o capturas. Las acciones aquí son '
                'IRREVERSIBLES; úsalas con cuidado.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade800),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _running ? null : () => _confirmAndReset(context),
                  icon: _running
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.delete_forever_outlined, size: 18),
                  label: Text(
                    _running
                        ? 'Borrando datos...'
                        : 'Borrar TODOS los datos de demostración',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              if (_lastReport != null) ...[
                const SizedBox(height: 14),
                const Divider(),
                const SizedBox(height: 8),
                Text(
                  'Resultado del último reset',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.red.shade900,
                  ),
                ),
                const SizedBox(height: 8),
                ..._lastReport!.deletedByCollection.entries.map(
                  (entry) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Icon(
                          entry.value > 0
                              ? Icons.check_circle_outline
                              : Icons.remove_circle_outline,
                          size: 14,
                          color: entry.value > 0
                              ? Colors.green.shade700
                              : Colors.grey.shade500,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            entry.key,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        Text(
                          '${entry.value} docs',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: entry.value > 0
                                ? Colors.green.shade800
                                : Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_lastReport!.hasErrors) ...[
                  const SizedBox(height: 8),
                  ..._lastReport!.errorsByCollection.entries.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        'Error en ${entry.key}: ${entry.value}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.red.shade700,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Total: ${_lastReport!.totalDeleted} documentos eliminados. '
                    'Cierra y reabre la app para ver el estado limpio.',
                    style: TextStyle(fontSize: 11, color: Colors.blue.shade900),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sembrador de datos profesionales de demostración
// ─────────────────────────────────────────────────────────────────────────────

class _DemoSeederCard extends StatefulWidget {
  final OfflineSyncService sync;
  const _DemoSeederCard({required this.sync});

  @override
  State<_DemoSeederCard> createState() => _DemoSeederCardState();
}

class _DemoSeederCardState extends State<_DemoSeederCard> {
  bool _expanded = false;
  bool _running = false;
  SeedReport? _lastReport;

  static const _scenarios = [
    ('Pago completo (historial)', 'A TIEMPO · PAGADO', Icons.check_circle),
    ('Abono parcial', 'INCOMPLETO · deuda parcial', Icons.pie_chart_outline),
    ('Saldo a favor', 'Anticipo del próximo mes', Icons.savings_outlined),
    ('Cargo del mes actual', 'PRÓXIMO · por cobrar', Icons.event_outlined),
    ('Atraso de 1–7 días', 'ATRASADO', Icons.schedule),
    ('Mora mayor a 7 días', 'VENCIDO', Icons.warning_amber_rounded),
  ];

  Future<void> _confirmAndSeed(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.auto_awesome, color: Colors.teal.shade700),
            const SizedBox(width: 8),
            const Expanded(child: Text('Sembrar datos de demostración')),
          ],
        ),
        content: const Text(
          'Se BORRARÁN los datos actuales y se crearán datos profesionales '
          'limpios y coherentes para la defensa:\n\n'
          '• 2 ubicaciones (Edificio Norte y Sur)\n'
          '• 8 unidades (6 ocupadas, 2 vacantes)\n'
          '• 6 residentes con UUID v4\n'
          '• Pagos que cubren los 6 estados de la tesis:\n'
          '   PAGADO, ABONO PARCIAL, SALDO A FAVOR,\n'
          '   PRÓXIMO, ATRASADO y VENCIDO\n\n'
          'El borrado + sembrado se hace en un solo paso, garantizando '
          'siempre el mismo conjunto exacto, sin duplicados ni datos viejos.\n\n'
          '¿Continuar?',
          style: TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.teal.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sembrar datos'),
          ),
        ],
      ),
    );

    if (ok != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _running = true;
      _lastReport = null;
    });

    try {
      // Paso 1: borrar TODO lo anterior para garantizar un estado limpio
      // (evita duplicados o datos viejos de siembras previas).
      await widget.sync.resetAllDemoData();
      // Paso 2: sembrar el conjunto profesional desde cero.
      final report = await DemoDataSeeder.instance.seedProfessionalDemoData();
      if (!mounted) return;
      setState(() => _lastReport = report);
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: Colors.teal.shade700,
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Datos sembrados: ${report.residents} residentes, '
            '${report.units} unidades, ${report.payments} pagos.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          content: Text('Error al sembrar: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.teal.shade200),
      ),
      color: Colors.teal.shade50.withValues(alpha: 0.4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Row(
                children: [
                  Icon(
                    Icons.auto_awesome,
                    color: Colors.teal.shade700,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Datos de demostración',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: Colors.teal.shade800,
                      ),
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: Colors.teal.shade700,
                  ),
                ],
              ),
            ),
            if (_expanded) ...[
              const SizedBox(height: 10),
              Text(
                'Borra los datos actuales y genera un conjunto realista de '
                'ubicaciones, unidades, residentes y pagos que cubre todos '
                'los escenarios del Capítulo VI. Un solo paso, siempre el '
                'mismo resultado, listo para capturas y demostración.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade800),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.teal.shade100),
                ),
                child: Column(
                  children: _scenarios.map((s) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Icon(s.$3, size: 15, color: Colors.teal.shade600),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.$1,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            s.$2,
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _running ? null : () => _confirmAndSeed(context),
                  icon: _running
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.auto_awesome, size: 18),
                  label: Text(
                    _running
                        ? 'Sembrando datos...'
                        : 'Sembrar datos profesionales',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              if (_lastReport != null) ...[
                const SizedBox(height: 14),
                const Divider(),
                const SizedBox(height: 8),
                Text(
                  'Resultado del sembrado',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.teal.shade900,
                  ),
                ),
                const SizedBox(height: 8),
                _SeedResultRow(
                  label: 'Ubicaciones',
                  value: '${_lastReport!.locations.length}',
                ),
                _SeedResultRow(
                  label: 'Unidades',
                  value: '${_lastReport!.units}',
                ),
                _SeedResultRow(
                  label: 'Residentes',
                  value: '${_lastReport!.residents}',
                ),
                _SeedResultRow(
                  label: 'Pagos en historial',
                  value: '${_lastReport!.paidPayments}',
                ),
                _SeedResultRow(
                  label: 'Pagos pendientes',
                  value: '${_lastReport!.pendingPayments}',
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Cierra y reabre la app para ver los datos en todas '
                    'las pantallas (Residentes, Pagos, Ubicaciones).',
                    style: TextStyle(fontSize: 11, color: Colors.blue.shade900),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _SeedResultRow extends StatelessWidget {
  final String label;
  final String value;
  const _SeedResultRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(
            Icons.check_circle_outline,
            size: 14,
            color: Colors.teal.shade700,
          ),
          const SizedBox(width: 6),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 12))),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.teal.shade800,
            ),
          ),
        ],
      ),
    );
  }
}

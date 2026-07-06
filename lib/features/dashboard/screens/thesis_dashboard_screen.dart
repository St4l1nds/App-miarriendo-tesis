import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/theme/app_theme.dart';
import '../../../core/services/offline_sync_service.dart';
import '../../../core/widgets/sync_icon_button.dart';
import '../../../models/payment_model.dart';
import '../../payments/providers/payments_provider.dart';
import '../../residents/providers/residents_provider.dart';
import '../../units/providers/units_provider.dart';

class ThesisDashboardScreen extends StatelessWidget {
  final VoidCallback onOpenResidents;
  final VoidCallback onOpenPayments;
  final VoidCallback onOpenUnits;
  final VoidCallback onOpenSync;
  final VoidCallback onOpenProfile;

  const ThesisDashboardScreen({
    super.key,
    required this.onOpenResidents,
    required this.onOpenPayments,
    required this.onOpenUnits,
    required this.onOpenSync,
    required this.onOpenProfile,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: const Text('Mi Arriendo Tesis'),
        actions: [
          const SyncIconButton(),
          IconButton(
            tooltip: 'Perfil del administrador',
            icon: const Icon(Icons.person_rounded),
            onPressed: onOpenProfile,
          ),
        ],
      ),
      body:
          Consumer4<
            ResidentsProvider,
            PaymentsProvider,
            UnitsProvider,
            OfflineSyncService
          >(
            builder: (context, residents, payments, units, sync, _) {
              final activeResidents = residents.activeResidents.length;
              final inactiveResidents = residents.inactiveResidents.length;
              final totalUnits = units.units.length;
              final occupiedUnits = units.occupiedUnits.length;
              final availableUnits = units.availableUnits.length;
              final paidTotal = _sumPaid(payments.paidPayments);
              final pendingDebt = _sumPending(payments.pendingPayments);
              final metrics = sync.metrics;

              return RefreshIndicator(
                onRefresh: () => sync.refreshConnectionState(force: true),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  children: [
                    _HeroPanel(
                      pendingSyncCount: sync.pendingBatchCount,
                      conflictCount: sync.conflictLog.length,
                      isOnline: sync.isOnline,
                      onOpenSync: onOpenSync,
                    ),
                    const SizedBox(height: 14),
                    _SectionTitle(
                      title: 'Control operativo',
                      actionLabel: 'Sincronizacion',
                      onAction: onOpenSync,
                    ),
                    const SizedBox(height: 10),
                    _MetricGrid(
                      items: [
                        _MetricItem(
                          title: 'Residentes activos',
                          value: '$activeResidents',
                          detail: '$inactiveResidents inactivos',
                          icon: Icons.groups_rounded,
                          color: AppTheme.primaryBlue,
                          onTap: onOpenResidents,
                        ),
                        _MetricItem(
                          title: 'Unidades',
                          value: '$totalUnits',
                          detail:
                              '$occupiedUnits ocupadas, $availableUnits libres',
                          icon: Icons.apartment_rounded,
                          color: Colors.indigo,
                          onTap: onOpenUnits,
                        ),
                        _MetricItem(
                          title: 'Pagos recibidos',
                          value: _money(paidTotal),
                          detail: '${payments.paidPayments.length} registros',
                          icon: Icons.payments_rounded,
                          color: Colors.green.shade700,
                          onTap: onOpenPayments,
                        ),
                        _MetricItem(
                          title: 'Deuda pendiente',
                          value: _money(pendingDebt),
                          detail: '${payments.pendingPayments.length} cargos',
                          icon: Icons.pending_actions_rounded,
                          color: Colors.orange.shade700,
                          onTap: onOpenPayments,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _SectionTitle(
                      title: 'Evaluación offline-first',
                      actionLabel: 'Ver cola',
                      onAction: onOpenSync,
                    ),
                    const SizedBox(height: 10),
                    _EvaluationCard(
                      sync: sync,
                      successRate: metrics.syncSuccessRatePercent,
                    ),
                    const SizedBox(height: 18),
                    _ScopeCard(
                      onOpenResidents: onOpenResidents,
                      onOpenPayments: onOpenPayments,
                      onOpenUnits: onOpenUnits,
                      onOpenSync: onOpenSync,
                    ),
                  ],
                ),
              );
            },
          ),
    );
  }

  static double _sumPaid(List<PaymentModel> payments) {
    return payments.fold<double>(
      0,
      (sum, payment) => sum + (payment.amountPaid ?? payment.amount),
    );
  }

  static double _sumPending(List<PaymentModel> payments) {
    // Usa el restante: un cargo con abonos parciales solo adeuda la diferencia.
    return payments.fold<double>(
      0,
      (sum, payment) => sum + payment.remainingAmount,
    );
  }

  static String _money(double value) => '\$${value.toStringAsFixed(2)}';
}

class _HeroPanel extends StatelessWidget {
  final int pendingSyncCount;
  final int conflictCount;
  final bool isOnline;
  final VoidCallback onOpenSync;

  const _HeroPanel({
    required this.pendingSyncCount,
    required this.conflictCount,
    required this.isOnline,
    required this.onOpenSync,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = isOnline ? Colors.green.shade700 : Colors.red.shade700;
    final statusIcon = isOnline ? Icons.wifi_rounded : Icons.wifi_off_rounded;
    final statusLabel = isOnline ? 'Operación en línea' : 'Operación offline';

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryBlue, AppTheme.secondaryViolet],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryBlue.withValues(alpha: 0.2),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet_rounded,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Modulo movil de pagos y residentes',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Enfocado en registrar pagos, controlar deudas, administrar residentes y conservar operaciones locales hasta sincronizarlas con Firebase.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.9),
                fontSize: 13,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _HeroChip(
                  icon: statusIcon,
                  label: statusLabel,
                  color: statusColor,
                ),
                _HeroChip(
                  icon: Icons.cloud_upload_outlined,
                  label: '$pendingSyncCount pendientes',
                  color: Colors.orange.shade700,
                ),
                _HeroChip(
                  icon: Icons.warning_amber_rounded,
                  label: '$conflictCount conflictos',
                  color: Colors.red.shade700,
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onOpenSync,
                icon: const Icon(Icons.manage_history_rounded, size: 18),
                label: const Text('Revisar sincronización'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppTheme.primaryBlue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _HeroChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  const _SectionTitle({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppTheme.appBarTitleColor,
              letterSpacing: 0,
            ),
          ),
        ),
        TextButton(onPressed: onAction, child: Text(actionLabel)),
      ],
    );
  }
}

class _MetricGrid extends StatelessWidget {
  final List<_MetricItem> items;

  const _MetricGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 620 ? 4 : 2;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: columns == 4 ? 1.35 : 1.18,
          ),
          itemBuilder: (_, index) => items[index],
        );
      },
    );
  }
}

class _MetricItem extends StatelessWidget {
  final String title;
  final String value;
  final String detail;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _MetricItem({
    required this.title,
    required this.value,
    required this.detail,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(icon, size: 18, color: color),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 13,
                    color: Colors.grey.shade300,
                  ),
                ],
              ),
              const Spacer(),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.appBarTitleColor,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.appBarTitleColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EvaluationCard extends StatelessWidget {
  final OfflineSyncService sync;
  final int successRate;

  const _EvaluationCard({required this.sync, required this.successRate});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _EvaluationRow(
              icon: Icons.timer_outlined,
              title: 'Latencia de sincronización',
              value: sync.isProcessingQueue
                  ? '${sync.syncProgressPercent}%'
                  : sync.hasPendingBatches
                  ? 'Pendiente'
                  : 'Sin cola',
              color: AppTheme.primaryBlue,
            ),
            const Divider(height: 22),
            _EvaluationRow(
              icon: Icons.fact_check_outlined,
              title: 'Consistencia local/nube',
              value: sync.hasConflicts ? 'Revisar' : 'Estable',
              color: sync.hasConflicts ? Colors.red : Colors.green,
            ),
            const Divider(height: 22),
            _EvaluationRow(
              icon: Icons.rule_folder_outlined,
              title: 'Tasa de conflictos',
              value: '${sync.conflictLog.length}',
              color: sync.hasConflicts ? Colors.red : Colors.green,
            ),
            const Divider(height: 22),
            _EvaluationRow(
              icon: Icons.cloud_done_outlined,
              title: 'Tasa de sincronización exitosa',
              value: '$successRate%',
              color: Colors.teal,
            ),
          ],
        ),
      ),
    );
  }
}

class _EvaluationRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final Color color;

  const _EvaluationRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.appBarTitleColor,
            ),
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

class _ScopeCard extends StatelessWidget {
  final VoidCallback onOpenResidents;
  final VoidCallback onOpenPayments;
  final VoidCallback onOpenUnits;
  final VoidCallback onOpenSync;

  const _ScopeCard({
    required this.onOpenResidents,
    required this.onOpenPayments,
    required this.onOpenUnits,
    required this.onOpenSync,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Alcance del plan de titulacion',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppTheme.appBarTitleColor,
              ),
            ),
            const SizedBox(height: 12),
            _ScopeTile(
              icon: Icons.people_alt_outlined,
              title: 'Residentes',
              text: 'Datos del inquilino, historial de ocupacion y deposito.',
              onTap: onOpenResidents,
            ),
            _ScopeTile(
              icon: Icons.apartment_outlined,
              title: 'Ubicaciones y unidades',
              text: 'Edificios y departamentos agrupados por ubicación.',
              onTap: onOpenUnits,
            ),
            _ScopeTile(
              icon: Icons.receipt_long_outlined,
              title: 'Pagos transaccionales',
              text: 'Pagos, abonos parciales, deudas y saldos a favor.',
              onTap: onOpenPayments,
            ),
            _ScopeTile(
              icon: Icons.cloud_sync_outlined,
              title: 'Offline-first',
              text: 'Cola local, sincronización y revisión de conflictos.',
              onTap: onOpenSync,
            ),
          ],
        ),
      ),
    );
  }
}

class _ScopeTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final VoidCallback onTap;

  const _ScopeTile({
    required this.icon,
    required this.title,
    required this.text,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: AppTheme.primaryBlue),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: AppTheme.appBarTitleColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    text,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

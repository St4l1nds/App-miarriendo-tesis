import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../config/theme/app_theme.dart';
import '../../../core/enums/payment_status.dart';
import '../../../core/services/offline_sync_service.dart';
import '../../../core/widgets/sync_icon_button.dart';
import '../../../models/payment_model.dart';
import '../../../models/resident_model.dart';
import '../../residents/providers/residents_provider.dart';
import '../providers/payments_provider.dart';
import '../widgets/add_charge_modal.dart';
import '../widgets/add_payment_modal.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Screen wrapper
// ─────────────────────────────────────────────────────────────────────────────

class PaymentsScreen extends StatelessWidget {
  const PaymentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => PaymentsProvider(),
      child: const PaymentsView(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Main view — dos pestañas: Pendientes | Historial
// ─────────────────────────────────────────────────────────────────────────────

class PaymentsView extends StatefulWidget {
  const PaymentsView({super.key});

  @override
  State<PaymentsView> createState() => _PaymentsViewState();
}

class _PaymentsViewState extends State<PaymentsView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ─── Sorting ──────────────────────────────────────────────────────────────

  List<PaymentModel> _sortPending(List<PaymentModel> list) {
    final copy = List<PaymentModel>.from(list);
    copy.sort((a, b) {
      final pa = _pendingPriority(a.paymentTimingStatus);
      final pb = _pendingPriority(b.paymentTimingStatus);
      if (pa != pb) return pa.compareTo(pb);
      return a.dueDate.compareTo(b.dueDate);
    });
    return copy;
  }

  int _pendingPriority(PaymentTimingStatus s) => switch (s) {
    PaymentTimingStatus.overdue => 0,
    PaymentTimingStatus.late => 1,
    PaymentTimingStatus.pending => 2,
    _ => 3,
  };

  List<PaymentModel> _sortPaid(List<PaymentModel> list) {
    final copy = List<PaymentModel>.from(list);
    copy.sort((a, b) {
      final da = a.paidDate ?? a.dueDate;
      final db = b.paidDate ?? b.dueDate;
      return db.compareTo(da);
    });
    return copy;
  }

  // ─── Acciones ─────────────────────────────────────────────────────────────

  void _openPayForCharge(BuildContext context, PaymentModel charge) {
    final resident = context
        .read<ResidentsProvider>()
        .residents
        .where((r) => r.id == charge.residentId)
        .firstOrNull;

    AddPaymentModal.show(
      context,
      resident: resident,
      prefilledAmount: charge.amount,
      prefilledDueDate: charge.dueDate,
      chargeToClose: charge, // actualiza el doc existente, no crea uno nuevo
    );
  }

  void _confirmDelete(BuildContext context, PaymentModel payment) {
    final paymentsProvider = context.read<PaymentsProvider>();
    final residentsProvider = context.read<ResidentsProvider>();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Eliminar registro'),
        content: Text(
          '¿Eliminar el registro de \$${payment.amount.toStringAsFixed(2)} '
          'de ${payment.residentName}?\n\n'
          'El saldo del residente se ajustará automáticamente.',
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
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                final resident =
                    residentsProvider.residents
                        .where((r) => r.id == payment.residentId)
                        .firstOrNull ??
                    ResidentModel(
                      id: payment.residentId,
                      name: payment.residentName,
                      phone: '',
                      idNumber: '',
                      accountBalance: 0,
                      isActive: true,
                      createdAt: DateTime.now(),
                    );
                await paymentsProvider.deletePayment(payment, resident);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Registro eliminado'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(e.toString()),
                      backgroundColor: Colors.red,
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: const Text('Pagos'),
        actions: const [SyncIconButton()],
      ),
      body: Consumer<PaymentsProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (provider.error != null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 12),
                    Text(provider.error!, textAlign: TextAlign.center),
                  ],
                ),
              ),
            );
          }

          // Para pendientes: solo residentes activos con unidad asignada.
          // Para historial: todos los residentes conocidos (activos e inactivos)
          // para no perder el historial de residentes que ya desocuparon.
          final residentsProvider = context.read<ResidentsProvider>();

          final activeResidentIds = residentsProvider.activeResidents
              .where((r) => r.currentPropertyId?.isNotEmpty == true)
              .map((r) => r.id)
              .toSet();

          final allKnownResidentIds = residentsProvider.residents
              .map((r) => r.id)
              .toSet();

          final pending = _sortPending(
            provider.pendingPayments
                .where(
                  (p) =>
                      p.residentId.isNotEmpty &&
                      activeResidentIds.contains(p.residentId),
                )
                .toList(),
          );
          final paid = _sortPaid(
            provider.paidPayments
                .where(
                  (p) =>
                      p.residentId.isNotEmpty &&
                      allKnownResidentIds.contains(p.residentId),
                )
                .toList(),
          );
          final pendingCount = pending.length;

          return Column(
            children: [
              // ── Selector de pestaña tipo píldora ─────────────────────
              _PillTabBar(
                controller: _tabController,
                pendingCount: pendingCount,
                paidCount: paid.length,
              ),
              // ── Contenido ────────────────────────────────────────────
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _PendingTab(
                      payments: pending,
                      allPayments: provider.payments,
                      onPay: (p) => _openPayForCharge(context, p),
                      onDelete: (p) => _confirmDelete(context, p),
                      onNewCharge: () => AddChargeModal.show(context),
                    ),
                    _HistorialTab(
                      payments: paid,
                      onDelete: (p) => _confirmDelete(context, p),
                      onNewPayment: () => AddPaymentModal.show(context),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: _PaymentsFab(
        onNewPayment: () => AddPaymentModal.show(context),
        onNewCharge: () => AddChargeModal.show(context),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Selector tipo píldora  (muy visible, fácil de leer)
// ─────────────────────────────────────────────────────────────────────────────

class _PillTabBar extends StatelessWidget {
  final TabController controller;
  final int pendingCount;
  final int paidCount;

  const _PillTabBar({
    required this.controller,
    required this.pendingCount,
    required this.paidCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(14),
        ),
        child: TabBar(
          controller: controller,
          indicator: BoxDecoration(
            color: AppTheme.primaryBlue,
            borderRadius: BorderRadius.circular(11),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryBlue.withValues(alpha: 0.30),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: Colors.transparent,
          indicatorPadding: const EdgeInsets.all(3),
          labelColor: Colors.white,
          unselectedLabelColor: const Color(0xFF64748B),
          labelStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0,
          ),
          unselectedLabelStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
          splashFactory: NoSplash.splashFactory,
          overlayColor: WidgetStateProperty.all(Colors.transparent),
          tabs: [
            // ── Pendientes ────────────────────────────────────────────
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.pending_actions_rounded, size: 16),
                  const SizedBox(width: 6),
                  const Text('Pendientes'),
                  if (pendingCount > 0) ...[
                    const SizedBox(width: 6),
                    _TabBadge(
                      count: pendingCount,
                      activeColor: Colors.red.shade500,
                    ),
                  ],
                ],
              ),
            ),
            // ── Historial ────────────────────────────────────────────
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.history_rounded, size: 16),
                  const SizedBox(width: 6),
                  const Text('Historial'),
                  if (paidCount > 0) ...[
                    const SizedBox(width: 6),
                    _TabBadge(
                      count: paidCount,
                      activeColor: Colors.green.shade600,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabBadge extends StatelessWidget {
  final int count;
  final Color activeColor;

  const _TabBadge({required this.count, required this.activeColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: activeColor.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: activeColor,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tab 0 — Pendientes
// ─────────────────────────────────────────────────────────────────────────────

class _PendingTab extends StatelessWidget {
  final List<PaymentModel> payments;
  final List<PaymentModel> allPayments;
  final ValueChanged<PaymentModel> onPay;
  final ValueChanged<PaymentModel> onDelete;
  final VoidCallback onNewCharge;

  const _PendingTab({
    required this.payments,
    required this.allPayments,
    required this.onPay,
    required this.onDelete,
    required this.onNewCharge,
  });

  @override
  Widget build(BuildContext context) {
    if (payments.isEmpty) {
      return _EmptyPending(onNewCharge: onNewCharge);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
      children: [
        // Resumen
        _PendingSummary(pending: payments),
        const SizedBox(height: 16),
        // Cabecera de sección
        _SectionHeader(
          icon: Icons.pending_actions_rounded,
          label: 'Pendientes de cobro',
          count: payments.length,
          total: payments.fold(0.0, (s, p) => s + p.remainingAmount),
          accentColor: const Color(0xFFD32F2F),
        ),
        const SizedBox(height: 10),
        // Tarjetas
        ...payments.map(
          (p) => _PendingCard(
            payment: p,
            onPay: () => onPay(p),
            onDelete: () => onDelete(p),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tab 1 — Historial
// ─────────────────────────────────────────────────────────────────────────────

class _HistorialTab extends StatelessWidget {
  final List<PaymentModel> payments;
  final ValueChanged<PaymentModel> onDelete;
  final VoidCallback onNewPayment;

  const _HistorialTab({
    required this.payments,
    required this.onDelete,
    required this.onNewPayment,
  });

  @override
  Widget build(BuildContext context) {
    if (payments.isEmpty) {
      return _EmptyHistorial(onNewPayment: onNewPayment);
    }

    // Agrupar por mes
    final grouped = <String, List<PaymentModel>>{};
    final monthFmt = DateFormat('MMMM yyyy', 'es');
    for (final p in payments) {
      final key = monthFmt.format(p.paidDate ?? p.dueDate);
      grouped.putIfAbsent(key, () => []).add(p);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
      children: [
        // Resumen del historial
        _HistorialSummary(payments: payments),
        const SizedBox(height: 16),
        for (final entry in grouped.entries) ...[
          _MonthHeader(
            month: entry.key,
            count: entry.value.length,
            total: entry.value.fold(
              0.0,
              (s, p) => s + (p.amountPaid ?? p.amount),
            ),
          ),
          const SizedBox(height: 8),
          ...entry.value.map(
            (p) => _PaidCard(payment: p, onDelete: () => onDelete(p)),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Pending Summary (3 stat cards)
// ─────────────────────────────────────────────────────────────────────────────

class _PendingSummary extends StatelessWidget {
  final List<PaymentModel> pending;

  const _PendingSummary({required this.pending});

  @override
  Widget build(BuildContext context) {
    final overdue = pending
        .where((p) => p.paymentTimingStatus == PaymentTimingStatus.overdue)
        .toList();
    final late = pending
        .where((p) => p.paymentTimingStatus == PaymentTimingStatus.late)
        .toList();
    final totalPending = pending.fold(0.0, (s, p) => s + p.remainingAmount);

    return Row(
      children: [
        Expanded(
          child: _StatCard(
            icon: Icons.timer_off_rounded,
            label: 'Vencidos',
            value: '${overdue.length}',
            sub: overdue.isEmpty
                ? 'Al día'
                : '\$${overdue.fold(0.0, (s, p) => s + p.remainingAmount).toStringAsFixed(0)}',
            color: overdue.isEmpty
                ? const Color(0xFF00C853)
                : const Color(0xFFD32F2F),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.schedule_rounded,
            label: 'Atrasados',
            value: '${late.length}',
            sub: late.isEmpty
                ? 'Sin atrasos'
                : '\$${late.fold(0.0, (s, p) => s + p.remainingAmount).toStringAsFixed(0)}',
            color: late.isEmpty
                ? const Color(0xFF00C853)
                : const Color(0xFFF57C00),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.pending_actions_rounded,
            label: 'Por cobrar',
            value: '${pending.length}',
            sub: '\$${totalPending.toStringAsFixed(0)}',
            color: const Color(0xFF2962FF),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Historial Summary
// ─────────────────────────────────────────────────────────────────────────────

class _HistorialSummary extends StatelessWidget {
  final List<PaymentModel> payments;

  const _HistorialSummary({required this.payments});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final thisMonth = payments
        .where(
          (p) =>
              p.paidDate != null &&
              p.paidDate!.year == now.year &&
              p.paidDate!.month == now.month,
        )
        .toList();
    final totalMes = thisMonth.fold(
      0.0,
      (s, p) => s + (p.amountPaid ?? p.amount),
    );
    final totalAll = payments.fold(
      0.0,
      (s, p) => s + (p.amountPaid ?? p.amount),
    );
    final partials = payments
        .where((p) => p.paymentAmountStatus == PaymentAmountStatus.incomplete)
        .length;

    return Row(
      children: [
        Expanded(
          child: _StatCard(
            icon: Icons.payments_rounded,
            label: 'Mes actual',
            value: '\$${totalMes.toStringAsFixed(0)}',
            sub: '${thisMonth.length} pago${thisMonth.length == 1 ? '' : 's'}',
            color: const Color(0xFF00897B),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.account_balance_wallet_rounded,
            label: 'Total recaudado',
            value: '\$${totalAll.toStringAsFixed(0)}',
            sub:
                '${payments.length} registro${payments.length == 1 ? '' : 's'}',
            color: AppTheme.primaryBlue,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.pie_chart_outline,
            label: 'Parciales',
            value: '$partials',
            sub: partials == 0
                ? 'Sin abonos'
                : 'Abono${partials == 1 ? '' : 's'}',
            color: partials == 0
                ? const Color(0xFF00C853)
                : Colors.orange.shade700,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Stat Card
// ─────────────────────────────────────────────────────────────────────────────

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color color;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 13, 12, 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: color, width: 3)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.10),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 7),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Color(0xFF64748B),
            ),
          ),
          Text(
            sub,
            style: TextStyle(fontSize: 10, color: Colors.grey.shade400),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Section Header
// ─────────────────────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final double total;
  final Color accentColor;

  const _SectionHeader({
    required this.icon,
    required this.label,
    required this.count,
    required this.total,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.00');
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: accentColor),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1E293B),
                ),
              ),
              Text(
                '$count registro${count == 1 ? '' : 's'}  ·  \$${fmt.format(total)}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '$count',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: accentColor,
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Month Header (para el historial agrupado)
// ─────────────────────────────────────────────────────────────────────────────

class _MonthHeader extends StatelessWidget {
  final String month;
  final int count;
  final double total;

  const _MonthHeader({
    required this.month,
    required this.count,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _capitalize(month),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1E293B),
                  ),
                ),
                Text(
                  '$count pago${count == 1 ? '' : 's'}  ·  \$${total.toStringAsFixed(2)}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                ),
              ],
            ),
          ),
          Container(width: 40, height: 1, color: Colors.grey.shade200),
        ],
      ),
    );
  }

  String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

// ─────────────────────────────────────────────────────────────────────────────
// Pending Payment Card  (con botón "Registrar pago")
// ─────────────────────────────────────────────────────────────────────────────

class _PendingCard extends StatelessWidget {
  final PaymentModel payment;
  final VoidCallback onPay;
  final VoidCallback onDelete;

  const _PendingCard({
    required this.payment,
    required this.onPay,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy');
    final timing = payment.paymentTimingStatus;
    final accent = _accentFor(timing);
    // Suscripción al servicio para que el chip se redibuje cuando
    // cambie el estado de la cola o de los conflictos.
    context.watch<OfflineSyncService>();
    // Estado de sincronización derivado del propio modelo (atributo
    // syncStatus definido en la tesis, Cap. 4.2.2).
    final syncStatus = payment.syncStatus;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(
      payment.dueDate.year,
      payment.dueDate.month,
      payment.dueDate.day,
    );
    final diffDays = today.difference(due).inDays;

    final String daysLabel;
    if (diffDays > 0) {
      daysLabel = '$diffDays día${diffDays == 1 ? '' : 's'} de retraso';
    } else if (diffDays == 0) {
      daysLabel = 'Vence hoy';
    } else {
      final d = -diffDays;
      daysLabel = 'Vence en $d día${d == 1 ? '' : 's'}';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border(left: BorderSide(color: accent, width: 4)),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.09),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Fila superior: icono | nombre + unidad | monto
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(timing.icon, size: 22, color: accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        payment.residentName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      if (payment.unitName.isNotEmpty)
                        Text(
                          payment.unitName,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade500,
                          ),
                        ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '\$${payment.remainingAmount.toStringAsFixed(2)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 20,
                        color: accent,
                      ),
                    ),
                    if (payment.hasPartialPayments)
                      Text(
                        'de \$${payment.amount.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade500,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Chips de estado
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _StatusChip(label: timing.label, color: accent),
                if (payment.hasPartialPayments)
                  _StatusChip(
                    label:
                        'Abonado \$${payment.totalAbonado.toStringAsFixed(2)} · falta \$${payment.remainingAmount.toStringAsFixed(2)}',
                    color: Colors.orange.shade700,
                    icon: Icons.pie_chart_outline,
                  ),
                _StatusChip(
                  label: fmt.format(payment.dueDate),
                  color: const Color(0xFF64748B),
                  icon: Icons.calendar_today_outlined,
                ),
                _StatusChip(
                  label: daysLabel,
                  color: diffDays > 0 ? accent : const Color(0xFF64748B),
                ),
                if (syncStatus != PaymentSyncStatus.synced)
                  _StatusChip(
                    label: syncStatus.label,
                    color: syncStatus.color,
                    icon: syncStatus.icon,
                  ),
              ],
            ),

            if (payment.description?.isNotEmpty == true) ...[
              const SizedBox(height: 6),
              Text(
                payment.description!,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade400,
                  fontStyle: FontStyle.italic,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],

            const SizedBox(height: 12),

            // Botones de acción
            Row(
              children: [
                InkWell(
                  onTap: onDelete,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red.shade100),
                    ),
                    child: Icon(
                      Icons.delete_outline,
                      size: 17,
                      color: Colors.red.shade400,
                    ),
                  ),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: onPay,
                  icon: const Icon(Icons.payments_rounded, size: 17),
                  label: const Text(
                    'Registrar pago',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _accentFor(PaymentTimingStatus s) => switch (s) {
    PaymentTimingStatus.overdue => const Color(0xFFD32F2F),
    PaymentTimingStatus.late => const Color(0xFFF57C00),
    PaymentTimingStatus.pending => const Color(0xFF2962FF),
    _ => const Color(0xFF546E7A),
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// Paid Payment Card
// ─────────────────────────────────────────────────────────────────────────────

class _PaidCard extends StatelessWidget {
  final PaymentModel payment;
  final VoidCallback onDelete;

  const _PaidCard({required this.payment, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy');
    final timing = payment.paymentTimingStatus;
    final amountSt = payment.paymentAmountStatus;
    // Suscripción para que el chip de sync se redibuje al cambiar estado.
    context.watch<OfflineSyncService>();
    final syncStatus = payment.syncStatus;

    final effective = payment.amountPaid ?? payment.amount;
    final isPartial = amountSt == PaymentAmountStatus.incomplete;
    final isAdvance = amountSt == PaymentAmountStatus.advance;

    final amountColor = isPartial
        ? Colors.orange.shade700
        : isAdvance
        ? Colors.teal
        : Colors.green.shade700;

    final statusIcon = isPartial
        ? Icons.pie_chart_outline
        : isAdvance
        ? Icons.savings_outlined
        : Icons.check_circle_outline;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade100),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: amountColor.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(statusIcon, size: 20, color: amountColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    payment.residentName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  if (payment.unitName.isNotEmpty)
                    Text(
                      payment.unitName,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade400,
                      ),
                    ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      if (timing != PaymentTimingStatus.onTime)
                        _StatusChip(label: timing.label, color: timing.color),
                      if (amountSt != PaymentAmountStatus.none &&
                          amountSt != PaymentAmountStatus.complete)
                        _StatusChip(
                          label: amountSt.label,
                          color: amountSt.color,
                        ),
                      if (payment.paymentMethod?.isNotEmpty == true)
                        _StatusChip(
                          label: payment.paymentMethod!,
                          color: const Color(0xFF546E7A),
                          icon: Icons.credit_card_outlined,
                        ),
                      if (syncStatus != PaymentSyncStatus.synced)
                        _StatusChip(
                          label: syncStatus.label,
                          color: syncStatus.color,
                          icon: syncStatus.icon,
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 12,
                        color: Colors.green.shade600,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        payment.paidDate != null
                            ? 'Pagado: ${fmt.format(payment.paidDate!)}'
                            : 'Vence: ${fmt.format(payment.dueDate)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade400,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '\$${effective.toStringAsFixed(2)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: amountColor,
                  ),
                ),
                if (isPartial && payment.amount != effective)
                  Text(
                    'de \$${payment.amount.toStringAsFixed(2)}',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade400),
                  ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: onDelete,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(
                      Icons.delete_outline,
                      size: 15,
                      color: Colors.red.shade300,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Status Chip
// ─────────────────────────────────────────────────────────────────────────────

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const _StatusChip({required this.label, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty States
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyPending extends StatelessWidget {
  final VoidCallback onNewCharge;

  const _EmptyPending({required this.onNewCharge});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              size: 72,
              color: Colors.green.shade300,
            ),
            const SizedBox(height: 16),
            Text(
              'Sin pagos pendientes',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Todos los cobros están al día.\nPuedes crear un nuevo cargo para un residente.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade400),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: onNewCharge,
              icon: const Icon(Icons.assignment_add, size: 18),
              label: const Text('Nuevo cargo'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyHistorial extends StatelessWidget {
  final VoidCallback onNewPayment;

  const _EmptyHistorial({required this.onNewPayment});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 72,
              color: Colors.grey.shade300,
            ),
            const SizedBox(height: 16),
            Text(
              'Sin historial de pagos',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Los pagos registrados aparecerán aquí\nagrupados por mes.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade400),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: onNewPayment,
              icon: const Icon(Icons.payments_rounded, size: 18),
              label: const Text('Registrar pago'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Expandable FAB
// ─────────────────────────────────────────────────────────────────────────────

class _PaymentsFab extends StatelessWidget {
  final VoidCallback onNewPayment;
  final VoidCallback onNewCharge;

  const _PaymentsFab({required this.onNewPayment, required this.onNewCharge});

  void _showActions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        void closeAndRun(VoidCallback action) {
          Navigator.of(sheetContext).pop();
          WidgetsBinding.instance.addPostFrameCallback((_) => action());
        }

        return _PaymentQuickActionsSheet(
          onNewCharge: () => closeAndRun(onNewCharge),
          onNewPayment: () => closeAndRun(onNewPayment),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      heroTag: null,
      tooltip: 'Crear movimiento',
      onPressed: () => _showActions(context),
      backgroundColor: AppTheme.primaryBlue,
      child: const Icon(Icons.add, color: Colors.white),
    );
  }
}

class _PaymentQuickActionsSheet extends StatelessWidget {
  final VoidCallback onNewCharge;
  final VoidCallback onNewPayment;

  const _PaymentQuickActionsSheet({
    required this.onNewCharge,
    required this.onNewPayment,
  });

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.paddingOf(context).bottom;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomPadding),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Crear movimiento',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Elige si vas a generar una deuda o registrar dinero recibido.',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 16),
          _PaymentActionTile(
            icon: Icons.assignment_add,
            title: 'Nuevo cargo',
            subtitle: 'Crea una deuda por cobrar para un residente.',
            color: Colors.orange.shade700,
            onTap: onNewCharge,
          ),
          const SizedBox(height: 10),
          _PaymentActionTile(
            icon: Icons.payments_rounded,
            title: 'Nuevo pago',
            subtitle: 'Registra un pago recibido sin partir de un cargo.',
            color: AppTheme.primaryBlue,
            onTap: onNewPayment,
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _PaymentActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../config/theme/app_theme.dart';
import '../../../core/enums/payment_status.dart';
import '../../../models/resident_model.dart';
import '../../../models/unit_model.dart';
import '../../payments/providers/payments_provider.dart';
import '../../units/providers/units_provider.dart';
import '../providers/residents_provider.dart';
import 'add_edit_resident_screen.dart';

class ResidentDetailScreen extends StatelessWidget {
  final String residentId;

  const ResidentDetailScreen({super.key, required this.residentId});

  @override
  Widget build(BuildContext context) {
    return Consumer<ResidentsProvider>(
      builder: (context, provider, _) {
        final resident = provider.residents
            .where((r) => r.id == residentId)
            .firstOrNull;

        if (resident == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Residente')),
            body: const Center(child: Text('Residente no encontrado')),
          );
        }

        return _ResidentDetailView(resident: resident);
      },
    );
  }
}

class _ResidentDetailView extends StatelessWidget {
  final ResidentModel resident;

  const _ResidentDetailView({required this.resident});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: Text(resident.name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Editar',
            onPressed: () => _editResident(context),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => _handleMenu(context, v),
            itemBuilder: (_) => [
              if (resident.currentPropertyId == null ||
                  resident.currentPropertyId!.isEmpty)
                const PopupMenuItem(
                  value: 'assign_unit',
                  child: Row(
                    children: [
                      Icon(Icons.apartment_outlined, size: 18),
                      SizedBox(width: 8),
                      Text('Asignar unidad'),
                    ],
                  ),
                )
              else
                const PopupMenuItem(
                  value: 'unassign_unit',
                  child: Row(
                    children: [
                      Icon(Icons.remove_circle_outline, size: 18),
                      SizedBox(width: 8),
                      Text('Desasignar unidad'),
                    ],
                  ),
                ),
              PopupMenuItem(
                value: resident.isActive ? 'deactivate' : 'reactivate',
                child: Row(
                  children: [
                    Icon(
                      resident.isActive
                          ? Icons.person_off_outlined
                          : Icons.person_add_outlined,
                      size: 18,
                      color: resident.isActive ? Colors.red : Colors.green,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      resident.isActive ? 'Dar de baja' : 'Reactivar',
                      style: TextStyle(
                        color: resident.isActive ? Colors.red : Colors.green,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _HeaderCard(resident: resident),
          const SizedBox(height: 12),
          _FinancialCard(resident: resident),
          const SizedBox(height: 12),
          _DepositCard(
            resident: resident,
            onAddPayment: () => _addDepositPayment(context),
          ),
          const SizedBox(height: 12),
          _PaymentHistoryCard(residentId: resident.id),
          if (resident.stayHistory.isNotEmpty) ...[
            const SizedBox(height: 12),
            _StayHistoryCard(history: resident.stayHistory),
          ],
          if (resident.notes.isNotEmpty) ...[
            const SizedBox(height: 12),
            _NotesCard(notes: resident.notes),
          ],
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  void _editResident(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: context.read<ResidentsProvider>(),
          child: AddEditResidentScreen(resident: resident),
        ),
      ),
    );
  }

  void _handleMenu(BuildContext context, String action) {
    switch (action) {
      case 'assign_unit':
        _showAssignUnitDialog(context);
      case 'unassign_unit':
        _unassignUnit(context);
      case 'deactivate':
        _confirmDeactivate(context);
      case 'reactivate':
        _reactivate(context);
    }
  }

  void _showAssignUnitDialog(BuildContext context) {
    final provider = context.read<ResidentsProvider>();
    UnitsProvider? unitsProvider;
    try {
      unitsProvider = context.read<UnitsProvider>();
    } catch (_) {}

    if (unitsProvider == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sin acceso al catálogo de unidades. Regresa al menú principal.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    showDialog<void>(
      context: context,
      builder: (dialogContext) => _AssignUnitDialog(
        units: unitsProvider!.availableUnits,
        onAssign: (unit) async {
          try {
            await provider.assignUnit(resident, unit);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Unidad "${unit.name}" asignada'),
                  backgroundColor: Colors.green,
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
      ),
    );
  }

  void _unassignUnit(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Desasignar unidad'),
        content: Text(
          '¿Desasignar a ${resident.name} de "${resident.currentPropertyName}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await context.read<ResidentsProvider>().unassignUnit(resident);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Unidad desasignada'),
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
            child: const Text('Desasignar'),
          ),
        ],
      ),
    );
  }

  void _confirmDeactivate(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Dar de baja'),
        content: Text(
          '¿Dar de baja a ${resident.name}? El historial se conservará.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(dialogContext);
              try {
                await context.read<ResidentsProvider>().deactivateResident(
                  resident,
                );
                // Cierra el detalle SOLO si esta ruta sigue en primer plano.
                // Si el usuario ya presionó "atrás" durante la operación,
                // volver a hacer pop sacaría la pantalla principal y dejaría
                // el navegador vacío (pantalla negra).
                if (context.mounted &&
                    (ModalRoute.of(context)?.isCurrent ?? false)) {
                  Navigator.pop(context);
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(e.toString()),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            child: const Text('Dar de baja'),
          ),
        ],
      ),
    );
  }

  void _reactivate(BuildContext context) async {
    try {
      await context.read<ResidentsProvider>().reactivateResident(resident);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Residente reactivado'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _addDepositPayment(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => _DepositPaymentDialog(
        resident: resident,
        onSave: (amount, date) async {
          try {
            await context.read<ResidentsProvider>().addDepositPayment(
              resident,
              DepositPayment(amount: amount, date: date),
            );
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Pago de garantía registrado'),
                  backgroundColor: Colors.green,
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
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Header
// ────────────────────────────────────────────────────────────────────────────

class _HeaderCard extends StatelessWidget {
  final ResidentModel resident;

  const _HeaderCard({required this.resident});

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
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: resident.isActive
                    ? AppTheme.primaryBlue.withValues(alpha: 0.12)
                    : Colors.grey.shade200,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Center(
                child: Text(
                  resident.name.trim().isNotEmpty
                      ? resident.name
                            .trim()
                            .split(' ')
                            .take(2)
                            .map((w) => w[0].toUpperCase())
                            .join()
                      : '?',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 24,
                    color: resident.isActive
                        ? AppTheme.primaryBlue
                        : Colors.grey.shade500,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              resident.name,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
              textAlign: TextAlign.center,
            ),
            if (!resident.isActive) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Inactivo',
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                ),
              ),
            ],
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 12),
            _InfoRow(
              icon: Icons.phone_outlined,
              label: 'Teléfono',
              value: resident.phone,
            ),
            const SizedBox(height: 10),
            _InfoRow(
              icon: Icons.badge_outlined,
              label: 'Cédula/ID',
              value: resident.idNumber,
            ),
            if (resident.email.isNotEmpty) ...[
              const SizedBox(height: 10),
              _InfoRow(
                icon: Icons.email_outlined,
                label: 'Correo',
                value: resident.email,
              ),
            ],
            if (resident.currentLocationName?.isNotEmpty == true) ...[
              const SizedBox(height: 10),
              _InfoRow(
                icon: Icons.location_city_outlined,
                label: 'Ubicación',
                value: resident.currentLocationName!,
                valueColor: AppTheme.primaryBlue,
              ),
            ],
            if (resident.currentPropertyName?.isNotEmpty == true) ...[
              const SizedBox(height: 10),
              _InfoRow(
                icon: Icons.door_front_door_outlined,
                label: 'Unidad',
                value: resident.currentPropertyName!,
                valueColor: AppTheme.primaryBlue,
              ),
            ] else ...[
              const SizedBox(height: 10),
              _InfoRow(
                icon: Icons.door_front_door_outlined,
                label: 'Unidad',
                value: 'Sin asignar',
                valueColor: Colors.grey.shade400,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.grey.shade500),
        const SizedBox(width: 10),
        Text(
          '$label: ',
          style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: valueColor ?? Colors.black87,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Financial state
// ────────────────────────────────────────────────────────────────────────────

class _FinancialCard extends StatelessWidget {
  final ResidentModel resident;

  const _FinancialCard({required this.resident});

  @override
  Widget build(BuildContext context) {
    final balance = resident.accountBalance;
    final hasDebt = balance < 0;
    final isZero = balance == 0;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: hasDebt ? Colors.red.shade100 : Colors.grey.shade200,
        ),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Estado financiero',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isZero
                        ? Colors.grey.shade100
                        : hasDebt
                        ? Colors.red.shade50
                        : Colors.green.shade50,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    isZero
                        ? Icons.account_balance_wallet_outlined
                        : hasDebt
                        ? Icons.warning_amber_outlined
                        : Icons.check_circle_outline,
                    color: isZero
                        ? Colors.grey.shade500
                        : hasDebt
                        ? Colors.red.shade600
                        : Colors.green.shade600,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isZero
                          ? 'Al día'
                          : hasDebt
                          ? 'Deuda pendiente'
                          : 'Saldo a favor',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    Text(
                      isZero
                          ? '\$0.00'
                          : '\$${balance.abs().toStringAsFixed(2)}',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: isZero
                            ? Colors.grey.shade600
                            : hasDebt
                            ? Colors.red.shade600
                            : Colors.green.shade700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Security deposit
// ────────────────────────────────────────────────────────────────────────────

class _DepositCard extends StatelessWidget {
  final ResidentModel resident;
  final VoidCallback onAddPayment;

  const _DepositCard({required this.resident, required this.onAddPayment});

  @override
  Widget build(BuildContext context) {
    final total = resident.securityDepositTotal;
    final paid = resident.securityDepositPaid;
    final progress = total > 0 ? (paid / total).clamp(0.0, 1.0) : 0.0;
    final remaining = total - paid;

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
                  'Depósito de garantía',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppTheme.primaryBlue,
                  ),
                ),
                const Spacer(),
                if (total > 0 && remaining > 0)
                  TextButton.icon(
                    onPressed: onAddPayment,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Registrar pago'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.primaryBlue,
                      padding: EdgeInsets.zero,
                    ),
                  ),
              ],
            ),
            if (total <= 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Sin depósito de garantía configurado.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade500,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              )
            else ...[
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _DepositStat(
                    label: 'Total',
                    value: '\$${total.toStringAsFixed(2)}',
                    color: Colors.grey.shade700,
                  ),
                  _DepositStat(
                    label: 'Pagado',
                    value: '\$${paid.toStringAsFixed(2)}',
                    color: Colors.green.shade700,
                  ),
                  _DepositStat(
                    label: 'Pendiente',
                    value: '\$${remaining.toStringAsFixed(2)}',
                    color: remaining > 0
                        ? Colors.orange.shade700
                        : Colors.grey.shade500,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  backgroundColor: Colors.grey.shade200,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    progress >= 1.0 ? Colors.green : AppTheme.primaryBlue,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${(progress * 100).toStringAsFixed(0)}% completado',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
              ),
              if (resident.securityDepositPayments.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Divider(),
                const SizedBox(height: 8),
                Text(
                  'Pagos realizados',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade700,
                  ),
                ),
                const SizedBox(height: 8),
                ...resident.securityDepositPayments.map(
                  (p) => _DepositPaymentRow(payment: p),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _DepositStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _DepositStat({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _DepositPaymentRow extends StatelessWidget {
  final DepositPayment payment;

  const _DepositPaymentRow({required this.payment});

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            Icons.check_circle_outline,
            size: 15,
            color: Colors.green.shade500,
          ),
          const SizedBox(width: 8),
          Text(
            fmt.format(payment.date),
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
          ),
          const Spacer(),
          Text(
            '\$${payment.amount.toStringAsFixed(2)}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Payment history
// ────────────────────────────────────────────────────────────────────────────

class _PaymentHistoryCard extends StatelessWidget {
  final String residentId;

  const _PaymentHistoryCard({required this.residentId});

  @override
  Widget build(BuildContext context) {
    PaymentsProvider? paymentsProvider;
    try {
      paymentsProvider = context.watch<PaymentsProvider>();
    } catch (_) {
      return const SizedBox.shrink();
    }

    final payments = paymentsProvider.paymentsForResident(residentId)
      ..sort((a, b) {
        final aDate = a.paidDate ?? a.dueDate;
        final bDate = b.paidDate ?? b.dueDate;
        return bDate.compareTo(aDate);
      });

    if (payments.isEmpty) {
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
                'Historial de pagos',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: AppTheme.primaryBlue,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Sin pagos registrados.',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade500,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final fmt = DateFormat('dd/MM/yyyy');
    final recent = payments.take(5).toList();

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
                  'Historial de pagos',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppTheme.primaryBlue,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryBlue.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${payments.length} registro${payments.length == 1 ? '' : 's'}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryBlue,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...recent.map((p) {
              final timingStatus = p.paymentTimingStatus;
              final date = p.paidDate ?? p.dueDate;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: timingStatus.color.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        timingStatus.icon,
                        color: timingStatus.color,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fmt.format(date),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            timingStatus.label,
                            style: TextStyle(
                              fontSize: 11,
                              color: timingStatus.color,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '\$${p.amount.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              );
            }),
            if (payments.length > 5)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'y ${payments.length - 5} más...',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade400,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Stay history
// ────────────────────────────────────────────────────────────────────────────

class _StayHistoryCard extends StatelessWidget {
  final List<ResidentHistoryItem> history;

  const _StayHistoryCard({required this.history});

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy');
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
              'Historial de estadía',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(height: 12),
            ...history.map(
              (h) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.apartment_outlined,
                      size: 16,
                      color: Colors.grey.shade500,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        h.propertyName,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '${fmt.format(h.startDate)} – ${h.endDate != null ? fmt.format(h.endDate!) : 'Actual'}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                      ),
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
}

// ────────────────────────────────────────────────────────────────────────────
// Notes
// ────────────────────────────────────────────────────────────────────────────

class _NotesCard extends StatelessWidget {
  final String notes;

  const _NotesCard({required this.notes});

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
              'Notas',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              notes,
              style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Dialogs
// ────────────────────────────────────────────────────────────────────────────

class _AssignUnitDialog extends StatefulWidget {
  final List<UnitModel> units;
  final Future<void> Function(UnitModel unit) onAssign;

  const _AssignUnitDialog({required this.units, required this.onAssign});

  @override
  State<_AssignUnitDialog> createState() => _AssignUnitDialogState();
}

class _AssignUnitDialogState extends State<_AssignUnitDialog> {
  UnitModel? _selected;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Asignar unidad'),
      content: widget.units.isEmpty
          ? const Text(
              'No hay unidades disponibles. Crea unidades desde la pestaña Unidades.',
            )
          : DropdownButtonFormField<String>(
              // ignore: deprecated_member_use
              value: _selected?.id,
              hint: const Text('Selecciona una unidad'),
              isExpanded: true,
              decoration: const InputDecoration(border: OutlineInputBorder()),
              items: widget.units
                  .map(
                    (u) => DropdownMenuItem(
                      value: u.id,
                      child: Text(
                        u.locationName.isNotEmpty
                            ? '${u.locationName} · ${u.name}'
                            : u.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (id) => setState(
                () => _selected = widget.units.firstWhere((u) => u.id == id),
              ),
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        if (widget.units.isNotEmpty)
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryBlue,
              foregroundColor: Colors.white,
            ),
            onPressed: _saving || _selected == null
                ? null
                : () async {
                    setState(() => _saving = true);
                    final nav = Navigator.of(context);
                    await widget.onAssign(_selected!);
                    if (mounted) nav.pop();
                  },
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Asignar'),
          ),
      ],
    );
  }
}

class _DepositPaymentDialog extends StatefulWidget {
  final ResidentModel resident;
  final Future<void> Function(double amount, DateTime date) onSave;

  const _DepositPaymentDialog({required this.resident, required this.onSave});

  @override
  State<_DepositPaymentDialog> createState() => _DepositPaymentDialogState();
}

class _DepositPaymentDialogState extends State<_DepositPaymentDialog> {
  final _amountCtrl = TextEditingController();
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy');
    return AlertDialog(
      title: const Text('Pago de garantía'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Monto *',
              prefixText: '\$ ',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: _pickDate,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade400),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 18,
                    color: Colors.grey.shade600,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Fecha: ${fmt.format(_date)}',
                    style: const TextStyle(fontSize: 14),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryBlue,
            foregroundColor: Colors.white,
          ),
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Guardar'),
        ),
      ],
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ingresa un monto válido'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() => _saving = true);
    await widget.onSave(amount, _date);
    if (mounted) Navigator.pop(context);
  }
}

import 'dart:async';
import 'package:flutter/material.dart';

import '../../../models/payment_model.dart';
import '../../../models/resident_model.dart';
import '../services/payments_service.dart';

class PaymentsProvider extends ChangeNotifier {
  final PaymentsService _service;

  List<PaymentModel> _payments = [];
  bool _isLoading = false;
  String? _error;
  StreamSubscription<List<PaymentModel>>? _subscription;

  PaymentsProvider({PaymentsService? service})
    : _service = service ?? PaymentsService() {
    _init();
  }

  List<PaymentModel> get payments => _payments;
  bool get isLoading => _isLoading;
  String? get error => _error;

  /// Cargos realmente pendientes de cobro visibles en la app de tesis.
  ///
  /// Tipos incluidos:
  ///   • MONTHLY_RENT — generados por el MonthlyPaymentGenerator de la app base.
  ///   • CHARGE        — cargos manuales creados desde esta app.
  ///
  /// Tipos excluidos:
  ///   • MANUAL_DEBT   — deudas manuales de la app base. Tienen contabilidad
  ///     interna compleja (manualDebtApplications, propertyDebt) que solo la
  ///     app base puede gestionar correctamente. Mostrarlos aquí causaría
  ///     inconsistencias si el usuario intentase pagarlos desde esta app.
  ///
  /// Deduplicación de dos niveles (evita mostrar MONTHLY_RENT ya pagados):
  ///   • paidLoose  = residentId + año + mes  → cancela cualquier MONTHLY_RENT
  ///     del mismo mes sin importar el monto (la app base puede incluir deudas
  ///     adicionales que hacen que los montos no coincidan exactamente).
  ///   • paidStrict = residentId + año + mes + centavos → cancela otros tipos
  ///     solo con coincidencia exacta de monto.
  ///
  /// Además filtra documentos huérfanos (residentId vacío).
  /// El filtro por residente activo se aplica en la capa de UI (payments_screen).
  List<PaymentModel> get pendingPayments {
    final paidLoose = <String>{};
    final paidStrict = <String>{};

    for (final p in _payments) {
      if (!p.isPaid) continue;
      final type = p.paymentType.toUpperCase();
      if (type == 'ADVANCE') continue; // anticipos no cubren deudas concretas
      // Un abono parcial NO cancela el cargo del mes: el cargo debe seguir
      // visible en pendientes hasta cubrir el monto completo.
      if (type == 'PARTIAL' || p.statusLabel.toUpperCase().contains('ABONO')) {
        continue;
      }

      final monthKey = '${p.residentId}_${p.dueDate.year}_${p.dueDate.month}';
      paidLoose.add(monthKey);
      paidStrict.add('${monthKey}_${(p.amount * 100).round()}');
    }

    return _payments.where((p) {
      if (p.isPaid) return false;
      if (p.residentId.isEmpty) return false; // doc huérfano

      final type = p.paymentType.toUpperCase();

      // Excluir MANUAL_DEBT: su ciclo de vida lo maneja exclusivamente la
      // app base mediante manualDebtApplications en el pago padre.
      if (type == 'MANUAL_DEBT' || p.isManualAdjustment) return false;

      final monthKey = '${p.residentId}_${p.dueDate.year}_${p.dueDate.month}';
      final strictKey = '${monthKey}_${(p.amount * 100).round()}';

      // MONTHLY_RENT (app base): cualquier pago del mes lo cancela.
      if (type == 'MONTHLY_RENT') return !paidLoose.contains(monthKey);

      // CHARGE y otros: requiere coincidencia exacta de monto.
      return !paidStrict.contains(strictKey);
    }).toList();
  }

  List<PaymentModel> get paidPayments =>
      _payments.where((p) => p.isPaid).toList();

  List<PaymentModel> paymentsForResident(String residentId) =>
      _payments.where((p) => p.residentId == residentId).toList();

  void _init() {
    _isLoading = true;
    _subscription = _service.watchAll().listen(
      (payments) {
        _payments = payments;
        _isLoading = false;
        _error = null;
        notifyListeners();
      },
      onError: (e) {
        _error = e.toString();
        _isLoading = false;
        notifyListeners();
      },
    );
  }

  Future<String> registerPayment({
    required ResidentModel resident,
    required double amount,
    required DateTime dueDate,
    DateTime? paidDate,
    String paymentType = 'FULL',
    double? amountPaid,
    String? description,
    String? paymentMethod,
  }) async {
    return _service.registerPayment(
      resident: resident,
      amount: amount,
      dueDate: dueDate,
      paidDate: paidDate,
      paymentType: paymentType,
      amountPaid: amountPaid,
      description: description,
      paymentMethod: paymentMethod,
    );
  }

  Future<void> registerCharge({
    required ResidentModel resident,
    required double amount,
    required DateTime dueDate,
    String? description,
  }) async {
    await _service.registerCharge(
      resident: resident,
      amount: amount,
      dueDate: dueDate,
      description: description,
    );
  }

  Future<void> payCharge({
    required PaymentModel charge,
    required ResidentModel resident,
    required DateTime paidDate,
    String paymentType = 'FULL',
    double? amountPaid,
    String? paymentMethod,
    String? description,
  }) async {
    await _service.payCharge(
      charge: charge,
      resident: resident,
      paidDate: paidDate,
      paymentType: paymentType,
      amountPaid: amountPaid,
      paymentMethod: paymentMethod,
      description: description,
    );
  }

  Future<void> deletePayment(
    PaymentModel payment,
    ResidentModel resident,
  ) async {
    await _service.deletePayment(payment, resident);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

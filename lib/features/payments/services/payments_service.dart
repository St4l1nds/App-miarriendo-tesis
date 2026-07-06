import '../../../models/payment_model.dart';
import '../../../models/resident_model.dart';
import '../repositories/payments_repository.dart';

class PaymentsService {
  final PaymentsRepository _repository;

  PaymentsService({PaymentsRepository? repository})
    : _repository = repository ?? PaymentsRepository();

  Stream<List<PaymentModel>> watchAll() => _repository.watchAll();

  Stream<List<PaymentModel>> watchByResident(String residentId) =>
      _repository.watchByResident(residentId);

  Future<List<PaymentModel>> getAll() => _repository.getAll();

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
    if (amount <= 0) throw 'El monto debe ser mayor a cero.';
    if (resident.id.isEmpty) throw 'El residente no es válido.';
    if (!resident.isActive) {
      throw 'No se puede registrar pagos a un residente inactivo.';
    }
    if (resident.currentPropertyId?.isNotEmpty != true) {
      throw 'Asigna una unidad al residente antes de registrar pagos.';
    }

    final effectivePaidDate = paidDate ?? DateTime.now();
    final effectiveAmountPaid = amountPaid ?? amount;
    _validatePaymentAmount(
      amountDue: amount,
      amountPaid: effectiveAmountPaid,
      paymentType: paymentType,
    );

    final newBalance = calculateBalanceAfterTransaction(
      currentBalance: resident.accountBalance,
      amountDue: amount,
      amountPaid: effectiveAmountPaid,
      paymentType: paymentType,
    );

    final statusLabel = PaymentModel.calculateStatus(
      dueDate,
      true,
      paymentType,
    );

    final payment = PaymentModel(
      id: '',
      unitId: resident.currentPropertyId ?? '',
      unitName: resident.currentPropertyName ?? '',
      residentId: resident.id,
      residentName: resident.name,
      amount: amount,
      amountPaid: amountPaid,
      dueDate: dueDate,
      paidDate: effectivePaidDate,
      isPaid: true,
      description: description,
      paymentMethod: paymentMethod,
      paymentType: paymentType,
      balanceAfterPayment: newBalance,
      statusLabel: statusLabel,
    );

    return _repository.addWithResidentBalance(
      payment: payment,
      resident: resident,
      newBalance: newBalance,
    );
  }

  Future<void> registerCharge({
    required ResidentModel resident,
    required double amount,
    required DateTime dueDate,
    String? description,
  }) async {
    if (amount <= 0) throw 'El monto debe ser mayor a cero.';
    if (resident.id.isEmpty) throw 'El residente no es válido.';
    if (!resident.isActive) {
      throw 'No se puede generar cargos a un residente inactivo.';
    }
    if (resident.currentPropertyId?.isNotEmpty != true) {
      throw 'Asigna una unidad al residente antes de registrar cargos.';
    }
    await _ensureNoDuplicateCharge(
      resident: resident,
      amount: amount,
      dueDate: dueDate,
    );

    final newBalance = resident.accountBalance - amount;

    final payment = PaymentModel(
      id: '',
      unitId: resident.currentPropertyId ?? '',
      unitName: resident.currentPropertyName ?? '',
      residentId: resident.id,
      residentName: resident.name,
      amount: amount,
      dueDate: dueDate,
      isPaid: false,
      description: description,
      paymentType: 'CHARGE',
      balanceAfterPayment: newBalance,
      statusLabel: 'PENDIENTE',
    );

    await _repository.addWithResidentBalance(
      payment: payment,
      resident: resident,
      newBalance: newBalance,
    );
  }

  /// Paga un cargo pendiente existente actualizando su documento.
  /// El cargo ya habrá debitado el saldo; aquí solo se acredita lo pagado.
  ///
  /// Semántica de abonos:
  ///   • FULL    → cancela el RESTANTE del cargo (monto - abonos previos)
  ///               y el cargo pasa al historial (isPaid = true).
  ///   • PARTIAL → acumula el abono en `amountPaid`; el cargo SIGUE
  ///               pendiente mostrando cuánto se abonó y cuánto falta.
  ///               El abono debe ser menor al restante.
  Future<void> payCharge({
    required PaymentModel charge,
    required ResidentModel resident,
    required DateTime paidDate,
    String paymentType = 'FULL',
    double? amountPaid,
    String? paymentMethod,
    String? description,
  }) async {
    if (charge.isPaid) throw 'Este cargo ya ha sido pagado.';
    if (charge.id.isEmpty) throw 'El cargo no tiene un ID válido.';
    if (resident.id.isEmpty) throw 'El residente no es válido.';
    if (paymentType == 'ADVANCE') {
      throw 'No se puede usar anticipo para pagar un cargo existente.';
    }

    final previousPaid = charge.totalAbonado;
    final remaining = charge.remainingAmount;
    if (remaining <= 0) throw 'Este cargo ya no tiene saldo por cobrar.';

    final double received;
    final bool markAsPaid;
    if (paymentType == 'FULL') {
      // El pago completo salda exactamente lo que resta del cargo.
      received = remaining;
      markAsPaid = true;
    } else {
      // PARTIAL
      if (amountPaid == null || amountPaid <= 0) {
        throw 'Ingresa el monto del abono.';
      }
      if (amountPaid >= remaining - 0.009) {
        throw 'El abono debe ser menor al restante '
            '(\$${remaining.toStringAsFixed(2)}). '
            'Si cubre todo, usa "Pago completo".';
      }
      received = amountPaid;
      markAsPaid = false;
    }

    // El cargo ya debitó el saldo al crearse; solo acreditamos lo recibido.
    final newBalance = resident.accountBalance + received;

    await _repository.payCharge(
      charge: charge,
      resident: resident,
      newBalance: newBalance,
      paidDate: paidDate,
      paymentType: paymentType,
      accumulatedAmountPaid: previousPaid + received,
      markAsPaid: markAsPaid,
      paymentMethod: paymentMethod,
      description: description,
    );
  }

  Future<void> deletePayment(
    PaymentModel payment,
    ResidentModel resident,
  ) async {
    if (resident.id.isEmpty) {
      await _repository.delete(payment.id, payment.residentName);
      return;
    }
    await _repository.deleteWithResidentBalance(
      payment: payment,
      resident: resident,
      newBalance: calculateBalanceAfterDeletion(
        currentBalance: resident.accountBalance,
        payment: payment,
      ),
    );
  }

  // balance > 0 = saldo a favor, balance < 0 = deuda
  static double calculateBalanceAfterTransaction({
    required double currentBalance,
    required double amountDue,
    required double amountPaid,
    required String paymentType,
  }) {
    if (paymentType == 'ADVANCE') {
      return currentBalance + amountPaid;
    }
    // Acredita el pago y debita el arriendo
    return currentBalance + amountPaid - amountDue;
  }

  static double calculateBalanceAfterDeletion({
    required double currentBalance,
    required PaymentModel payment,
  }) {
    if (!payment.isPaid) {
      // El cargo debitó `amount` al crearse y acreditó los abonos recibidos.
      // Al eliminarlo se revierte el efecto neto: +amount − abonos.
      return currentBalance + payment.amount - payment.totalAbonado;
    }

    final amountPaid = payment.amountPaid ?? payment.amount;
    if (payment.paymentType == 'ADVANCE') {
      return currentBalance - amountPaid;
    }
    return currentBalance - amountPaid + payment.amount;
  }

  void _validatePaymentAmount({
    required double amountDue,
    required double amountPaid,
    required String paymentType,
  }) {
    if (amountPaid <= 0) throw 'El monto recibido debe ser mayor a cero.';

    switch (paymentType) {
      case 'FULL':
        if ((amountPaid - amountDue).abs() > 0.01) {
          throw 'En pago completo, el monto recibido debe coincidir con el arriendo.';
        }
        return;
      case 'PARTIAL':
        if (amountPaid >= amountDue) {
          throw 'En abono parcial, el monto recibido debe ser menor al arriendo.';
        }
        return;
      case 'ADVANCE':
        return;
      default:
        throw 'Tipo de pago no válido.';
    }
  }

  Future<void> _ensureNoDuplicateCharge({
    required ResidentModel resident,
    required double amount,
    required DateTime dueDate,
  }) async {
    final payments = await _repository.getAll();
    final duplicate = payments.any((payment) {
      return !payment.isPaid &&
          payment.residentId == resident.id &&
          payment.dueDate.year == dueDate.year &&
          payment.dueDate.month == dueDate.month &&
          payment.amount == amount;
    });

    if (duplicate) {
      throw 'Ya existe un cargo pendiente de ese mes y monto para este residente.';
    }
  }
}

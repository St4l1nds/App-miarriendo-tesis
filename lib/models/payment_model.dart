import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants/app_constants.dart';
import '../core/enums/payment_status.dart';
import '../core/sync/data_consistency_service.dart';

class PaymentModel {
  final String id;
  final String unitId;
  final String unitName;
  final String residentId;
  final String residentName;
  final double amount;
  final double? amountPaid;
  final DateTime dueDate;
  final DateTime? paidDate;
  final bool isPaid;
  final String? proofUrl;
  final String? description;
  final String? paymentMethod;
  final String? registeredBy;
  final String paymentType;
  final double balanceAfterPayment;
  final String statusLabel;
  final bool isManualAdjustment;

  /// Marca de tiempo local de creación del registro (ver Cap. 4.2.3 de la
  /// tesis: "Colección Payments: ...Campos de control de sincronización:
  /// sync_status, local_timestamp").
  ///
  /// Es el instante exacto en que el dispositivo creó este pago,
  /// independientemente del momento en que Firestore lo consolide.
  /// Se usa para:
  ///   1. Trazabilidad de cuándo se generó la transacción offline.
  ///   2. Ordenamiento cronológico en la cola de sincronización.
  ///   3. Cumplimiento del requerimiento de auditoría del Cap. 6.6 (logs
  ///      con timestamp para medir latencia de sincronización).
  final DateTime? localTimestamp;

  String get notes => description ?? '';

  /// Total abonado hasta ahora sobre este cargo (0 si no hay abonos).
  double get totalAbonado => amountPaid ?? 0.0;

  /// Monto que falta por cobrar. Para cargos con abonos parciales
  /// acumulados es `amount - amountPaid`; para documentos ya saldados es 0.
  double get remainingAmount {
    if (isPaid) return 0.0;
    final remaining = amount - totalAbonado;
    return remaining < 0 ? 0.0 : remaining;
  }

  /// `true` cuando el cargo sigue pendiente pero ya recibió abonos parciales.
  bool get hasPartialPayments => !isPaid && totalAbonado > 0;

  /// Estado de sincronización de este documento de pago respecto al backend
  /// remoto (Firestore). Atributo crítico definido en la tesis (Cap. 4.2.2):
  ///
  ///   "PaymentModel debe tener atributos críticos como id, amount, date,
  ///    y syncStatus. sync_status (Enum: pending, syncing, synced, conflict)"
  ///
  /// El valor se computa consultando el [DataConsistencyService], que es el
  /// punto de entrada documentado en la tesis (Cap. 5.6) para la lógica de
  /// consistencia entre el almacenamiento local y el servidor remoto.
  ///
  ///   • Si el documento tiene un conflicto registrado → [PaymentSyncStatus.conflict]
  ///   • Si existe una mutación encolada para este documento:
  ///       - El motor está procesando lotes      → [PaymentSyncStatus.syncing]
  ///       - El motor está esperando red         → [PaymentSyncStatus.pending]
  ///   • En cualquier otro caso                  → [PaymentSyncStatus.synced]
  ///
  /// El atributo es derivado (no se persiste en Firestore) porque el estado
  /// de la cola vive exclusivamente en el dispositivo local.
  PaymentSyncStatus get syncStatus {
    if (id.isEmpty) return PaymentSyncStatus.synced;
    final consistency = DataConsistencyService.instance;
    final path = '${AppConstants.paymentsCollection}/$id';
    if (consistency.isDocumentInConflict(path)) {
      return PaymentSyncStatus.conflict;
    }
    if (consistency.isDocumentPending(path)) {
      // Procesando vs. esperando: usa el flag de procesamiento del motor.
      return consistency.isProcessingQueue
          ? PaymentSyncStatus.syncing
          : PaymentSyncStatus.pending;
    }
    return PaymentSyncStatus.synced;
  }

  PaymentModel({
    required this.id,
    this.unitId = '',
    this.unitName = '',
    this.residentId = '',
    this.residentName = 'Inquilino',
    required this.amount,
    this.amountPaid,
    required this.dueDate,
    this.paidDate,
    this.isPaid = false,
    this.proofUrl,
    this.description,
    this.paymentMethod,
    this.registeredBy,
    this.paymentType = 'FULL',
    this.balanceAfterPayment = 0.0,
    required this.statusLabel,
    this.isManualAdjustment = false,
    this.localTimestamp,
  });

  PaymentTimingStatus get paymentTimingStatus {
    // Thresholds aligned with base app (app_mi_arriendo):
    //   > 7 days past due  → VENCIDO (overdue)
    //   1–7 days past due  → ATRASADO (late)
    //   0 days past due    → PENDIENTE / A TIEMPO
    if (!isPaid) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
      final diff = today.difference(due).inDays;

      if (diff > 7) return PaymentTimingStatus.overdue;
      if (diff > 0) return PaymentTimingStatus.late;
      return PaymentTimingStatus.pending;
    }

    // For paid payments: respect the label stored in Firestore first,
    // then fall back to calculating from paidDate vs dueDate.
    final dbStatus = statusLabel.toUpperCase();
    if (dbStatus.contains('VENCIDO')) return PaymentTimingStatus.overdue;
    if (dbStatus.contains('ATRASADO')) return PaymentTimingStatus.late;

    if (paidDate != null) {
      final pDate = DateTime(paidDate!.year, paidDate!.month, paidDate!.day);
      final dDate = DateTime(dueDate.year, dueDate.month, dueDate.day);
      final diff = pDate.difference(dDate).inDays;

      if (diff > 7) return PaymentTimingStatus.overdue;
      if (diff > 0) return PaymentTimingStatus.late;
      return PaymentTimingStatus.onTime;
    }

    return PaymentTimingStatus.onTime;
  }

  PaymentAmountStatus get paymentAmountStatus {
    if (!isPaid) return PaymentAmountStatus.none;

    final type = paymentType.toUpperCase();
    final dbStatus = statusLabel.toUpperCase();

    // IMPORTANT: balanceAfterPayment is the resident's cumulative account
    // balance AFTER this transaction — NOT a per-payment over/under indicator.
    // A negative cumulative balance (prior debts) must NOT mark this payment
    // as incomplete. Use only paymentType and statusLabel for classification.

    if (type == 'PARTIAL' || dbStatus.contains('ABONO')) {
      return PaymentAmountStatus.incomplete;
    }

    if (type == 'ADVANCE' || dbStatus.contains('FAVOR')) {
      return PaymentAmountStatus.advance;
    }

    return PaymentAmountStatus.complete;
  }

  Map<String, dynamic> toMap() {
    final masterSortDate = paidDate ?? dueDate;
    return {
      // Thesis-app field names
      'unitId': unitId,
      'unitName': unitName,
      // Base-app alias fields — kept for cross-app compatibility
      // (both apps share the same Firebase project and global_payments collection)
      'propertyId': unitId,
      'propertyName': unitName,
      'residentId': residentId,
      'residentName': residentName,
      'amount': amount,
      'amountPaid': amountPaid,
      'dueDate': Timestamp.fromDate(dueDate),
      'paidDate': paidDate != null ? Timestamp.fromDate(paidDate!) : null,
      'sortDate': Timestamp.fromDate(masterSortDate),
      'isPaid': isPaid,
      'proofUrl': proofUrl,
      'description': description,
      'paymentMethod': paymentMethod,
      'registeredBy': registeredBy,
      'paymentType': paymentType,
      'balanceAfterPayment': balanceAfterPayment,
      'statusLabel': statusLabel,
      'isManualAdjustment': isManualAdjustment,
      // Campo de control de sincronización (Cap. 4.2.3 de la tesis).
      // Marca el instante exacto de creación local de la transacción,
      // útil para auditoría y orden cronológico de la cola offline.
      'localTimestamp': localTimestamp != null
          ? Timestamp.fromDate(localTimestamp!)
          : Timestamp.fromDate(DateTime.now()),
    };
  }

  factory PaymentModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;

    final parsedDueDate = data['dueDate'] is Timestamp
        ? (data['dueDate'] as Timestamp).toDate()
        : DateTime.now();
    final parsedPaidDate = data['paidDate'] is Timestamp
        ? (data['paidDate'] as Timestamp).toDate()
        : null;
    final parsedLocalTimestamp = data['localTimestamp'] is Timestamp
        ? (data['localTimestamp'] as Timestamp).toDate()
        : null;

    final paidStatus = data['isPaid'] ?? false;
    final type = data['paymentType']?.toString() ?? 'FULL';
    final isManualAdjustment =
        data['isManualAdjustment'] == true ||
        type.toUpperCase() == 'MANUAL_DEBT';
    final status =
        data['statusLabel'] ?? calculateStatus(parsedDueDate, paidStatus, type);

    return PaymentModel(
      id: doc.id,
      unitId: data['unitId'] ?? data['propertyId'] ?? '',
      unitName: data['unitName'] ?? data['propertyName'] ?? '',
      residentId: data['residentId'] ?? '',
      residentName: data['residentName'] ?? '',
      amount: (data['amount'] ?? 0).toDouble(),
      amountPaid: data['amountPaid'] != null
          ? (data['amountPaid'] as num).toDouble()
          : null,
      dueDate: parsedDueDate,
      paidDate: parsedPaidDate,
      isPaid: paidStatus,
      proofUrl: data['proofUrl'],
      description: data['description'],
      paymentMethod: data['paymentMethod'],
      registeredBy: data['registeredBy'],
      paymentType: type,
      balanceAfterPayment: (data['balanceAfterPayment'] ?? 0).toDouble(),
      statusLabel: status,
      isManualAdjustment: isManualAdjustment,
      localTimestamp: parsedLocalTimestamp,
    );
  }

  factory PaymentModel.fromMap(Map<String, dynamic> data, {String? id}) {
    DateTime parseDate(dynamic value, DateTime fallback) {
      if (value is Timestamp) return value.toDate();
      if (value is DateTime) return value;
      return fallback;
    }

    final parsedDueDate = parseDate(data['dueDate'], DateTime.now());
    final parsedPaidDate = data['paidDate'] != null
        ? parseDate(data['paidDate'], DateTime.now())
        : null;
    final parsedLocalTimestamp = data['localTimestamp'] != null
        ? parseDate(data['localTimestamp'], DateTime.now())
        : null;

    final paidStatus = data['isPaid'] ?? false;
    final type = data['paymentType']?.toString() ?? 'FULL';
    final isManualAdjustment =
        data['isManualAdjustment'] == true ||
        type.toUpperCase() == 'MANUAL_DEBT';
    final status =
        data['statusLabel'] ?? calculateStatus(parsedDueDate, paidStatus, type);

    return PaymentModel(
      id: id ?? (data['id']?.toString() ?? ''),
      unitId: data['unitId'] ?? data['propertyId'] ?? '',
      unitName: data['unitName'] ?? data['propertyName'] ?? '',
      residentId: data['residentId'] ?? '',
      residentName: data['residentName'] ?? '',
      amount: (data['amount'] ?? 0).toDouble(),
      amountPaid: data['amountPaid'] != null
          ? (data['amountPaid'] as num).toDouble()
          : null,
      dueDate: parsedDueDate,
      paidDate: parsedPaidDate,
      isPaid: paidStatus,
      proofUrl: data['proofUrl'],
      description: data['description'],
      paymentMethod: data['paymentMethod'],
      registeredBy: data['registeredBy'],
      paymentType: type,
      balanceAfterPayment: (data['balanceAfterPayment'] ?? 0).toDouble(),
      statusLabel: status,
      isManualAdjustment: isManualAdjustment,
      localTimestamp: parsedLocalTimestamp,
    );
  }

  static String calculateStatus(DateTime due, bool isPaid, String type) {
    if (isPaid) {
      if (type == 'PARTIAL') return 'ABONO PARCIAL';
      if (type == 'ADVANCE') return 'SALDO A FAVOR';
      if (type == 'MANUAL_DEBT') return 'DEUDA MANUAL';
      return 'PAGADO';
    }

    // Thresholds aligned with base app (app_mi_arriendo):
    //   > 7 days past due       → VENCIDO
    //   1–7 days past due       → ATRASADO
    //   0 to 7 days before due  → PROXIMO
    //   more than 7 days ahead  → PENDIENTE
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDateDate = DateTime(due.year, due.month, due.day);
    final diff = today.difference(dueDateDate).inDays;

    if (diff > 7) return 'VENCIDO';
    if (diff > 0) return 'ATRASADO';
    if (diff <= 0 && diff >= -7) return 'PROXIMO';
    return 'PENDIENTE';
  }

  PaymentModel copyWith({
    String? id,
    String? unitId,
    String? unitName,
    String? residentId,
    String? residentName,
    double? amount,
    double? amountPaid,
    DateTime? dueDate,
    DateTime? paidDate,
    bool? isPaid,
    String? proofUrl,
    String? description,
    String? paymentMethod,
    String? registeredBy,
    String? paymentType,
    double? balanceAfterPayment,
    String? statusLabel,
    bool? isManualAdjustment,
    DateTime? localTimestamp,
  }) {
    return PaymentModel(
      id: id ?? this.id,
      unitId: unitId ?? this.unitId,
      unitName: unitName ?? this.unitName,
      residentId: residentId ?? this.residentId,
      residentName: residentName ?? this.residentName,
      amount: amount ?? this.amount,
      amountPaid: amountPaid ?? this.amountPaid,
      dueDate: dueDate ?? this.dueDate,
      paidDate: paidDate ?? this.paidDate,
      isPaid: isPaid ?? this.isPaid,
      proofUrl: proofUrl ?? this.proofUrl,
      description: description ?? this.description,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      registeredBy: registeredBy ?? this.registeredBy,
      paymentType: paymentType ?? this.paymentType,
      balanceAfterPayment: balanceAfterPayment ?? this.balanceAfterPayment,
      statusLabel: statusLabel ?? this.statusLabel,
      isManualAdjustment: isManualAdjustment ?? this.isManualAdjustment,
      localTimestamp: localTimestamp ?? this.localTimestamp,
    );
  }
}

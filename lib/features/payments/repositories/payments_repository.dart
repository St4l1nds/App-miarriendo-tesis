import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/services/offline_sync_service.dart';
import '../../../core/sync/types/pending_sync_batch.dart';
import '../../../models/payment_model.dart';
import '../../../models/resident_model.dart';

class PaymentsRepository {
  final OfflineSyncService _sync = OfflineSyncService.instance;

  static const String _col = AppConstants.paymentsCollection;
  static const String _residentsCol = AppConstants.residentsCollection;

  Stream<List<PaymentModel>> watchAll() {
    return _sync.watchCollection(_col).map((docs) {
      return docs
          .map((d) => PaymentModel.fromMap(d, id: d['id']?.toString() ?? ''))
          .where((p) => p.id.isNotEmpty)
          .toList()
        ..sort((a, b) {
          final aDate = a.paidDate ?? a.dueDate;
          final bDate = b.paidDate ?? b.dueDate;
          return bDate.compareTo(aDate);
        });
    });
  }

  Stream<List<PaymentModel>> watchByResident(String residentId) {
    return watchAll().map(
      (payments) => payments.where((p) => p.residentId == residentId).toList(),
    );
  }

  Future<List<PaymentModel>> getAll() async {
    final docs = await _sync.getCollectionDocuments(_col);
    return docs
        .map((d) => PaymentModel.fromMap(d, id: d['id']?.toString() ?? ''))
        .where((p) => p.id.isNotEmpty)
        .toList()
      ..sort((a, b) {
        final aDate = a.paidDate ?? a.dueDate;
        final bDate = b.paidDate ?? b.dueDate;
        return bDate.compareTo(aDate);
      });
  }

  Future<String> add(PaymentModel payment) async {
    return addWithResidentBalance(
      payment: payment,
      resident: ResidentModel(
        id: payment.residentId,
        name: payment.residentName,
        phone: '',
        idNumber: '',
        accountBalance: payment.balanceAfterPayment,
        isActive: true,
        createdAt: DateTime.now(),
      ),
      newBalance: payment.balanceAfterPayment,
    );
  }

  Future<String> addWithResidentBalance({
    required PaymentModel payment,
    required ResidentModel resident,
    required double newBalance,
  }) async {
    final id = _buildFinancialDocumentId(payment);
    final path = '$_col/$id';
    final residentPath = '$_residentsCol/${resident.id}';
    final residentState = await _sync.getDocumentState(residentPath);
    final data = payment.toMap();
    data['id'] = id;
    data['conflictKey'] = id;
    data['createdBy'] = FirebaseAuth.instance.currentUser?.uid;
    data['createdAt'] = Timestamp.fromDate(DateTime.now());
    data['registeredBy'] = FirebaseAuth.instance.currentUser?.uid;

    final residentPatch = {
      'accountBalance': newBalance,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
      'updatedBy': FirebaseAuth.instance.currentUser?.uid,
    };

    await _sync.submitBatch(
      PendingSyncBatch(
        id: _sync.generateBatchId('payment_create'),
        description: 'Registrar pago de ${payment.residentName}',
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        mutations: [
          PendingSyncMutation.create(documentPath: path, data: data),
          PendingSyncMutation.patch(
            documentPath: residentPath,
            data: residentPatch,
            expectedSyncVersion: residentState.syncVersion,
          ),
        ],
      ),
    );

    return id;
  }

  String _buildFinancialDocumentId(PaymentModel payment) {
    final dueDate = payment.dueDate;
    final dateKey =
        '${dueDate.year.toString().padLeft(4, '0')}${dueDate.month.toString().padLeft(2, '0')}${dueDate.day.toString().padLeft(2, '0')}';
    final amountKey = (payment.amount * 100).round().abs();
    final receivedKey = ((payment.amountPaid ?? payment.amount) * 100)
        .round()
        .abs();
    final paidKey = payment.isPaid ? 'paid' : 'charge';
    final typeKey = payment.paymentType.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9]+'),
      '_',
    );
    final residentKey = payment.residentId.replaceAll(
      RegExp(r'[^A-Za-z0-9]+'),
      '_',
    );
    return 'financial_${residentKey}_${dateKey}_${paidKey}_${typeKey}_${amountKey}_$receivedKey';
  }

  /// Marca un cargo pendiente como pagado actualizando el documento existente.
  /// No crea un documento nuevo — evita duplicados en la vista de pendientes.
  ///
  /// IMPORTANTE: NO se sobreescribe el campo `paymentType` en Firestore.
  /// El MonthlyPaymentGenerator de la app base consulta:
  ///   where('paymentType', isEqualTo: 'MONTHLY_RENT')
  /// para saber si ya existe un registro del ciclo de cobro. Si cambiamos el
  /// tipo a 'FULL', el generador no encuentra el registro y crea uno nuevo
  /// pendiente en cada sesión, generando duplicados.
  ///
  /// El método de pago (FULL / PARTIAL) queda registrado únicamente en
  /// `statusLabel` ('PAGADO' vs 'ABONO PARCIAL') y en `amountPaid`, lo cual
  /// es suficiente para que la UI de tesis clasifique el pago correctamente.
  Future<void> payCharge({
    required PaymentModel charge,
    required ResidentModel resident,
    required double newBalance,
    required DateTime paidDate,
    required String paymentType, // 'FULL' | 'PARTIAL' — solo para statusLabel
    required double accumulatedAmountPaid,
    required bool markAsPaid,
    String? paymentMethod,
    String? description,
  }) async {
    final path = '$_col/${charge.id}';
    final residentPath = '$_residentsCol/${resident.id}';
    final chargeState = await _sync.getDocumentState(path);
    final residentState = await _sync.getDocumentState(residentPath);

    // statusLabel se calcula según CÓMO quedó el cargo: saldado → PAGADO;
    // con abono parcial sigue pendiente (VENCIDO/ATRASADO/PROXIMO/PENDIENTE)
    // para que continúe visible en la pestaña de pendientes.
    final statusLabel = PaymentModel.calculateStatus(
      charge.dueDate,
      markAsPaid,
      paymentType,
    );

    await _sync.submitBatch(
      PendingSyncBatch(
        id: _sync.generateBatchId('charge_pay'),
        description: markAsPaid
            ? 'Pagar cargo de ${charge.residentName}'
            : 'Abono parcial de ${charge.residentName}',
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        mutations: [
          PendingSyncMutation.patch(
            documentPath: path,
            data: {
              'isPaid': markAsPaid,
              // paidDate solo cuando el cargo queda saldado; un abono parcial
              // no cierra el cargo.
              if (markAsPaid) 'paidDate': Timestamp.fromDate(paidDate),
              'amountPaid': accumulatedAmountPaid,
              // paymentType NO se parchea — ver comentario del método.
              if (paymentMethod != null) 'paymentMethod': paymentMethod,
              if (description != null) 'description': description,
              'statusLabel': statusLabel,
              'balanceAfterPayment': newBalance,
              'updatedBy': FirebaseAuth.instance.currentUser?.uid,
              'updatedAt': Timestamp.fromDate(DateTime.now()),
            },
            expectedSyncVersion: chargeState.syncVersion,
          ),
          PendingSyncMutation.patch(
            documentPath: residentPath,
            data: {
              'accountBalance': newBalance,
              'updatedAt': Timestamp.fromDate(DateTime.now()),
              'updatedBy': FirebaseAuth.instance.currentUser?.uid,
            },
            expectedSyncVersion: residentState.syncVersion,
          ),
        ],
      ),
    );
  }

  Future<void> update(PaymentModel payment) async {
    final path = '$_col/${payment.id}';
    final data = payment.toMap();
    data['updatedBy'] = FirebaseAuth.instance.currentUser?.uid;
    data['updatedAt'] = Timestamp.fromDate(DateTime.now());

    final state = await _sync.getDocumentState(path);

    await _sync.submitBatch(
      PendingSyncBatch(
        id: _sync.generateBatchId('payment_update'),
        description: 'Actualizar pago de ${payment.residentName}',
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        mutations: [
          PendingSyncMutation.update(
            documentPath: path,
            data: data,
            expectedSyncVersion: state.syncVersion,
          ),
        ],
      ),
    );
  }

  Future<void> delete(String paymentId, String residentName) async {
    final path = '$_col/$paymentId';
    final state = await _sync.getDocumentState(path);

    await _sync.submitBatch(
      PendingSyncBatch(
        id: _sync.generateBatchId('payment_delete'),
        description: 'Eliminar pago de $residentName',
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        mutations: [
          PendingSyncMutation.delete(
            documentPath: path,
            expectedSyncVersion: state.syncVersion,
          ),
        ],
      ),
    );
  }

  Future<void> deleteWithResidentBalance({
    required PaymentModel payment,
    required ResidentModel resident,
    required double newBalance,
  }) async {
    final path = '$_col/${payment.id}';
    final residentPath = '$_residentsCol/${resident.id}';
    final state = await _sync.getDocumentState(path);
    final residentState = await _sync.getDocumentState(residentPath);

    await _sync.submitBatch(
      PendingSyncBatch(
        id: _sync.generateBatchId('payment_delete'),
        description: 'Eliminar pago de ${payment.residentName}',
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        mutations: [
          PendingSyncMutation.delete(
            documentPath: path,
            expectedSyncVersion: state.syncVersion,
          ),
          PendingSyncMutation.patch(
            documentPath: residentPath,
            data: {
              'accountBalance': newBalance,
              'updatedAt': Timestamp.fromDate(DateTime.now()),
              'updatedBy': FirebaseAuth.instance.currentUser?.uid,
            },
            expectedSyncVersion: residentState.syncVersion,
          ),
        ],
      ),
    );
  }
}

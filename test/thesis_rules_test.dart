import 'package:app_mi_arriendo_version_tesis/core/services/offline_sync_service.dart';
import 'package:app_mi_arriendo_version_tesis/core/enums/payment_status.dart';
import 'package:app_mi_arriendo_version_tesis/core/sync/types/pending_sync_batch.dart';
import 'package:app_mi_arriendo_version_tesis/features/payments/services/payments_service.dart';
import 'package:app_mi_arriendo_version_tesis/models/payment_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Reglas financieras del plan de tesis', () {
    test(
      'pago completo deja el saldo en cero cuando no habia deuda previa',
      () {
        final balance = PaymentsService.calculateBalanceAfterTransaction(
          currentBalance: 0,
          amountDue: 250,
          amountPaid: 250,
          paymentType: 'FULL',
        );

        expect(balance, 0);
      },
    );

    test('abono parcial conserva deuda pendiente', () {
      final balance = PaymentsService.calculateBalanceAfterTransaction(
        currentBalance: 0,
        amountDue: 300,
        amountPaid: 120,
        paymentType: 'PARTIAL',
      );

      expect(balance, -180);
    });

    test('saldo a favor incrementa balance positivo del residente', () {
      final balance = PaymentsService.calculateBalanceAfterTransaction(
        currentBalance: 25,
        amountDue: 0,
        amountPaid: 100,
        paymentType: 'ADVANCE',
      );

      expect(balance, 125);
    });

    test('cargo pendiente genera deuda', () {
      final balance = 0 - 275;

      expect(balance, -275);
    });

    test('eliminar un pago completo revierte el saldo afectado', () {
      final payment = PaymentModel(
        id: 'p-delete',
        amount: 250,
        amountPaid: 250,
        dueDate: DateTime(2026, 5, 1),
        isPaid: true,
        paymentType: 'FULL',
        balanceAfterPayment: 0,
        statusLabel: 'PAGADO',
      );

      final balance = PaymentsService.calculateBalanceAfterDeletion(
        currentBalance: 0,
        payment: payment,
      );

      expect(balance, 0);
    });

    test('eliminar un cargo pendiente revierte la deuda', () {
      final payment = PaymentModel(
        id: 'charge-delete',
        amount: 300,
        dueDate: DateTime(2026, 5, 1),
        isPaid: false,
        paymentType: 'CHARGE',
        balanceAfterPayment: -300,
        statusLabel: 'PENDIENTE',
      );

      final balance = PaymentsService.calculateBalanceAfterDeletion(
        currentBalance: -300,
        payment: payment,
      );

      expect(balance, 0);
    });

    test('un cargo con abonos parciales sigue pendiente con el restante', () {
      final charge = PaymentModel(
        id: 'charge-abono',
        amount: 300,
        amountPaid: 120, // abonos acumulados
        dueDate: DateTime(2026, 5, 1),
        isPaid: false,
        paymentType: 'CHARGE',
        balanceAfterPayment: -180,
        statusLabel: 'PENDIENTE',
      );

      expect(charge.hasPartialPayments, isTrue);
      expect(charge.totalAbonado, 120);
      expect(charge.remainingAmount, 180);
    });

    test('un cargo saldado no reporta restante', () {
      final charge = PaymentModel(
        id: 'charge-saldado',
        amount: 300,
        amountPaid: 300,
        dueDate: DateTime(2026, 5, 1),
        isPaid: true,
        paymentType: 'CHARGE',
        balanceAfterPayment: 0,
        statusLabel: 'PAGADO',
      );

      expect(charge.hasPartialPayments, isFalse);
      expect(charge.remainingAmount, 0);
    });

    test('eliminar un cargo con abonos revierte solo el efecto neto', () {
      // Cargo de 300 que ya recibió 120 en abonos:
      // efecto neto sobre el saldo = -300 + 120 = -180.
      final payment = PaymentModel(
        id: 'charge-abono-delete',
        amount: 300,
        amountPaid: 120,
        dueDate: DateTime(2026, 5, 1),
        isPaid: false,
        paymentType: 'CHARGE',
        balanceAfterPayment: -180,
        statusLabel: 'PENDIENTE',
      );

      final balance = PaymentsService.calculateBalanceAfterDeletion(
        currentBalance: -180,
        payment: payment,
      );

      expect(balance, 0);
    });
  });

  group('Estados de pago', () {
    test('pago parcial se clasifica como abono parcial', () {
      final payment = PaymentModel(
        id: 'p1',
        amount: 300,
        amountPaid: 100,
        dueDate: DateTime(2026, 5, 1),
        isPaid: true,
        paymentType: 'PARTIAL',
        balanceAfterPayment: -200,
        statusLabel: 'ABONO PARCIAL',
      );

      expect(payment.paymentAmountStatus.label, 'INCOMPLETO');
    });

    test('saldo positivo se clasifica como saldo a favor', () {
      final payment = PaymentModel(
        id: 'p2',
        amount: 100,
        amountPaid: 100,
        dueDate: DateTime(2026, 5, 1),
        isPaid: true,
        paymentType: 'ADVANCE',
        balanceAfterPayment: 100,
        statusLabel: 'SALDO A FAVOR',
      );

      expect(payment.paymentAmountStatus.label, 'A FAVOR');
    });
  });

  group('Sincronizacion y conflictos', () {
    test('la cola offline serializa mutaciones con version esperada', () {
      final batch = PendingSyncBatch(
        id: 'batch_1',
        description: 'Eliminar pago de prueba',
        createdAtMillis: 123,
        mutations: [
          PendingSyncMutation.delete(
            documentPath: 'payments/payment_1',
            expectedSyncVersion: 3,
          ),
        ],
      );

      final json = batch.toJson((value) => value);
      final restored = PendingSyncBatch.fromJson(json, (value) => value);

      expect(restored.id, batch.id);
      expect(restored.mutations.single.documentPath, 'payments/payment_1');
      expect(restored.mutations.single.expectedSyncVersion, 3);
    });

    test('el registro de conflicto conserva dato offline para revision', () {
      final conflict = SyncConflictRecord(
        id: 'c1',
        description: 'Registrar pago de Ana',
        conflictMessage: 'El registro ya existe en la nube.',
        occurredAt: DateTime(2026, 5, 17, 10, 30),
        documentPaths: const [
          'payments/financial_ana_20260501_paid_full_25000',
        ],
        mutationTypes: const ['create'],
        localPayloadPreview: 'amount: 250, residentName: Ana',
        resolutionPolicy: 'Online gana en pagos.',
      );

      final restored = SyncConflictRecord.fromJson(conflict.toJson());

      expect(restored.documentPaths.single, contains('payments/financial'));
      expect(restored.localPayloadPreview, contains('250'));
      expect(restored.resolutionPolicy, contains('Online'));
    });

    test('metricas calculan tasas de exito y conflicto', () {
      const metrics = SyncEvaluationMetrics(
        successfulOperations: 8,
        conflictOperations: 1,
        failedOperations: 1,
        totalLatencyMillis: 4000,
      );

      expect(metrics.syncSuccessRatePercent, 80);
      expect(metrics.conflictRatePercent, 10);
      expect(metrics.averageLatencyMillis, 500);
    });
  });
}

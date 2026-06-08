// Tests unitarios complementarios al `thesis_rules_test.dart`.
// Cubren la arquitectura offline-first descrita en los Cap. 4.2.2 y 5.5 de
// la tesis: PaymentSyncStatus, DataConsistencyService, NetworkListener,
// serialización de SyncLatencySample y de mutaciones del PendingSyncBatch
// con localTimestamp.

import 'package:app_mi_arriendo_version_tesis/core/enums/payment_status.dart';
import 'package:app_mi_arriendo_version_tesis/core/services/offline_sync_service.dart';
import 'package:app_mi_arriendo_version_tesis/core/sync/data_consistency_service.dart';
import 'package:app_mi_arriendo_version_tesis/core/sync/network_listener.dart';
import 'package:app_mi_arriendo_version_tesis/core/sync/types/pending_sync_batch.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PaymentSyncStatus (Cap. 4.2.2)', () {
    test('cubre los cuatro estados de la tesis', () {
      expect(PaymentSyncStatus.values.length, 4);
      expect(PaymentSyncStatus.values, contains(PaymentSyncStatus.pending));
      expect(PaymentSyncStatus.values, contains(PaymentSyncStatus.syncing));
      expect(PaymentSyncStatus.values, contains(PaymentSyncStatus.synced));
      expect(PaymentSyncStatus.values, contains(PaymentSyncStatus.conflict));
    });

    test('cada estado tiene label, color e icon definidos', () {
      for (final status in PaymentSyncStatus.values) {
        expect(status.label, isNotEmpty);
        expect(status.color, isNotNull);
        expect(status.icon, isNotNull);
      }
    });

    test('los labels coinciden con la terminología de la tesis', () {
      expect(PaymentSyncStatus.synced.label, contains('SINCRONIZADO'));
      expect(PaymentSyncStatus.pending.label, contains('PENDIENTE'));
      expect(PaymentSyncStatus.syncing.label, contains('SINCRONIZANDO'));
      expect(PaymentSyncStatus.conflict.label, contains('CONFLICTO'));
    });
  });

  group('DataConsistencyService - resolveConflictStatic (Cap. 5.6)', () {
    test('Server Wins: si remoto existe y difiere, prevalece el remoto', () {
      final local = {'name': 'Juan', 'syncVersion': 1};
      final remote = {'name': 'Carlos', 'syncVersion': 2};

      final resolved = DataConsistencyService.resolveConflictStatic(
        localData: local,
        remoteData: remote,
      );

      expect(resolved, isNotNull);
      expect(resolved!['name'], 'Carlos');
      expect(resolved['syncVersion'], 2);
    });

    test(
      'Si no existe registro remoto, el local prevalece (creación pura)',
      () {
        final local = {'name': 'NuevoResidente', 'syncVersion': 1};

        final resolved = DataConsistencyService.resolveConflictStatic(
          localData: local,
          remoteData: null,
        );

        expect(resolved, equals(local));
      },
    );

    test('Si local es null (delete), el remoto se preserva', () {
      final remote = {'name': 'Existente', 'syncVersion': 5};

      final resolved = DataConsistencyService.resolveConflictStatic(
        localData: null,
        remoteData: remote,
      );

      expect(resolved, isNotNull);
      expect(resolved!['name'], 'Existente');
    });

    test('El resolved es una copia independiente del remoto (no aliasing)', () {
      final remote = {'name': 'Original', 'syncVersion': 3};

      final resolved = DataConsistencyService.resolveConflictStatic(
        localData: {'name': 'Local'},
        remoteData: remote,
      );

      // Modificar el resolved no debe afectar el remoto original
      resolved!['name'] = 'Modificado';
      expect(remote['name'], 'Original');
    });
  });

  group('DataConsistencyService - hasConflictStatic', () {
    test('detecta conflicto cuando syncVersion difiere', () {
      final local = {'syncVersion': 3};
      final remote = {'syncVersion': 5};

      expect(
        DataConsistencyService.hasConflictStatic(
          localData: local,
          remoteData: remote,
        ),
        isTrue,
      );
    });

    test('NO detecta conflicto cuando syncVersion coincide', () {
      final local = {'syncVersion': 4};
      final remote = {'syncVersion': 4};

      expect(
        DataConsistencyService.hasConflictStatic(
          localData: local,
          remoteData: remote,
        ),
        isFalse,
      );
    });

    test('Trata como 0 los documentos sin syncVersion', () {
      final local = <String, dynamic>{};
      final remote = <String, dynamic>{};

      expect(
        DataConsistencyService.hasConflictStatic(
          localData: local,
          remoteData: remote,
        ),
        isFalse,
      );
    });

    test('Si alguno es null, no hay conflicto detectable', () {
      expect(
        DataConsistencyService.hasConflictStatic(
          localData: null,
          remoteData: {'syncVersion': 1},
        ),
        isFalse,
      );
      expect(
        DataConsistencyService.hasConflictStatic(
          localData: {'syncVersion': 1},
          remoteData: null,
        ),
        isFalse,
      );
    });

    test('Acepta syncVersion como string convertible', () {
      final local = {'syncVersion': '7'};
      final remote = {'syncVersion': 7};

      expect(
        DataConsistencyService.hasConflictStatic(
          localData: local,
          remoteData: remote,
        ),
        isFalse,
      );
    });
  });

  group('PendingSyncBatch con localTimestamp (Cap. 4.2.3)', () {
    test('serializa createdAtMillis y se deserializa sin pérdida', () {
      const createdMillis = 1735305000000;
      final batch = PendingSyncBatch(
        id: 'batch_local_ts',
        description: 'Test localTimestamp',
        createdAtMillis: createdMillis,
        mutations: const [],
      );

      final restored = PendingSyncBatch.fromJson(
        batch.toJson((value) => value),
        (value) => value,
      );

      expect(restored.createdAtMillis, createdMillis);
    });

    test('soporta los tres tipos de mutación documentados', () {
      final batch = PendingSyncBatch(
        id: 'multi',
        description: 'Crear + actualizar + eliminar',
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        mutations: [
          PendingSyncMutation.create(documentPath: 'col/c', data: {'a': 1}),
          PendingSyncMutation.patch(documentPath: 'col/u', data: {'b': 2}),
          PendingSyncMutation.delete(
            documentPath: 'col/d',
            expectedSyncVersion: 1,
          ),
        ],
      );

      expect(batch.mutations.length, 3);
      expect(batch.mutations[0].type, PendingMutationType.create);
      expect(batch.mutations[1].type, PendingMutationType.patch);
      expect(batch.mutations[2].type, PendingMutationType.delete);
    });

    test('patch conserva expectedSyncVersion para OCC Server Wins', () {
      final mutation = PendingSyncMutation.patch(
        documentPath: 'residents/r1',
        data: {'name': 'Editado'},
        expectedSyncVersion: 12,
      );

      final restored = PendingSyncMutation.fromJson(
        mutation.toJson((value) => value),
        (value) => value,
      );

      expect(restored.type, PendingMutationType.patch);
      expect(restored.expectedSyncVersion, 12);
      expect(restored.data!['name'], 'Editado');
    });

    test('create mantiene version esperada cero antes de consolidar', () {
      final mutation = PendingSyncMutation.create(
        documentPath: 'residents/r-new',
        data: {'name': 'Nuevo'},
      );

      expect(mutation.expectedSyncVersion, 0);
      expect(mutation.type, PendingMutationType.create);
    });
  });

  group('SyncLatencySample (Cap. 6.6)', () {
    test('serializa y restaura todas las propiedades', () {
      final sample = SyncLatencySample(
        latencyMillis: 1842,
        mutationCount: 50,
        occurredAt: DateTime(2026, 5, 27, 14, 30),
        appliedImmediately: false,
      );

      final restored = SyncLatencySample.fromJson(sample.toJson());

      expect(restored.latencyMillis, 1842);
      expect(restored.mutationCount, 50);
      expect(restored.occurredAt, sample.occurredAt);
      expect(restored.appliedImmediately, isFalse);
    });
  });

  group('SyncEvaluationMetrics estadísticos', () {
    test(
      'métricas vacías retornan defaults seguros (no división por cero)',
      () {
        const metrics = SyncEvaluationMetrics();
        expect(metrics.recentMedianLatencyMillis, 0);
        expect(metrics.recentAverageLatencyMillis, 0);
        expect(metrics.averageLatencyMillis, 0);
      },
    );

    test('promedio reciente con valores conocidos', () {
      final samples = <SyncLatencySample>[
        SyncLatencySample(
          latencyMillis: 100,
          mutationCount: 5,
          occurredAt: DateTime(2026, 1, 1),
          appliedImmediately: true,
        ),
        SyncLatencySample(
          latencyMillis: 200,
          mutationCount: 10,
          occurredAt: DateTime(2026, 1, 1),
          appliedImmediately: true,
        ),
        SyncLatencySample(
          latencyMillis: 300,
          mutationCount: 15,
          occurredAt: DateTime(2026, 1, 1),
          appliedImmediately: false,
        ),
      ];
      final metrics = SyncEvaluationMetrics(recentSamples: samples);
      expect(metrics.recentAverageLatencyMillis, 200);
      expect(metrics.recentMedianLatencyMillis, 200);
    });

    test('tasa de éxito y de conflictos con contadores conocidos', () {
      const metrics = SyncEvaluationMetrics(
        successfulOperations: 45,
        conflictOperations: 5,
        failedOperations: 0,
      );
      // 45 / (45 + 5 + 0) = 90%
      expect(metrics.syncSuccessRatePercent, 90);
      // 5 / 50 = 10%
      expect(metrics.conflictRatePercent, 10);
    });

    test('manejo de división por cero (sin operaciones evaluadas)', () {
      const metrics = SyncEvaluationMetrics();
      expect(metrics.syncSuccessRatePercent, 100);
      expect(metrics.conflictRatePercent, 0);
      expect(metrics.averageLatencyMillis, 0);
    });
  });

  group('NetworkListener — estados (Cap. 4.2.2)', () {
    test('expone los tres estados documentados', () {
      expect(NetworkConnectionStatus.values.length, 3);
      expect(
        NetworkConnectionStatus.values,
        containsAll([
          NetworkConnectionStatus.online,
          NetworkConnectionStatus.offline,
          NetworkConnectionStatus.unknown,
        ]),
      );
    });

    test('extension isOnline / isOffline / isUnknown funciona', () {
      expect(NetworkConnectionStatus.online.isOnline, isTrue);
      expect(NetworkConnectionStatus.online.isOffline, isFalse);

      expect(NetworkConnectionStatus.offline.isOffline, isTrue);
      expect(NetworkConnectionStatus.offline.isOnline, isFalse);

      expect(NetworkConnectionStatus.unknown.isUnknown, isTrue);
      expect(NetworkConnectionStatus.unknown.isOnline, isFalse);
      expect(NetworkConnectionStatus.unknown.isOffline, isFalse);
    });
  });

  group('SyncSubmissionResult', () {
    test('applied indica aplicación inmediata sin encolamiento', () {
      const result = SyncSubmissionResult.applied();
      expect(result.appliedImmediately, isTrue);
      expect(result.queuedOffline, isFalse);
    });

    test('queued indica encolamiento sin aplicación inmediata', () {
      const result = SyncSubmissionResult.queued();
      expect(result.appliedImmediately, isFalse);
      expect(result.queuedOffline, isTrue);
    });
  });
}

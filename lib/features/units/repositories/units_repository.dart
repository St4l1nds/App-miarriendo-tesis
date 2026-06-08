import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/services/offline_sync_service.dart';
import '../../../core/sync/types/pending_sync_batch.dart';
import '../../../models/unit_model.dart';

class UnitsRepository {
  final OfflineSyncService _sync = OfflineSyncService.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const String _col = AppConstants.unitsCollection;

  Stream<List<UnitModel>> watchAll() {
    return _sync.watchCollection(_col).map((docs) {
      final units = docs
          .map((d) => UnitModel.fromMap(d, d['id']?.toString() ?? ''))
          .where((u) => u.id.isNotEmpty)
          .toList();
      units.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
      return units;
    });
  }

  Stream<List<UnitModel>> watchByLocation(String locationId) {
    return watchAll().map(
      (units) => units.where((u) => u.locationId == locationId).toList(),
    );
  }

  Future<List<UnitModel>> getAll() async {
    final docs = await _sync.getCollectionDocuments(_col);
    final units = docs
        .map((d) => UnitModel.fromMap(d, d['id']?.toString() ?? ''))
        .where((u) => u.id.isNotEmpty)
        .toList();
    units.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    return units;
  }

  Future<void> add(UnitModel unit) async {
    final id = _db.collection(_col).doc().id;
    final path = '$_col/$id';
    final data = unit.toMap();
    data['id'] = id;
    data['createdBy'] = FirebaseAuth.instance.currentUser?.uid;

    await _sync.submitBatch(
      PendingSyncBatch(
        id: _sync.generateBatchId('unit_create'),
        description: 'Agregar unidad ${unit.name}',
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        mutations: [PendingSyncMutation.create(documentPath: path, data: data)],
      ),
    );
  }

  Future<void> update(UnitModel unit) async {
    final path = '$_col/${unit.id}';
    final state = await _sync.getDocumentState(path);
    final data = unit.toMap();
    data['updatedBy'] = FirebaseAuth.instance.currentUser?.uid;

    await _sync.submitBatch(
      PendingSyncBatch(
        id: _sync.generateBatchId('unit_update'),
        description: 'Actualizar unidad ${unit.name}',
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        mutations: [
          PendingSyncMutation.patch(
            documentPath: path,
            data: data,
            expectedSyncVersion: state.syncVersion,
          ),
        ],
      ),
    );
  }

  Future<void> delete(String unitId, String unitName) async {
    final path = '$_col/$unitId';
    final state = await _sync.getDocumentState(path);

    await _sync.submitBatch(
      PendingSyncBatch(
        id: _sync.generateBatchId('unit_delete'),
        description: 'Eliminar unidad $unitName',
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
}

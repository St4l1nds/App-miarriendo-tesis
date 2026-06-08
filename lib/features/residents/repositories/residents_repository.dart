import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/services/offline_sync_service.dart';
import '../../../core/sync/types/pending_sync_batch.dart';
import '../../../models/resident_model.dart';
import '../../../models/unit_model.dart';

class ResidentsRepository {
  final OfflineSyncService _sync = OfflineSyncService.instance;

  /// Generador de UUIDs v4 conforme RFC 4122.
  /// Citado en el Cap. 5.3 de la tesis: "generando identificadores únicos
  /// universales (UUIDs) para prevenir colisiones en la base de datos central".
  static const Uuid _uuid = Uuid();

  static const String _col = AppConstants.residentsCollection;

  Stream<List<ResidentModel>> watchActive() {
    return _sync.watchCollection(_col).map((docs) {
      return docs
          .map((d) => ResidentModel.fromMap(d, d['id']?.toString() ?? ''))
          .where((r) => r.id.isNotEmpty && r.isActive)
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));
    });
  }

  Stream<List<ResidentModel>> watchAll() {
    return _sync.watchCollection(_col).map((docs) {
      return docs
          .map((d) => ResidentModel.fromMap(d, d['id']?.toString() ?? ''))
          .where((r) => r.id.isNotEmpty)
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));
    });
  }

  Future<List<ResidentModel>> getAll() async {
    final docs = await _sync.getCollectionDocuments(_col);
    return docs
        .map((d) => ResidentModel.fromMap(d, d['id']?.toString() ?? ''))
        .where((r) => r.id.isNotEmpty)
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  Future<ResidentModel?> getById(String residentId) async {
    final path = '$_col/$residentId';
    final data = await _sync.getDocument(path);
    if (data == null) return null;
    return ResidentModel.fromMap(data, residentId);
  }

  Future<String> add(ResidentModel resident) async {
    // Generamos un UUID v4 conforme RFC 4122 para el residente, en lugar de
    // usar el auto-ID de Firestore. Esto cumple con el RF-02 (gestión local)
    // y el Cap. 5.3 de la tesis, ya que el ID se genera ANTES de tocar la red
    // — el residente puede crearse 100% offline con un ID definitivo y
    // colisión-resistente sin esperar al servidor.
    final id = _uuid.v4();
    final path = '$_col/$id';
    final data = resident.toMap();
    data['id'] = id;
    data['createdBy'] = FirebaseAuth.instance.currentUser?.uid;

    await _sync.submitBatch(
      PendingSyncBatch(
        id: _sync.generateBatchId('resident_create'),
        description: 'Registrar residente ${resident.name}',
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        mutations: [PendingSyncMutation.create(documentPath: path, data: data)],
      ),
    );

    return id;
  }

  Future<void> update(ResidentModel resident) async {
    final path = '$_col/${resident.id}';
    final state = await _sync.getDocumentState(path);
    final data = resident.toMap();
    data['updatedBy'] = FirebaseAuth.instance.currentUser?.uid;
    data['updatedAt'] = Timestamp.fromDate(DateTime.now());

    await _sync.submitBatch(
      PendingSyncBatch(
        id: _sync.generateBatchId('resident_update'),
        description: 'Actualizar residente ${resident.name}',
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

  Future<void> deactivate(String residentId, String residentName) async {
    final path = '$_col/$residentId';
    final state = await _sync.getDocumentState(path);
    final patchData = {
      'isActive': false,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
      'updatedBy': FirebaseAuth.instance.currentUser?.uid,
    };

    await _sync.submitBatch(
      PendingSyncBatch(
        id: _sync.generateBatchId('resident_deactivate'),
        description: 'Dar de baja a $residentName',
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        mutations: [
          PendingSyncMutation.patch(
            documentPath: path,
            data: patchData,
            expectedSyncVersion: state.syncVersion,
          ),
        ],
      ),
    );
  }

  /// Assigns [updatedUnit] to [updatedResident] atomically in a single batch
  /// with two patch mutations — one for the resident document, one for the unit.
  Future<void> assignUnitAtomic({
    required ResidentModel updatedResident,
    required UnitModel updatedUnit,
  }) async {
    final residentPath = '$_col/${updatedResident.id}';
    final unitPath = '${AppConstants.unitsCollection}/${updatedUnit.id}';
    final residentState = await _sync.getDocumentState(residentPath);
    final unitState = await _sync.getDocumentState(unitPath);
    final now = Timestamp.fromDate(DateTime.now());
    final uid = FirebaseAuth.instance.currentUser?.uid;

    final residentData = updatedResident.toMap();
    residentData['updatedBy'] = uid;
    residentData['updatedAt'] = now;

    final unitData = {
      'currentResidentId': updatedUnit.currentResidentId,
      'currentResidentName': updatedUnit.currentResidentName,
      'updatedAt': now,
      'updatedBy': uid,
    };

    await _sync.submitBatch(
      PendingSyncBatch(
        id: _sync.generateBatchId('assign_unit_atomic'),
        description: 'Asignar ${updatedUnit.name} a ${updatedResident.name}',
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        mutations: [
          PendingSyncMutation.patch(
            documentPath: residentPath,
            data: residentData,
            expectedSyncVersion: residentState.syncVersion,
          ),
          PendingSyncMutation.patch(
            documentPath: unitPath,
            data: unitData,
            expectedSyncVersion: unitState.syncVersion,
          ),
        ],
      ),
    );
  }

  Future<void> updateBalance(
    String residentId,
    String residentName,
    double newBalance,
  ) async {
    final path = '$_col/$residentId';
    final state = await _sync.getDocumentState(path);
    final patchData = {
      'accountBalance': newBalance,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    };

    await _sync.submitBatch(
      PendingSyncBatch(
        id: _sync.generateBatchId('resident_balance'),
        description: 'Actualizar saldo de $residentName',
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        mutations: [
          PendingSyncMutation.patch(
            documentPath: path,
            data: patchData,
            expectedSyncVersion: state.syncVersion,
          ),
        ],
      ),
    );
  }
}

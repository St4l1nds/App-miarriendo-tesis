import '../../../models/resident_model.dart';
import '../../../models/unit_model.dart';
import '../repositories/residents_repository.dart';
import '../../units/repositories/units_repository.dart';

class ResidentsService {
  final ResidentsRepository _repository;
  final UnitsRepository _unitsRepository;

  ResidentsService({
    ResidentsRepository? repository,
    UnitsRepository? unitsRepository,
  }) : _repository = repository ?? ResidentsRepository(),
       _unitsRepository = unitsRepository ?? UnitsRepository();

  Stream<List<ResidentModel>> watchActiveResidents() =>
      _repository.watchActive();

  Stream<List<ResidentModel>> watchAllResidents() => _repository.watchAll();

  Future<List<ResidentModel>> getResidents() => _repository.getAll();

  Future<ResidentModel?> getResidentById(String id) => _repository.getById(id);

  Future<String> createResident({
    required String name,
    required String phone,
    required String idNumber,
    String email = '',
    String notes = '',
    double securityDepositTotal = 0.0,
  }) async {
    _validateResidentData(name: name, phone: phone, idNumber: idNumber);

    final resident = ResidentModel(
      id: '',
      name: name.trim(),
      phone: phone.trim(),
      idNumber: idNumber.trim(),
      email: email.trim(),
      notes: notes.trim(),
      createdAt: DateTime.now(),
      isActive: true,
      securityDepositTotal: securityDepositTotal,
    );

    return _repository.add(resident);
  }

  Future<void> updateResident(ResidentModel resident) async {
    _validateResidentData(
      name: resident.name,
      phone: resident.phone,
      idNumber: resident.idNumber,
    );
    await _repository.update(resident);
  }

  Future<void> deactivateResident(ResidentModel resident) async {
    if (!resident.isActive) return;
    await _repository.deactivate(resident.id, resident.name);
  }

  Future<void> reactivateResident(ResidentModel resident) async {
    final updated = resident.copyWith(isActive: true);
    await _repository.update(updated);
  }

  /// Assigns [unit] to [resident]. Updates both the resident and the unit
  /// document so both reflect the new relationship.
  Future<void> assignUnit(ResidentModel resident, UnitModel unit) async {
    if (!resident.isActive) {
      throw 'No se puede asignar unidad a un residente inactivo.';
    }
    if (unit.isOccupied && unit.currentResidentId != resident.id) {
      throw 'La unidad ya está ocupada por otro residente.';
    }

    final closedHistory = _closeCurrentStayIfNeeded(resident.stayHistory);
    final nextHistory = [
      ...closedHistory,
      ResidentHistoryItem(
        propertyId: unit.id,
        propertyName: unit.name,
        location: unit.locationName.isNotEmpty
            ? unit.locationName
            : 'Catálogo de unidades',
        startDate: DateTime.now(),
      ),
    ];

    // Update both resident and unit atomically in a single batch
    final updatedResident = resident.copyWith(
      currentPropertyId: unit.id,
      currentPropertyName: unit.name,
      currentLocationId: unit.locationId,
      currentLocationName: unit.locationName,
      stayHistory: nextHistory,
    );
    final updatedUnit = unit.copyWith(
      currentResidentId: resident.id,
      currentResidentName: resident.name,
    );
    await _repository.assignUnitAtomic(
      updatedResident: updatedResident,
      updatedUnit: updatedUnit,
    );
  }

  /// Removes the unit assignment from [resident] and clears the unit occupancy.
  Future<void> unassignUnit(ResidentModel resident) async {
    // 1. Clear the unit's resident info (if we know which unit)
    if (resident.currentPropertyId != null &&
        resident.currentPropertyId!.isNotEmpty) {
      final allUnits = await _unitsRepository.getAll();
      final unit = allUnits
          .where((u) => u.id == resident.currentPropertyId)
          .firstOrNull;
      if (unit != null) {
        await _unitsRepository.update(unit.clearResident());
      }
    }

    // 2. Clear the resident's unit info and close current occupation period.
    final clearedResident = resident.clearCurrentUnit().copyWith(
      stayHistory: _closeCurrentStayIfNeeded(resident.stayHistory),
    );
    await _repository.update(clearedResident);
  }

  Future<void> addDepositPayment(
    ResidentModel resident,
    DepositPayment payment,
  ) async {
    final updatedPayments = [...resident.securityDepositPayments, payment];
    final updated = resident.copyWith(securityDepositPayments: updatedPayments);
    await _repository.update(updated);
  }

  void _validateResidentData({
    required String name,
    required String phone,
    required String idNumber,
  }) {
    if (name.trim().isEmpty) throw 'El nombre es obligatorio.';
    if (phone.trim().isEmpty) throw 'El teléfono es obligatorio.';
    if (idNumber.trim().isEmpty) throw 'La cédula/ID es obligatoria.';
  }

  List<ResidentHistoryItem> _closeCurrentStayIfNeeded(
    List<ResidentHistoryItem> history,
  ) {
    final now = DateTime.now();
    return history.map((item) {
      if (item.endDate != null) return item;
      return ResidentHistoryItem(
        propertyId: item.propertyId,
        propertyName: item.propertyName,
        location: item.location,
        startDate: item.startDate,
        endDate: now,
      );
    }).toList();
  }
}

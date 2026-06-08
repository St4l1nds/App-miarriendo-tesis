import '../../../models/unit_model.dart';
import '../repositories/units_repository.dart';

class UnitsService {
  final UnitsRepository _repository;

  UnitsService({UnitsRepository? repository})
    : _repository = repository ?? UnitsRepository();

  Stream<List<UnitModel>> watchUnits() => _repository.watchAll();

  Stream<List<UnitModel>> watchByLocation(String locationId) =>
      _repository.watchByLocation(locationId);

  Future<List<UnitModel>> getUnits() => _repository.getAll();

  Future<void> createUnit({
    required String locationId,
    required String locationName,
    required String name,
    String? description,
    double price = 0.0,
    int paymentDueDay = 1,
    int orderIndex = 0,
  }) async {
    if (name.trim().isEmpty) {
      throw 'El nombre de la unidad no puede estar vacío.';
    }
    if (price < 0) {
      throw 'El canon mensual no puede ser negativo.';
    }
    if (paymentDueDay < 1 || paymentDueDay > 31) {
      throw 'El día de cobro debe estar entre 1 y 31.';
    }

    final unit = UnitModel(
      id: '',
      locationId: locationId.trim(),
      locationName: locationName.trim(),
      name: name.trim(),
      description: description?.trim(),
      price: price,
      paymentDueDay: paymentDueDay,
      orderIndex: orderIndex,
    );

    await _repository.add(unit);
  }

  Future<void> updateUnit(UnitModel unit) async {
    if (unit.name.trim().isEmpty) {
      throw 'El nombre de la unidad no puede estar vacío.';
    }
    if (unit.price < 0) {
      throw 'El canon mensual no puede ser negativo.';
    }
    if (unit.paymentDueDay < 1 || unit.paymentDueDay > 31) {
      throw 'El día de cobro debe estar entre 1 y 31.';
    }
    await _repository.update(unit);
  }

  Future<void> deleteUnit(UnitModel unit) async {
    if (unit.isOccupied) {
      throw 'No se puede eliminar una unidad que tiene residente asignado. '
          'Primero desasigna al residente.';
    }
    await _repository.delete(unit.id, unit.name);
  }
}

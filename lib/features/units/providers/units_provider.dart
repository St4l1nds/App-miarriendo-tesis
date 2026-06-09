import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';

import '../../../core/services/offline_sync_service.dart';
import '../../../models/unit_model.dart';
import '../services/units_service.dart';

/// Expone el catálogo de unidades habitacionales combinando DOS fuentes:
///
/// 1. Colección [units]      — unidades creadas en la app de tesis (editables).
/// 2. Colección [properties] — propiedades de la app base (solo lectura aquí).
///
/// Esto garantiza que el catálogo refleje los datos reales desde el primer
/// arranque, sin necesidad de re-registrar nada en la tesis.
class UnitsProvider extends ChangeNotifier {
  final UnitsService _service;
  final OfflineSyncService _sync = OfflineSyncService.instance;

  List<UnitModel> _thesisUnits = [];
  List<UnitModel> _baseUnits = [];
  Set<String> _baseUnitIds = {};

  bool _isLoading = true;
  String? _error;

  StreamSubscription<List<UnitModel>>? _unitsSubscription;
  StreamSubscription<List<Map<String, dynamic>>>? _propertiesSubscription;

  UnitsProvider({UnitsService? service})
    : _service = service ?? UnitsService() {
    _init();
  }

  // ─── Public state ──────────────────────────────────────────────────────────

  /// Todos los departamentos (tesis + app base), sin duplicados.
  /// Los de la tesis aparecen primero.
  List<UnitModel> get units {
    final thesisIds = _thesisUnits.map((u) => u.id).toSet();
    final baseFiltered = _baseUnits
        .where((u) => !thesisIds.contains(u.id))
        .toList();
    return [..._thesisUnits, ...baseFiltered];
  }

  bool get isLoading => _isLoading;
  String? get error => _error;

  List<UnitModel> get availableUnits =>
      units.where((u) => u.isAvailable).toList();

  List<UnitModel> get occupiedUnits =>
      units.where((u) => u.isOccupied).toList();

  List<UnitModel> unitsForLocation(String locationId) =>
      units.where((u) => u.locationId == locationId).toList();

  List<UnitModel> availableUnitsForLocation(String locationId) =>
      units.where((u) => u.locationId == locationId && u.isAvailable).toList();

  /// Devuelve [true] si la unidad proviene de la colección [properties]
  /// (app base) y no de [units] (tesis). Estas unidades son de solo lectura.
  bool isBaseAppUnit(String unitId) => _baseUnitIds.contains(unitId);

  // ─── Init ──────────────────────────────────────────────────────────────────

  void _init() {
    _isLoading = true;

    // 1. Colección thesis: 'units'
    _unitsSubscription = _service.watchUnits().listen(
      (list) {
        _thesisUnits = list;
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

    // 2. Colección base app: 'properties'
    _propertiesSubscription = _sync
        .watchCollection('properties')
        .listen(
          (docs) {
            _baseUnits = docs
                .map(_propertyDocToUnit)
                .where((u) => u.id.isNotEmpty && u.name.isNotEmpty)
                .toList();
            _baseUnitIds = _baseUnits.map((u) => u.id).toSet();
            notifyListeners();
          },
          onError: (_) {
            // Silencioso: si no hay acceso a properties, el catálogo muestra
            // solo las unidades de la colección 'units'.
          },
        );
  }

  // ─── Mutation methods (solo para unidades de la tesis) ────────────────────

  Future<void> createUnit({
    required String locationId,
    required String locationName,
    required String name,
    String? description,
    double price = 0.0,
    int paymentDueDay = 1,
    int orderIndex = 0,
  }) async {
    await _service.createUnit(
      locationId: locationId,
      locationName: locationName,
      name: name,
      description: description,
      price: price,
      paymentDueDay: paymentDueDay,
      orderIndex: orderIndex,
    );
  }

  Future<void> updateUnit(UnitModel unit) async {
    await _service.updateUnit(unit);
  }

  Future<void> deleteUnit(UnitModel unit) async {
    await _service.deleteUnit(unit);
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────

  /// Convierte un documento de [properties] (app base) a [UnitModel].
  static UnitModel _propertyDocToUnit(Map<String, dynamic> doc) {
    final id = doc['id']?.toString().trim() ?? '';
    if (id.isEmpty) {
      return const UnitModel(
        id: '',
        locationId: '',
        locationName: '',
        name: '',
      );
    }

    // Nombre de la locación / edificio
    final locationName =
        doc['location']?.toString().trim() ??
        doc['locationName']?.toString().trim() ??
        doc['building']?.toString().trim() ??
        '';

    // Nombre del departamento
    final name =
        doc['name']?.toString().trim() ??
        doc['propertyName']?.toString().trim() ??
        doc['title']?.toString().trim() ??
        doc['unitName']?.toString().trim() ??
        'Depto ${id.substring(0, min(6, id.length))}';

    // Canon mensual
    double price = 0.0;
    final rawPrice = doc['price'] ?? doc['rentAmount'] ?? doc['rent'];
    if (rawPrice is num) price = rawPrice.toDouble();

    // Día de cobro
    int dueDay = 1;
    final rawDay = doc['paymentDueDay'] ?? doc['dueDay'] ?? doc['billingDay'];
    if (rawDay is num) dueDay = rawDay.toInt().clamp(1, 31);

    // Inquilino actual
    final residentId = doc['residentId']?.toString().trim() ?? '';
    final residentName =
        doc['residentName']?.toString().trim() ??
        doc['currentResidentName']?.toString().trim() ??
        '';

    final locId = locationName.isNotEmpty
        ? locationName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        : 'sin_locacion';

    return UnitModel(
      id: id,
      locationId: locId,
      locationName: locationName,
      name: name,
      price: price,
      paymentDueDay: dueDay,
      currentResidentId: residentId.isNotEmpty ? residentId : null,
      currentResidentName: residentName.isNotEmpty ? residentName : null,
    );
  }

  @override
  void dispose() {
    _unitsSubscription?.cancel();
    _propertiesSubscription?.cancel();
    super.dispose();
  }
}

import 'dart:async';
import 'package:flutter/material.dart';

import '../../../models/resident_model.dart';
import '../../../models/unit_model.dart';
import '../services/residents_service.dart';

class ResidentsProvider extends ChangeNotifier {
  final ResidentsService _service;

  List<ResidentModel> _residents = [];
  bool _isLoading = false;
  String? _error;
  bool _showInactive = false;
  StreamSubscription<List<ResidentModel>>? _subscription;

  ResidentsProvider({ResidentsService? service})
    : _service = service ?? ResidentsService() {
    _init();
  }

  List<ResidentModel> get residents => _residents;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get showInactive => _showInactive;

  /// All active residents, deduplicated by [idNumber].
  /// When the same person appears more than once (e.g. imported from the base
  /// app where a new document is created per assignment), only the most
  /// recently updated record is kept.
  List<ResidentModel> get activeResidents =>
      _deduplicateByIdNumber(_residents.where((r) => r.isActive).toList());

  /// All inactive residents, deduplicated by [idNumber].
  List<ResidentModel> get inactiveResidents =>
      _deduplicateByIdNumber(_residents.where((r) => !r.isActive).toList());

  List<ResidentModel> get displayedResidents =>
      _showInactive ? _residents : activeResidents;

  /// Removes duplicate residents that share the same [idNumber].
  /// Keeps the one with the most recent [updatedAt] (or [createdAt] as
  /// fallback). Residents with no valid [idNumber] are kept as-is.
  /// Uses a Map for O(n) deduplication instead of O(n²).
  List<ResidentModel> _deduplicateByIdNumber(List<ResidentModel> list) {
    final seen = <String, ResidentModel>{};

    for (final r in list) {
      final key = r.idNumber.trim().toLowerCase();
      if (key.isEmpty || key == 'sin id') {
        seen['__no_id_${r.id}'] = r; // unique key — do not deduplicate
        continue;
      }
      final existing = seen[key];
      if (existing == null) {
        seen[key] = r;
      } else {
        final existingDate = existing.updatedAt ?? existing.createdAt;
        final candidateDate = r.updatedAt ?? r.createdAt;
        if (candidateDate.isAfter(existingDate)) {
          seen[key] = r;
        }
      }
    }

    return seen.values.toList();
  }

  /// Returns all unique location names from active residents (non-null),
  /// sorted alphabetically.
  List<String> get activeLocationNames {
    final names = activeResidents
        .map((r) => r.currentLocationName)
        .where((n) => n != null && n.isNotEmpty)
        .cast<String>()
        .toSet()
        .toList();
    names.sort();
    return names;
  }

  /// Returns active residents assigned to [locationName], sorted first by
  /// unit name ([currentPropertyName]) then by resident name.
  List<ResidentModel> activeResidentsForLocation(String locationName) {
    final residents = activeResidents
        .where((r) => r.currentLocationName == locationName)
        .toList();
    residents.sort((a, b) {
      final unitA = (a.currentPropertyName ?? '').toLowerCase();
      final unitB = (b.currentPropertyName ?? '').toLowerCase();
      final unitCmp = unitA.compareTo(unitB);
      if (unitCmp != 0) return unitCmp;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return residents;
  }

  /// Returns active residents that have no location assigned.
  /// This includes residents imported from the base app that only have
  /// [currentPropertyId]/[currentPropertyName] but no [currentLocationName],
  /// as well as residents that truly have no unit at all.
  /// Sorted by unit name then resident name.
  List<ResidentModel> get activeResidentsWithoutUnit {
    final residents = activeResidents
        .where(
          (r) =>
              r.currentLocationName == null || r.currentLocationName!.isEmpty,
        )
        .toList();
    residents.sort((a, b) {
      final unitA = (a.currentPropertyName ?? '').toLowerCase();
      final unitB = (b.currentPropertyName ?? '').toLowerCase();
      final unitCmp = unitA.compareTo(unitB);
      if (unitCmp != 0) return unitCmp;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return residents;
  }

  void toggleShowInactive() {
    _showInactive = !_showInactive;
    notifyListeners();
  }

  void _init() {
    _isLoading = true;
    _subscription = _service.watchAllResidents().listen(
      (residents) {
        _residents = residents;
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
  }

  Future<String> createResident({
    required String name,
    required String phone,
    required String idNumber,
    required UnitModel unit,
    String email = '',
    String notes = '',
    double securityDepositTotal = 0.0,
  }) async {
    return _service.createResident(
      name: name,
      phone: phone,
      idNumber: idNumber,
      unit: unit,
      email: email,
      notes: notes,
      securityDepositTotal: securityDepositTotal,
    );
  }

  Future<void> updateResident(ResidentModel resident) async {
    await _service.updateResident(resident);
  }

  Future<void> deactivateResident(ResidentModel resident) async {
    await _service.deactivateResident(resident);
  }

  Future<void> reactivateResident(ResidentModel resident) async {
    await _service.reactivateResident(resident);
  }

  Future<void> assignUnit(ResidentModel resident, UnitModel unit) async {
    await _service.assignUnit(resident, unit);
  }

  Future<void> unassignUnit(ResidentModel resident) async {
    await _service.unassignUnit(resident);
  }

  Future<void> addDepositPayment(
    ResidentModel resident,
    DepositPayment payment,
  ) async {
    await _service.addDepositPayment(resident, payment);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

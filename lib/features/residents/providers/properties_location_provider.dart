import 'dart:async';
import 'package:flutter/foundation.dart';

import '../../../core/services/offline_sync_service.dart';

/// Escucha la colección [properties] de la app base y expone:
///
/// - [locationByPropertyId]: mapa propertyId → locationName (nombre de edificio)
/// - [activeResidentIdByPropertyId]: mapa propertyId → residentId ACTUAL
///   (el residente que tiene asignado ese departamento hoy según la app base).
///
/// Esto permite resolver dos problemas del import de la app base:
/// 1. Residentes sin [currentLocationName] → se resuelve con el campo [location]
///    del documento de la propiedad.
/// 2. Residentes "fantasma" → la app base crea un nuevo documento en [residents]
///    por cada asignación sin desactivar el anterior. La fuente de verdad de
///    quién vive hoy en un departamento es [properties/{id}.residentId].
class PropertiesLocationProvider extends ChangeNotifier {
  final OfflineSyncService _sync = OfflineSyncService.instance;

  Map<String, String> _locationByPropertyId = {};
  Map<String, String> _activeResidentIdByPropertyId = {};

  StreamSubscription<List<Map<String, dynamic>>>? _subscription;

  PropertiesLocationProvider() {
    _subscription = _sync
        .watchCollection('properties')
        .listen(
          (docs) {
            final locMap = <String, String>{};
            final resMap = <String, String>{};

            for (final doc in docs) {
              final id = doc['id']?.toString().trim() ?? '';
              if (id.isEmpty) continue;

              final loc = doc['location']?.toString().trim() ?? '';
              if (loc.isNotEmpty) locMap[id] = loc;

              // residentId = quién tiene asignado este departamento HOY
              final rid = doc['residentId']?.toString().trim() ?? '';
              if (rid.isNotEmpty) resMap[id] = rid;
            }

            _locationByPropertyId = locMap;
            _activeResidentIdByPropertyId = resMap;
            notifyListeners();
          },
          onError: (_) {
            // Silencioso: si no hay acceso a properties, los residentes
            // se muestran sin filtro extra de propiedades.
          },
        );
  }

  /// Nombre de ubicación (edificio) para [propertyId]. Null si no se conoce.
  String? locationForProperty(String propertyId) =>
      _locationByPropertyId[propertyId];

  /// ID del residente actualmente asignado a [propertyId] según la app base.
  /// Null si la propiedad no existe en la colección [properties].
  String? activeResidentIdForProperty(String propertyId) =>
      _activeResidentIdByPropertyId[propertyId];

  /// True si [propertyId] existe en la colección [properties] de la app base.
  bool isBaseAppProperty(String propertyId) =>
      _locationByPropertyId.containsKey(propertyId) ||
      _activeResidentIdByPropertyId.containsKey(propertyId);

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

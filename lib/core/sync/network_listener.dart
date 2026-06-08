import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// `NetworkListener` — Detector de conectividad de red para el motor
/// offline-first descrito en el Capítulo 4.2.2 de la tesis (Diagrama de
/// Secuencia):
///
/// > "El Usuario recupera internet. El NetworkListener avisa al
/// >  OfflineSyncService."
///
/// Esta clase encapsula la detección de estado de red en dos niveles:
///
///   1. **Capa de transporte**: usa `connectivity_plus` para suscribirse
///      a cambios del SO (Wi-Fi/datos móviles activados, perdidos, etc.).
///
///   2. **Capa de aplicación**: realiza un HEAD request a un endpoint
///      público confiable para confirmar que la red NO solo está
///      "conectada" sino que efectivamente puede alcanzar el servidor
///      remoto (evita falsos positivos típicos de Wi-Fi cautivos como
///      hoteles o aeropuertos que dan red sin internet real).
///
/// El consumidor principal es `OfflineSyncService`, que se suscribe a
/// [onConnectionChanged] para disparar `processPendingBatches()` cuando
/// detecta una transición offline → online.
///
/// Esta clase puede usarse independientemente para pantallas o widgets
/// que necesiten reaccionar al estado de red sin acoplarse al motor de
/// sincronización completo.
class NetworkListener {
  static const String _probeUrl = 'https://www.google.com/generate_204';
  static const Duration _probeTimeout = Duration(seconds: 5);

  final Connectivity _connectivity;
  final StreamController<NetworkConnectionStatus> _controller =
      StreamController<NetworkConnectionStatus>.broadcast();

  StreamSubscription<List<ConnectivityResult>>? _systemSubscription;
  NetworkConnectionStatus _last = NetworkConnectionStatus.unknown;

  NetworkListener({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  /// Estado actual conocido (cacheado entre eventos).
  NetworkConnectionStatus get currentStatus => _last;

  /// Stream de cambios de estado. Emite cada vez que la red transiciona
  /// entre online/offline/unknown.
  Stream<NetworkConnectionStatus> get onConnectionChanged => _controller.stream;

  /// Inicia la escucha de cambios del sistema operativo.
  void start() {
    _systemSubscription?.cancel();
    _systemSubscription = _connectivity.onConnectivityChanged.listen(
      _handleSystemEvent,
      onError: (_) {
        // Errores transitorios del plugin: tratamos como desconocido y
        // dejamos que la próxima muestra resuelva.
        _emit(NetworkConnectionStatus.unknown);
      },
    );
  }

  /// Detiene la escucha y libera recursos.
  Future<void> stop() async {
    await _systemSubscription?.cancel();
    _systemSubscription = null;
    await _controller.close();
  }

  /// Fuerza una verificación inmediata del estado de red.
  /// Útil al iniciar la app o cuando el usuario pulsa "Reintentar".
  Future<NetworkConnectionStatus> probeNow() async {
    final results = await _connectivity.checkConnectivity();
    final hasTransport = _hasUsableTransport(results);
    if (!hasTransport) {
      _emit(NetworkConnectionStatus.offline);
      return NetworkConnectionStatus.offline;
    }

    final reachable = await _isInternetReachable();
    final next = reachable
        ? NetworkConnectionStatus.online
        : NetworkConnectionStatus.offline;
    _emit(next);
    return next;
  }

  // ─── Internals ─────────────────────────────────────────────────────────

  Future<void> _handleSystemEvent(List<ConnectivityResult> results) async {
    final hasTransport = _hasUsableTransport(results);
    if (!hasTransport) {
      _emit(NetworkConnectionStatus.offline);
      return;
    }
    final reachable = await _isInternetReachable();
    _emit(
      reachable
          ? NetworkConnectionStatus.online
          : NetworkConnectionStatus.offline,
    );
  }

  bool _hasUsableTransport(List<ConnectivityResult> results) {
    if (results.isEmpty) return false;
    return results.any(
      (r) =>
          r == ConnectivityResult.wifi ||
          r == ConnectivityResult.mobile ||
          r == ConnectivityResult.ethernet ||
          r == ConnectivityResult.vpn,
    );
  }

  Future<bool> _isInternetReachable() async {
    try {
      final response = await http
          .head(Uri.parse(_probeUrl))
          .timeout(_probeTimeout);
      // Google's /generate_204 devuelve exactamente 204 cuando hay internet.
      return response.statusCode == 204 || response.statusCode == 200;
    } on SocketException {
      return false;
    } on TimeoutException {
      return false;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[NetworkListener] probe falló: $e');
      }
      return false;
    }
  }

  void _emit(NetworkConnectionStatus status) {
    if (_last == status) return;
    _last = status;
    if (!_controller.isClosed) {
      _controller.add(status);
    }
  }
}

/// Estados posibles del listener. Equivalente conceptual a
/// `NetworkConnectionState` del OfflineSyncService pero independiente
/// y reutilizable.
enum NetworkConnectionStatus {
  /// Aún no se ha verificado el estado.
  unknown,

  /// Hay transporte y se confirmó alcance a internet.
  online,

  /// No hay transporte o el probe falló (Wi-Fi cautivo, sin internet real).
  offline,
}

extension NetworkConnectionStatusX on NetworkConnectionStatus {
  bool get isOnline => this == NetworkConnectionStatus.online;
  bool get isOffline => this == NetworkConnectionStatus.offline;
  bool get isUnknown => this == NetworkConnectionStatus.unknown;
}

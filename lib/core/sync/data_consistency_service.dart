import '../services/offline_sync_service.dart';

/// Servicio de Consistencia de Datos — implementa la estrategia
/// "Prioridad de Conexión" (Server Wins) descrita en la tesis (Cap. 2.2.3,
/// 4.2.2, 5.6 y 7.1).
///
/// > "La estrategia determinista de 'Prioridad de Conexión' (Server Wins)
/// >  integrada en el DataConsistencyService demostró ser el enfoque correcto
/// >  para la naturaleza transaccional del proyecto."
///
/// Responsabilidades:
///
/// 1. Exponer la operación [resolveConflict] que, ante dos versiones
///    divergentes de un mismo registro (local vs. servidor), aplica
///    determinísticamente la regla "Server Wins": el estado del servidor
///    sobrescribe el local, la mutación local conflictiva se descarta y se
///    registra una notificación de inconsistencia para revisión manual.
///
/// 2. Centralizar la consulta del log de conflictos y el estado de
///    sincronización de los documentos, manteniendo el contrato:
///    "el origen de verdad para conflictos es esta clase".
///
/// Internamente delega el almacenamiento del log y la detección de versiones
/// al motor [OfflineSyncService], donde reside la lógica transaccional
/// con Firestore (capítulo 5.5 de la tesis). Este servicio actúa como
/// una capa de dominio de "consistencia" sobre la infraestructura de
/// sincronización.
class DataConsistencyService {
  DataConsistencyService._();

  /// Singleton — replica el patrón del [OfflineSyncService] para facilitar
  /// la inyección desde repositorios y providers.
  static final DataConsistencyService instance = DataConsistencyService._();

  final OfflineSyncService _sync = OfflineSyncService.instance;

  // ─── Detección de estados ─────────────────────────────────────────────────

  /// Indica si un documento tiene mutaciones encoladas esperando red.
  bool isDocumentPending(String documentPath) =>
      _sync.isDocumentPending(documentPath);

  /// Indica si un documento sufrió un conflicto Server Wins en la última
  /// sincronización (su mutación local fue descartada).
  bool isDocumentInConflict(String documentPath) =>
      _sync.isDocumentInConflict(documentPath);

  /// Indica si el motor está procesando la cola de batches en este momento.
  /// Se usa para distinguir entre estados [PaymentSyncStatus.pending]
  /// (esperando red) y [PaymentSyncStatus.syncing] (transmitiendo).
  bool get isProcessingQueue => _sync.isProcessingQueue;

  /// Log completo de conflictos detectados (lectura inmutable).
  List<SyncConflictRecord> get conflictLog => _sync.conflictLog;

  /// Métricas agregadas de sincronización (tasa de éxito, conflictos,
  /// latencia, etc.). Usado por la pantalla de evaluación de la tesis.
  SyncEvaluationMetrics get metrics => _sync.metrics;

  // ─── Resolución determinista "Server Wins" ────────────────────────────────

  /// Aplica la regla determinista de Prioridad de Conexión entre dos
  /// versiones divergentes de un mismo registro. Versión de instancia que
  /// delega en el método estático [resolveConflictStatic] para que pueda
  /// ser invocada también por componentes que no quieran instanciar el
  /// servicio (como [OfflineSyncService], que no depende de esta clase
  /// para evitar ciclos de import).
  Map<String, dynamic>? resolveConflict({
    required Map<String, dynamic>? localData,
    required Map<String, dynamic>? remoteData,
  }) =>
      resolveConflictStatic(localData: localData, remoteData: remoteData);

  /// Versión estática de [resolveConflict]. Es PURA (no lee ni modifica
  /// estado interno del servicio) y por lo tanto invocable desde cualquier
  /// punto del sistema, incluso desde componentes de bajo nivel como
  /// [OfflineSyncService].
  ///
  /// Comportamiento (alineado con Cap. 5.6 de la tesis):
  ///
  ///   1. Si [remoteData] es null → no existe registro en el servidor.
  ///      El registro local es válido (caso de creación pura).
  ///
  ///   2. Si [localData] es null → la mutación local fue una eliminación.
  ///      El servidor gana: se preserva el dato remoto.
  ///
  ///   3. En cualquier otro caso → se devuelve el dato remoto sin
  ///      modificaciones, descartando la versión local conflictiva.
  ///      La integridad contable del servidor queda intacta.
  ///
  /// El llamador es responsable de notificar al usuario que la mutación
  /// local fue rechazada (la UI usa [conflictLog] para esto).
  static Map<String, dynamic>? resolveConflictStatic({
    required Map<String, dynamic>? localData,
    required Map<String, dynamic>? remoteData,
  }) {
    // Caso 1: no existe registro remoto, el local prevalece (creación).
    if (remoteData == null) return localData;

    // Casos 2 y 3: el servidor gana en cualquier divergencia.
    // - Si localData es null (delete), también gana el remoto al preservarse.
    // - Si ambos existen pero difieren, el remoto sobrescribe al local.
    return Map<String, dynamic>.from(remoteData);
  }

  /// Indica si dos versiones del mismo registro están en conflicto.
  ///
  /// La condición utilizada para detectar la divergencia es la comparación
  /// del campo `syncVersion` (token monotónicamente creciente escrito por
  /// el motor en cada `patch`/`update`). Si las versiones difieren entre
  /// la copia local que se intentó aplicar y la copia que el servidor
  /// reporta en la transacción de Firestore, existe un conflicto.
  bool hasConflict({
    required Map<String, dynamic>? localData,
    required Map<String, dynamic>? remoteData,
  }) =>
      hasConflictStatic(localData: localData, remoteData: remoteData);

  /// Versión estática de [hasConflict] para uso desde código de bajo nivel.
  static bool hasConflictStatic({
    required Map<String, dynamic>? localData,
    required Map<String, dynamic>? remoteData,
  }) {
    if (localData == null || remoteData == null) return false;
    final localVersion = _extractSyncVersionStatic(localData);
    final remoteVersion = _extractSyncVersionStatic(remoteData);
    return localVersion != remoteVersion;
  }

  /// Extrae el campo `syncVersion` de un documento. Acepta tanto valores
  /// numéricos como cadenas convertibles. Si no existe, retorna 0.
  static int _extractSyncVersionStatic(Map<String, dynamic> data) {
    final raw = data['syncVersion'];
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw) ?? 0;
    return 0;
  }

  // ─── Gestión del log de conflictos ────────────────────────────────────────

  /// Descarta un conflicto individual del log (acción del usuario tras
  /// conciliación manual).
  Future<void> dismissConflict(String conflictId) =>
      _sync.dismissConflict(conflictId);

  /// Limpia todos los conflictos registrados (acción global).
  Future<void> clearAllConflicts() => _sync.clearAllConflicts();
}

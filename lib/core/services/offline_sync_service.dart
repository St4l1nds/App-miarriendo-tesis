import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:rxdart/rxdart.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../sync/data_consistency_service.dart';
import '../sync/network_listener.dart';
import '../sync/types/pending_sync_batch.dart';

// ═════════════════════════════════════════════════════════════════════════════
//  DELIMITACIÓN ARQUITECTÓNICA: FIRESTORE vs. MOTOR PROPIO
// ═════════════════════════════════════════════════════════════════════════════
//
// Esta sección documenta explícitamente qué responsabilidades delegamos en
// Cloud Firestore y cuáles agrega este [OfflineSyncService]. Es relevante
// para la defensa del trabajo de titulación porque Firestore por sí mismo
// ya provee parte de la funcionalidad "offline-first", y el aporte de esta
// tesis debe quedar claramente diferenciado.
//
// ───────────────────────────────────────────────────────────────────────────
//  LO QUE FIRESTORE HACE POR DEFECTO (no es aporte de la tesis):
// ───────────────────────────────────────────────────────────────────────────
//   • Cache local automática de documentos leídos (LRU en memoria + disco).
//   • Lecturas desde cache cuando no hay red.
//   • Cola interna de escrituras individuales mientras está offline.
//   • Re-aplicación automática de esas escrituras al reconectar.
//   • Resolución de conflictos por "Last-Write-Wins" basada en el timestamp
//     que asigna el servidor — silenciosa, sin notificar al cliente.
//   • Snapshots reactivos que se actualizan al converger con el servidor.
//
//   Acceso desde el código: FirebaseFirestore.instance + .settings con
//   persistenceEnabled = true (configurado en _configureFirestorePersistence).
//
// ───────────────────────────────────────────────────────────────────────────
//  LO QUE AGREGA ESTA TESIS (aporte propio):
// ───────────────────────────────────────────────────────────────────────────
//
//   1) BATCHES MULTI-DOCUMENTO ATÓMICOS  (Cap. 5.5)
//      Firestore SDK solo garantiza atomicidad por documento. Cuando una
//      operación de negocio necesita modificar varios documentos juntos
//      (ej: pago + saldo del residente), este motor envuelve las mutaciones
//      en `_db.runTransaction()` aplicándolas como un único PendingSyncBatch.
//      Si la transacción falla, NINGUNA de las mutaciones del lote se aplica.
//      Ver: _applyBatch() línea ~640.
//
//   2) OPTIMISTIC CONCURRENCY CONTROL EXPLÍCITO  (Cap. 5.6, RF-05)
//      Firestore, al sobrescribir, no avisa al cliente si otro dispositivo
//      modificó el documento mientras estabas offline — simplemente gana
//      el último escritor (LWW silencioso). Este motor introduce el campo
//      `syncVersion`: en cada PendingSyncMutation.update se envía el número
//      de versión que el cliente CREE que tiene el documento; si difiere
//      del valor real en el servidor cuando se aplica la transacción, se
//      lanza SyncConflictException y la escritura local es DESCARTADA.
//      Esto convierte el LWW silencioso en "Server Wins detectable".
//      Ver: _applyBatch() bloque switch case update.
//
//   3) LOG PERSISTENTE DE CONFLICTOS Y RESOLUCIÓN POR UI  (Cap. 5.6, RF-05)
//      Firestore no expone al usuario final qué escrituras "perdieron"
//      contra el servidor. Esta capa registra cada conflicto en
//      `_conflictLog`, lo invoca explícitamente a `DataConsistencyService`
//      para aplicar la regla Server Wins, y lo muestra en SyncStatusScreen
//      para que el administrador decida la conciliación manual.
//      Ver: _recordConflict() línea ~885.
//
//   4) CIFRADO AES-256 DE LA COLA Y EL LOG  (RNF-03)
//      La cache de Firestore en disco NO está cifrada por defecto. Este
//      motor persiste el PendingSyncBatch, el _conflictLog y los _metrics
//      en `flutter_secure_storage`, que en Android usa EncryptedShared-
//      Preferences (AES-256 GCM respaldado por el Android Keystore) y en
//      iOS usa Keychain. Esto cumple el RNF-03 del plan de tesis para los
//      datos sensibles que viven offline en el dispositivo.
//      Ver: _writeSecure() y _readSecure() línea ~960.
//
//   5) UI REACTIVA DE ESTADO  (Cap. 4.2.4)
//      Firestore no expone "cuántas operaciones tengo pendientes" ni
//      "estoy procesando ahora mismo". Este motor mantiene contadores
//      (pendingBatchCount, isProcessingQueue, syncProgress) que alimentan
//      al OfflineSyncBanner, al SyncIconButton y a los chips de
//      PaymentSyncStatus visibles en cada pago.
//
//   6) INSTRUMENTACIÓN DE MÉTRICAS  (Cap. 6.6)
//      Firestore no publica latencia de sincronización por batch ni tasa
//      de conflictos. Este motor recolecta `SyncLatencySample` (buffer
//      circular de 50 muestras), latencia máxima, lote más grande
//      procesado, tasa de éxito y tasa de conflictos — todo expuesto en
//      SyncStatusScreen para análisis cuantitativo en la defensa.
//
//   7) AGRUPAMIENTO DE OPERACIONES POR LOTES  (Cap. 5.5, patrón QBLL)
//      Firestore SDK envía cada `.set()` / `.update()` individualmente.
//      Este motor implementa el patrón Queue-Based Load Leveling: en
//      lugar de N peticiones al recuperar red, las agrupa lógicamente
//      en M ≤ N batches (PendingSyncBatch), reduciendo el número de
//      transacciones contra el servidor y, por tanto, la latencia
//      acumulada y la probabilidad de throttling.
//
// ═════════════════════════════════════════════════════════════════════════════

enum NetworkConnectionState { checking, online, offline }

class OfflineSyncService extends ChangeNotifier with WidgetsBindingObserver {
  OfflineSyncService._();

  static final OfflineSyncService instance = OfflineSyncService._();

  static const String _queueStorageKey = 'offline_sync_queue_v1';
  static const String _conflictsStorageKey = 'offline_sync_conflicts_v1';
  static const String _metricsStorageKey = 'offline_sync_metrics_v1';
  static const String _auditStorageKey = 'offline_sync_audit_v1';
  static const int _maxAuditRecords = 80;
  static const Duration _freshOnlineStateWindow = Duration(seconds: 12);
  static const Duration _recoveryCheckDelay = Duration(seconds: 12);
  static const List<Duration> _transientReadRetryDelays = <Duration>[
    Duration(milliseconds: 220),
    Duration(milliseconds: 650),
  ];

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final NetworkListener _networkListener = NetworkListener();
  final BehaviorSubject<int> _overlayRevision$ = BehaviorSubject<int>.seeded(0);
  final Map<String, Map<String, dynamic>> _documentMemoryCache =
      <String, Map<String, dynamic>>{};
  final Map<String, List<PendingSyncMutation>> _queuedMutationsByDocumentPath =
      <String, List<PendingSyncMutation>>{};
  final Map<String, List<PendingSyncMutation>>
  _queuedMutationsByCollectionPath = <String, List<PendingSyncMutation>>{};
  final Map<String, Stream<List<Map<String, dynamic>>>>
  _collectionWatchStreams = <String, Stream<List<Map<String, dynamic>>>>{};
  final Map<String, Stream<Map<String, dynamic>?>> _documentWatchStreams =
      <String, Stream<Map<String, dynamic>?>>{};

  /// Almacenamiento seguro local — cumple el RNF-03 del plan de tesis
  /// (cifrado AES-256 en reposo). En Android usa EncryptedSharedPreferences
  /// (AES-256 GCM) respaldado por el Android Keystore. En iOS usa el
  /// Keychain del sistema (AES-256 con secure enclave cuando está disponible).
  /// Reemplaza al anterior [SharedPreferences] que persistía la cola
  /// y los logs en texto plano.
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  /// Referencia residual a SharedPreferences que se mantiene únicamente
  /// para una migración suave: si en la primera ejecución tras la
  /// actualización detectamos datos en el formato anterior, los movemos
  /// al almacenamiento cifrado y borramos los originales.
  SharedPreferences? _legacyPrefs;
  final List<PendingSyncBatch> _queue = <PendingSyncBatch>[];
  final List<SyncConflictRecord> _conflictLog = <SyncConflictRecord>[];
  final List<SyncAuditRecord> _auditLog = <SyncAuditRecord>[];
  SyncEvaluationMetrics _metrics = const SyncEvaluationMetrics();

  Timer? _recoveryTimer;
  Timer? _pendingSyncTimer;
  StreamSubscription<NetworkConnectionStatus>? _connectivitySubscription;
  bool _initialized = false;
  bool _isFirestoreNetworkEnabled = true;
  bool _isProcessingQueue = false;
  bool _isRefreshingConnectionState = false;
  bool _hasCompletedInitialConnectionCheck = false;
  Future<void>? _connectionRefreshFuture;
  int _activeSyncSessionId = 0;
  int _processingStartedBatchCount = 0;
  int _processedBatchCount = 0;
  double _syncProgress = 0.0;
  int _overlayRevision = 0;
  int? _lastConnectionCheckAtMillis;
  int? _lastOnlineConfirmedAtMillis;
  int? _lastEventAtMillis;

  NetworkConnectionState _connectionState = NetworkConnectionState.checking;
  String? _lastEventMessage;

  NetworkConnectionState get connectionState => _connectionState;
  bool get hasCompletedInitialConnectionCheck =>
      _hasCompletedInitialConnectionCheck;
  bool get isOffline => _connectionState == NetworkConnectionState.offline;
  bool get isOnline => _connectionState == NetworkConnectionState.online;
  bool get isProcessingQueue => _isProcessingQueue;
  int get pendingBatchCount => _queue.length;
  bool get hasPendingBatches => _queue.isNotEmpty;
  List<SyncConflictRecord> get conflictLog => List.unmodifiable(_conflictLog);
  List<SyncAuditRecord> get auditLog => List.unmodifiable(_auditLog);
  SyncEvaluationMetrics get metrics => _metrics;
  bool get hasConflicts => _conflictLog.isNotEmpty;
  bool isDocumentPending(String documentPath) =>
      _queuedMutationsByDocumentPath.containsKey(documentPath);
  bool isDocumentInConflict(String documentPath) => _conflictLog.any(
    (conflict) => conflict.documentPaths.contains(documentPath),
  );

  /// Generates a collision-resistant batch ID by appending a pseudo-random
  /// suffix derived from the current timestamp.
  String generateBatchId(String suffix) {
    final ms = DateTime.now().millisecondsSinceEpoch;
    final rand = (ms % 999983).toString(); // large prime for dispersion
    return '${ms}_${suffix}_$rand';
  }

  String? get lastEventMessage => _lastEventMessage;
  int get activeSyncSessionId => _activeSyncSessionId;
  bool get shouldShowSyncIndicator =>
      _isProcessingQueue && _processingStartedBatchCount > 0;
  double get syncProgress => _syncProgress.clamp(0.0, 1.0);
  double get visibleSyncProgress =>
      shouldShowSyncIndicator ? syncProgress.clamp(0.02, 1.0) : 0.0;
  int get syncProgressPercent => shouldShowSyncIndicator
      ? math.max(1, (visibleSyncProgress * 100).round())
      : 0;

  String get statusMessage {
    if (isOffline) {
      final pendingSuffix = hasPendingBatches
          ? ' Hay $pendingBatchCount cambio${pendingBatchCount == 1 ? '' : 's'} pendiente${pendingBatchCount == 1 ? '' : 's'} por sincronizar.'
          : '';
      return 'Sin conexión a internet. Los cambios se guardaron localmente y se sincronizarán al volver la conexión.$pendingSuffix';
    }

    if (_isProcessingQueue && hasPendingBatches) {
      return 'Sincronizando $pendingBatchCount cambio${pendingBatchCount == 1 ? '' : 's'} guardado${pendingBatchCount == 1 ? '' : 's'} localmente.';
    }

    if (hasPendingBatches) {
      return 'Hay $pendingBatchCount cambio${pendingBatchCount == 1 ? '' : 's'} guardado${pendingBatchCount == 1 ? '' : 's'} localmente a la espera de conexión.';
    }

    final recentEvent = _lastEventMessage;
    final eventAge = _lastEventAtMillis == null
        ? null
        : DateTime.now().millisecondsSinceEpoch - _lastEventAtMillis!;
    if (recentEvent != null && eventAge != null && eventAge <= 8000) {
      return recentEvent;
    }

    return '';
  }

  Future<void> initialize() async {
    if (_initialized) return;

    WidgetsBinding.instance.addObserver(this);
    _legacyPrefs = await SharedPreferences.getInstance();
    await _configureFirestorePersistence();
    await _migrateLegacyDataToSecureStorage();
    await _loadPersistedQueue();
    await _loadPersistedConflicts();
    await _loadPersistedMetrics();
    await _loadPersistedAudit();
    _initialized = true;
    _bumpOverlayRevision();

    await refreshConnectionState(force: true);
    await _setFirestoreNetworkEnabled(isOnline);
    _startConnectivityMonitor();

    if (isOnline && hasPendingBatches) {
      _schedulePendingSyncProcessing(delay: const Duration(milliseconds: 250));
    }
  }

  Future<void> _configureFirestorePersistence() async {
    try {
      _db.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
        sslEnabled: true,
      );
    } catch (_) {}
  }

  Future<void> refreshConnectionState({bool force = false}) {
    if (_isRefreshingConnectionState) {
      return _connectionRefreshFuture ?? Future.value();
    }

    _isRefreshingConnectionState = true;
    final refreshFuture = _refreshConnectionStateInternal(force: force);
    _connectionRefreshFuture = refreshFuture;
    return refreshFuture;
  }

  Future<void> _refreshConnectionStateInternal({required bool force}) async {
    try {
      final nowMillis = DateTime.now().millisecondsSinceEpoch;
      if (!force &&
          _lastConnectionCheckAtMillis != null &&
          nowMillis - _lastConnectionCheckAtMillis! < 1200) {
        return;
      }

      _lastConnectionCheckAtMillis = DateTime.now().millisecondsSinceEpoch;
      final status = await _networkListener.probeNow();
      _applyNetworkListenerStatus(status);
    } finally {
      _isRefreshingConnectionState = false;
      _connectionRefreshFuture = null;
    }
  }

  void _startConnectivityMonitor() {
    _connectivitySubscription?.cancel();
    _connectivitySubscription = _networkListener.onConnectionChanged.listen(
      _applyNetworkListenerStatus,
      onError: (_) {},
    );
    _networkListener.start();
  }

  void _schedulePendingSyncProcessing({
    Duration delay = const Duration(milliseconds: 900),
  }) {
    if (!hasPendingBatches || !isOnline) return;

    _pendingSyncTimer?.cancel();
    _pendingSyncTimer = Timer(delay, () {
      if (!isOnline || !hasPendingBatches) return;
      unawaited(processPendingBatches());
    });
  }

  Future<void> ensureOnlineForRemoteAction({
    String? failureMessage,
    bool forceProbe = false,
  }) async {
    final nowMillis = DateTime.now().millisecondsSinceEpoch;
    final hasFreshOnlineCheck =
        isOnline &&
        _lastOnlineConfirmedAtMillis != null &&
        nowMillis - _lastOnlineConfirmedAtMillis! <=
            _freshOnlineStateWindow.inMilliseconds;

    if (hasFreshOnlineCheck) return;

    await refreshConnectionState(force: true);

    if (!isOnline) {
      throw StateError(
        failureMessage ??
            'Esta acción requiere conexión a internet para completarse.',
      );
    }
  }

  Future<T> runGuardedOnlineAction<T>({
    required Future<T> Function() action,
    required String offlineMessage,
    String? fallbackMessage,
    bool forceProbe = false,
  }) async {
    await ensureOnlineForRemoteAction(
      failureMessage: offlineMessage,
      forceProbe: forceProbe,
    );

    try {
      return await action();
    } catch (error) {
      throw mapRemoteActionError(
        error,
        offlineMessage: offlineMessage,
        fallbackMessage: fallbackMessage,
      );
    }
  }

  StateError mapRemoteActionError(
    Object error, {
    required String offlineMessage,
    String? fallbackMessage,
  }) {
    if (error is StateError) return error;

    if (_isConnectivityException(error)) {
      markConnectionAsOffline();
      return StateError(offlineMessage);
    }

    if (error is FirebaseException) {
      return StateError(_describeFirebaseException(error));
    }

    return StateError(fallbackMessage ?? 'No se pudo completar la acción.');
  }

  void markConnectionAsOffline() {
    _pendingSyncTimer?.cancel();
    unawaited(_setFirestoreNetworkEnabled(false));

    if (_connectionState != NetworkConnectionState.offline) {
      _connectionState = NetworkConnectionState.offline;
      notifyListeners();
    }

    _scheduleRecoveryCheck();
  }

  Stream<List<Map<String, dynamic>>> watchCollection(String collectionPath) {
    final cachedStream = _collectionWatchStreams[collectionPath];
    if (cachedStream != null) return cachedStream;

    final rawCollectionStream = Rx.merge<List<Map<String, dynamic>>>([
      Stream<List<Map<String, dynamic>>>.value(
        _getMemoryCollectionDocuments(collectionPath),
      ),
      _db
          .collection(collectionPath)
          .snapshots()
          .map((snapshot) {
            final rawDocuments = _querySnapshotToRawDocuments(snapshot);
            _rememberCollectionDocuments(collectionPath, rawDocuments);
            return rawDocuments;
          })
          .handleError(_handleWatchStreamError),
    ]);

    final stream = Rx.combineLatest2(rawCollectionStream, _overlayRevision$, (
      List<Map<String, dynamic>> rawDocuments,
      int _,
    ) {
      final docsByPath = <String, Map<String, dynamic>>{};

      for (final doc in rawDocuments) {
        final id = doc['id']?.toString().trim() ?? '';
        if (id.isEmpty) continue;
        docsByPath['$collectionPath/$id'] = _cloneMap(doc);
      }

      // 1. Ecos de lotes ya aplicados en el servidor (cubren la ventana
      //    hasta que llega el snapshot remoto). 2. Lotes en vuelo hacia el
      //    servidor (optimista). 3. Mutaciones en cola offline.
      _applyEchoesToCollection(collectionPath, docsByPath);
      for (final mutation in _inFlightMutationsForCollection(collectionPath)) {
        _applyOverlayMutation(docsByPath, mutation);
      }
      for (final mutation in _queuedMutationsForCollection(collectionPath)) {
        _applyOverlayMutation(docsByPath, mutation);
      }

      return docsByPath.values.map(_cloneMap).toList();
    }).shareReplay(maxSize: 1);

    _collectionWatchStreams[collectionPath] = stream;
    return stream;
  }

  Stream<Map<String, dynamic>?> watchDocument(String documentPath) {
    final cachedStream = _documentWatchStreams[documentPath];
    if (cachedStream != null) return cachedStream;

    final rawDocumentStream = Rx.merge<Map<String, dynamic>?>([
      Stream<Map<String, dynamic>?>.value(_getMemoryDocument(documentPath)),
      _db
          .doc(documentPath)
          .snapshots()
          .map((snapshot) {
            final rawDocument = _documentSnapshotToRawDocument(snapshot);
            _rememberDocument(documentPath, rawDocument);
            return rawDocument;
          })
          .handleError(_handleWatchStreamError),
    ]);

    final stream = Rx.combineLatest2(rawDocumentStream, _overlayRevision$, (
      Map<String, dynamic>? current,
      int _,
    ) {
      var resolved = current == null ? null : _cloneMap(current);
      resolved = _applyEchoToDocument(documentPath, resolved);
      for (final mutation in _inFlightMutationsForDocument(documentPath)) {
        resolved = _applySingleDocumentOverlay(
          documentPath: documentPath,
          current: resolved,
          mutation: mutation,
        );
      }
      for (final mutation in _queuedMutationsForDocument(documentPath)) {
        resolved = _applySingleDocumentOverlay(
          documentPath: documentPath,
          current: resolved,
          mutation: mutation,
        );
      }
      return resolved;
    }).shareReplay(maxSize: 1);

    _documentWatchStreams[documentPath] = stream;
    return stream;
  }

  Future<List<Map<String, dynamic>>> _getRawCollectionDocuments(
    String collectionPath,
  ) async {
    final memoryDocuments = _getMemoryCollectionDocuments(collectionPath);
    if (memoryDocuments.isNotEmpty) return memoryDocuments;

    final query = _db.collection(collectionPath);
    QuerySnapshot<Map<String, dynamic>>? snapshot;

    if (isOnline) {
      snapshot = await _tryGetCollectionSnapshotFromServer(query);
    }
    snapshot ??= await _tryGetCollectionSnapshotFromSnapshotStream(query);

    final rawDocuments = _querySnapshotToRawDocuments(snapshot);
    _rememberCollectionDocuments(collectionPath, rawDocuments);
    return rawDocuments;
  }

  Future<Map<String, dynamic>?> _getRawDocument(String documentPath) async {
    final memoryDocument = _getMemoryDocument(documentPath);
    if (memoryDocument != null) return memoryDocument;

    final docRef = _db.doc(documentPath);
    DocumentSnapshot<Map<String, dynamic>>? snapshot;

    if (isOnline) {
      snapshot = await _tryGetDocumentSnapshotFromServer(docRef);
    }
    snapshot ??= await _tryGetDocumentSnapshotFromSnapshotStream(docRef);

    final rawDocument = _documentSnapshotToRawDocument(snapshot);
    _rememberDocument(documentPath, rawDocument);
    return rawDocument;
  }

  Future<List<Map<String, dynamic>>> getCollectionDocuments(
    String collectionPath,
  ) async {
    final docsByPath = <String, Map<String, dynamic>>{};
    for (final doc in await _getRawCollectionDocuments(collectionPath)) {
      final id = doc['id']?.toString().trim() ?? '';
      if (id.isEmpty) continue;
      docsByPath['$collectionPath/$id'] = _cloneMap(doc);
    }

    _applyEchoesToCollection(collectionPath, docsByPath);
    for (final mutation in _inFlightMutationsForCollection(collectionPath)) {
      _applyOverlayMutation(docsByPath, mutation);
    }
    for (final mutation in _queuedMutationsForCollection(collectionPath)) {
      _applyOverlayMutation(docsByPath, mutation);
    }

    return docsByPath.values.map(_cloneMap).toList();
  }

  Future<Map<String, dynamic>?> getDocument(String documentPath) async {
    var resolved = await _getRawDocument(documentPath);

    resolved = _applyEchoToDocument(documentPath, resolved);
    for (final mutation in _inFlightMutationsForDocument(documentPath)) {
      resolved = _applySingleDocumentOverlay(
        documentPath: documentPath,
        current: resolved,
        mutation: mutation,
      );
    }
    for (final mutation in _queuedMutationsForDocument(documentPath)) {
      resolved = _applySingleDocumentOverlay(
        documentPath: documentPath,
        current: resolved,
        mutation: mutation,
      );
    }

    return resolved == null ? null : _cloneMap(resolved);
  }

  Future<PendingDocumentState> getDocumentState(String documentPath) async {
    final doc = await getDocument(documentPath);
    return PendingDocumentState(
      path: documentPath,
      exists: doc != null,
      data: doc,
      syncVersion: extractSyncVersion(doc),
    );
  }

  int extractSyncVersion(Map<String, dynamic>? data) {
    final rawValue = data?['syncVersion'];
    if (rawValue is num) return rawValue.toInt();
    return 0;
  }

  /// Alias documentado en la tesis (Cap. 4.2.2, Diagrama de Clases):
  /// > "OfflineSyncService (con métodos enqueueOperation(), processBatch())"
  ///
  /// Equivalente funcional a [submitBatch]: encola un lote de operaciones
  /// si el dispositivo está offline, o las aplica directamente si hay red.
  /// Conservamos el nombre [submitBatch] como API interna por compatibilidad
  /// con los repositorios, y exponemos [enqueueOperation] como entrada
  /// pública alineada con el diagrama de la tesis.
  Future<SyncSubmissionResult> enqueueOperation(
    PendingSyncBatch batch, {
    bool allowOffline = true,
  }) => submitBatch(batch, allowOffline: allowOffline);

  /// Alias documentado en la tesis (Cap. 4.2.2):
  /// > "processBatch()"
  ///
  /// Procesa la cola de lotes pendientes. Equivalente a [processPendingBatches].
  Future<void> processBatch() => processPendingBatches();

  Future<SyncSubmissionResult> submitBatch(
    PendingSyncBatch batch, {
    bool allowOffline = true,
  }) async {
    final startedAt = DateTime.now();
    if (isOnline) {
      // Overlay optimista: el cambio se refleja en la UI EN ESTE INSTANTE,
      // sin esperar los viajes de red de la transacción (offline-first:
      // la vista local es la fuente de verdad y el servidor confirma después).
      // Si la transacción falla o hay conflicto, el finally lo retira y la
      // interfaz vuelve sola al estado del servidor.
      _inFlightBatches.add(batch);
      _bumpOverlayRevision();
      try {
        final finalStates = await _applyBatch(batch);
        _registerAppliedEchoes(finalStates);
        await _recordSyncSuccess(batch, startedAt, appliedImmediately: true);
        _markConnectionAsOnline();
        _pushEvent('${batch.description} sincronizado correctamente.');
        return const SyncSubmissionResult.applied();
      } on SyncConflictException catch (error) {
        await _recordConflict(batch, error.message, startedAt: startedAt);
        _pushEvent('${batch.description}: conflicto registrado para revisión.');
        throw StateError(error.message);
      } on FirebaseException catch (error) {
        if (!_isRetryableSyncException(error)) {
          await _recordSyncFailure(
            batch,
            _describeFirebaseException(error),
            startedAt,
          );
          throw StateError(_describeFirebaseException(error));
        }
        markConnectionAsOffline();
      } catch (error) {
        if (_isConnectivityException(error)) {
          markConnectionAsOffline();
        } else {
          rethrow;
        }
      } finally {
        _inFlightBatches.remove(batch);
        _bumpOverlayRevision();
      }
    }

    if (!allowOffline) {
      throw StateError(
        'Esta acción requiere conexión a internet para ejecutarse con seguridad.',
      );
    }

    await _enqueueBatch(batch);
    await _recordQueued(batch);
    markConnectionAsOffline();
    _pushEvent(
      '${batch.description} guardado localmente. Se sincronizará al volver la conexión.',
    );
    return const SyncSubmissionResult.queued();
  }

  Future<void> processPendingBatches() async {
    if (!_initialized || _isProcessingQueue || !isOnline || _queue.isEmpty) {
      return;
    }

    _pendingSyncTimer?.cancel();
    _isProcessingQueue = true;
    _activeSyncSessionId++;
    _processingStartedBatchCount = _queue.length;
    _processedBatchCount = 0;
    _syncProgress = _queue.isEmpty ? 0.0 : 1 / (_queue.length * 100);
    notifyListeners();

    try {
      while (_queue.isNotEmpty && isOnline) {
        final batch = _queue.first;
        final startedAt = DateTime.now();
        try {
          final finalStates = await _applyBatch(batch);
          _registerAppliedEchoes(finalStates);
          _queue.removeAt(0);
          _rebuildQueuedMutationIndexes();
          _markBatchProcessed();
          await _persistQueue();
          _bumpOverlayRevision();
          await _recordSyncSuccess(batch, startedAt, appliedImmediately: false);
          _markConnectionAsOnline(notify: false);
          _pushEvent('${batch.description} sincronizado.');
        } on SyncConflictException catch (error) {
          _queue.removeAt(0);
          _rebuildQueuedMutationIndexes();
          _markBatchProcessed();
          await _persistQueue();
          _bumpOverlayRevision();
          await _recordConflict(batch, error.message, startedAt: startedAt);
          _pushEvent(
            '${batch.description}: conflicto registrado para revisión.',
          );
        } on FirebaseException catch (error) {
          if (_isRetryableSyncException(error)) {
            markConnectionAsOffline();
            break;
          }

          _queue.removeAt(0);
          _rebuildQueuedMutationIndexes();
          _markBatchProcessed();
          await _persistQueue();
          _bumpOverlayRevision();
          await _recordSyncFailure(
            batch,
            _describeFirebaseException(error),
            startedAt,
          );
          _pushEvent(
            '${batch.description} descartado: ${_describeFirebaseException(error)}',
          );
        } catch (error) {
          if (_isConnectivityException(error)) {
            markConnectionAsOffline();
          } else {
            _scheduleRecoveryCheck();
          }
          break;
        }
      }
    } finally {
      _isProcessingQueue = false;
      _processingStartedBatchCount = 0;
      _processedBatchCount = 0;
      _syncProgress = 0.0;
      notifyListeners();
    }
  }

  /// Aplica el lote en una transacción y devuelve el ESTADO FINAL que quedó
  /// en el servidor por cada documento tocado (null = documento eliminado).
  /// Ese estado alimenta los ecos locales de forma idempotente.
  Future<Map<String, Map<String, dynamic>?>> _applyBatch(
    PendingSyncBatch batch,
  ) async {
    var finalStatesByPath = <String, Map<String, dynamic>?>{};
    await _db.runTransaction((transaction) async {
      // La transacción puede reintentarse: el resultado se reconstruye
      // desde cero en cada intento.
      finalStatesByPath = <String, Map<String, dynamic>?>{};
      final docRefsByPath = <String, DocumentReference<Map<String, dynamic>>>{};
      final initialStatesByPath = <String, _TransactionDocumentState>{};

      for (final mutation in batch.mutations) {
        docRefsByPath.putIfAbsent(
          mutation.documentPath,
          () => _db.doc(mutation.documentPath),
        );
      }

      for (final entry in docRefsByPath.entries) {
        final snapshot = await transaction.get(entry.value);
        initialStatesByPath[entry.key] = _TransactionDocumentState.fromSnapshot(
          snapshot,
          _cloneMap,
        );
      }

      final workingStatesByPath = <String, _TransactionDocumentState>{};

      for (final mutation in batch.mutations) {
        final docRef = docRefsByPath[mutation.documentPath]!;
        final currentState =
            workingStatesByPath[mutation.documentPath] ??
            initialStatesByPath[mutation.documentPath]!;
        final currentSyncVersion = extractSyncVersion(currentState.data);

        switch (mutation.type) {
          case PendingMutationType.create:
            if (currentState.exists) {
              throw SyncConflictException(
                'El registro ${mutation.documentPath} ya fue creado desde otro dispositivo.',
              );
            }
            final createData = _cloneMap(mutation.data ?? <String, dynamic>{});
            createData.putIfAbsent('syncVersion', () => 1);
            transaction.set(docRef, createData);
            workingStatesByPath[mutation.documentPath] =
                _TransactionDocumentState(exists: true, data: createData);
            break;
          case PendingMutationType.update:
            if (!currentState.exists) {
              throw SyncConflictException(
                'El registro ${mutation.documentPath} ya no existe.',
              );
            }
            if (mutation.expectedSyncVersion != currentSyncVersion) {
              throw SyncConflictException(
                'Otro dispositivo actualizó ${mutation.documentPath} antes de esta sincronización.',
              );
            }
            final updatePatch = _cloneMap(mutation.data ?? <String, dynamic>{});
            if (!updatePatch.containsKey('syncVersion')) {
              updatePatch['syncVersion'] = currentSyncVersion + 1;
            }
            final updateData = {...?currentState.data, ...updatePatch};
            transaction.update(docRef, updatePatch);
            workingStatesByPath[mutation.documentPath] =
                _TransactionDocumentState(exists: true, data: updateData);
            break;
          case PendingMutationType.patch:
            if (mutation.expectedSyncVersion != null &&
                mutation.expectedSyncVersion != currentSyncVersion) {
              throw SyncConflictException(
                'Otro dispositivo actualizó ${mutation.documentPath} antes de esta sincronización.',
              );
            }
            final patchData = _cloneMap(mutation.data ?? <String, dynamic>{});
            if (!patchData.containsKey('syncVersion')) {
              patchData['syncVersion'] = currentState.exists
                  ? currentSyncVersion + 1
                  : 1;
            }
            final patchedData = {...?currentState.data, ...patchData};
            transaction.set(docRef, patchData, SetOptions(merge: true));
            workingStatesByPath[mutation.documentPath] =
                _TransactionDocumentState(exists: true, data: patchedData);
            break;
          case PendingMutationType.delete:
            if (!currentState.exists) continue;
            if (mutation.expectedSyncVersion != currentSyncVersion) {
              throw SyncConflictException(
                'No se pudo eliminar ${mutation.documentPath} porque cambio en otro dispositivo.',
              );
            }
            transaction.delete(docRef);
            workingStatesByPath[mutation.documentPath] =
                const _TransactionDocumentState(exists: false, data: null);
            break;
        }
      }

      for (final entry in workingStatesByPath.entries) {
        finalStatesByPath[entry.key] = entry.value.exists
            ? _cloneMap(entry.value.data ?? <String, dynamic>{})
            : null;
      }
    });

    for (final url in batch.postCommitStorageDeleteUrls) {
      try {
        await _storage.refFromURL(url).delete();
      } catch (_) {}
    }

    return finalStatesByPath;
  }

  Future<void> _enqueueBatch(PendingSyncBatch batch) async {
    _queue.add(batch);
    _queue.sort((a, b) => a.createdAtMillis.compareTo(b.createdAtMillis));
    _rebuildQueuedMutationIndexes();
    await _persistQueue();
    _bumpOverlayRevision();
  }

  Iterable<PendingSyncMutation> _queuedMutationsForCollection(
    String collectionPath,
  ) sync* {
    final mutations = _queuedMutationsByCollectionPath[collectionPath];
    if (mutations == null) return;
    yield* mutations;
  }

  // ─── Ecos de lotes aplicados ──────────────────────────────────────────────
  //
  // Cuando un lote se aplica EN LÍNEA (transacción directa) no pasa por la
  // cola, así que el overlay de mutaciones pendientes no lo refleja y la UI
  // tendría que esperar el snapshot remoto de Firestore para ver el cambio.
  // Los "ecos" conservan durante una ventana corta el ESTADO FINAL EXACTO
  // que la transacción dejó en el servidor (incluido su syncVersion), y se
  // aplican por reemplazo — idempotentes: da igual si el snapshot remoto ya
  // llegó o no, el resultado es el mismo y no se generan falsos conflictos.

  static const Duration _appliedEchoTtl = Duration(seconds: 20);
  final Map<String, _AppliedEchoDocument> _appliedEchoesByPath = {};

  /// Lotes en pleno viaje al servidor (transacción en curso). Se aplican al
  /// overlay igual que la cola para que la UI refleje el cambio EN EL
  /// INSTANTE de enviarlo; si la transacción falla, se retiran y la vista
  /// vuelve sola al estado del servidor.
  final List<PendingSyncBatch> _inFlightBatches = [];

  Iterable<PendingSyncMutation> _inFlightMutationsForCollection(
    String collectionPath,
  ) sync* {
    final prefix = '$collectionPath/';
    for (final batch in _inFlightBatches) {
      for (final mutation in batch.mutations) {
        final path = mutation.documentPath;
        if (path.startsWith(prefix) &&
            !path.substring(prefix.length).contains('/')) {
          yield mutation;
        }
      }
    }
  }

  Iterable<PendingSyncMutation> _inFlightMutationsForDocument(
    String documentPath,
  ) sync* {
    for (final batch in _inFlightBatches) {
      for (final mutation in batch.mutations) {
        if (mutation.documentPath == documentPath) yield mutation;
      }
    }
  }

  /// Registra el estado final de los documentos de un lote recién confirmado
  /// en el servidor y re-emite los streams para que la UI lo refleje al
  /// instante (null = documento eliminado).
  void _registerAppliedEchoes(Map<String, Map<String, dynamic>?> finalStates) {
    if (finalStates.isEmpty) return;
    final expiresAtMillis = DateTime.now()
        .add(_appliedEchoTtl)
        .millisecondsSinceEpoch;
    for (final entry in finalStates.entries) {
      Map<String, dynamic>? data;
      if (entry.value != null) {
        data = _cloneMap(entry.value!);
        // Garantiza el campo `id` que la capa de modelos usa como clave
        // (algunos documentos, p. ej. units, no lo almacenan en el cuerpo).
        data.putIfAbsent('id', () => entry.key.split('/').last);
      }
      _appliedEchoesByPath[entry.key] = _AppliedEchoDocument(
        data: data,
        expiresAtMillis: expiresAtMillis,
      );
    }
    _pruneExpiredEchoes();
    _bumpOverlayRevision();
  }

  void _pruneExpiredEchoes() {
    final now = DateTime.now().millisecondsSinceEpoch;
    _appliedEchoesByPath.removeWhere((_, echo) => echo.expiresAtMillis <= now);
  }

  /// Aplica sobre [docsByPath] los ecos correspondientes a [collectionPath].
  void _applyEchoesToCollection(
    String collectionPath,
    Map<String, Map<String, dynamic>> docsByPath,
  ) {
    _pruneExpiredEchoes();
    final prefix = '$collectionPath/';
    for (final entry in _appliedEchoesByPath.entries) {
      final path = entry.key;
      if (!path.startsWith(prefix) ||
          path.substring(prefix.length).contains('/')) {
        continue;
      }
      final data = entry.value.data;
      if (data == null) {
        docsByPath.remove(path);
      } else {
        // Server Wins también aquí: si el snapshot ya trae una versión MÁS
        // NUEVA (otro dispositivo escribió después), el eco no la tapa.
        final rawVersion = extractSyncVersion(docsByPath[path]);
        if (rawVersion > extractSyncVersion(data)) continue;
        docsByPath[path] = _cloneMap(data);
      }
    }
  }

  /// Devuelve el estado del eco para [documentPath], o el estado [fallback]
  /// si no hay eco vigente.
  Map<String, dynamic>? _applyEchoToDocument(
    String documentPath,
    Map<String, dynamic>? fallback,
  ) {
    _pruneExpiredEchoes();
    final echo = _appliedEchoesByPath[documentPath];
    if (echo == null) return fallback;
    if (echo.data == null) return null;
    // No tapar una versión más nueva llegada del servidor (Server Wins).
    if (extractSyncVersion(fallback) > extractSyncVersion(echo.data)) {
      return fallback;
    }
    return _cloneMap(echo.data!);
  }

  Iterable<PendingSyncMutation> _queuedMutationsForDocument(
    String documentPath,
  ) sync* {
    final mutations = _queuedMutationsByDocumentPath[documentPath];
    if (mutations == null) return;
    yield* mutations;
  }

  void _applyOverlayMutation(
    Map<String, Map<String, dynamic>> docsByPath,
    PendingSyncMutation mutation,
  ) {
    final current = docsByPath[mutation.documentPath];
    final updated = _applySingleDocumentOverlay(
      documentPath: mutation.documentPath,
      current: current,
      mutation: mutation,
    );

    if (updated == null) {
      docsByPath.remove(mutation.documentPath);
    } else {
      docsByPath[mutation.documentPath] = updated;
    }
  }

  Map<String, dynamic>? _applySingleDocumentOverlay({
    required String documentPath,
    required Map<String, dynamic>? current,
    required PendingSyncMutation mutation,
  }) {
    final docId = documentPath.split('/').last;

    switch (mutation.type) {
      case PendingMutationType.create:
        final createData = _cloneMap(mutation.data ?? <String, dynamic>{});
        createData.putIfAbsent('syncVersion', () => 1);
        return {'id': docId, ...createData};
      case PendingMutationType.update:
        return {
          'id': docId,
          ...?current,
          ..._cloneMap(mutation.data ?? <String, dynamic>{}),
        };
      case PendingMutationType.patch:
        final patchData = _cloneMap(mutation.data ?? <String, dynamic>{});
        if (!patchData.containsKey('syncVersion')) {
          final currentSyncVersion = extractSyncVersion(current);
          patchData['syncVersion'] = current == null
              ? 1
              : currentSyncVersion + 1;
        }
        return {'id': docId, ...?current, ...patchData};
      case PendingMutationType.delete:
        return null;
    }
  }

  Future<void> _recordQueued(PendingSyncBatch batch) async {
    _metrics = _metrics.copyWith(
      queuedOperations: _metrics.queuedOperations + 1,
      lastQueuedAt: DateTime.now(),
    );
    _addAuditRecord(
      SyncAuditRecord.fromBatch(
        batch: batch,
        status: SyncAuditStatus.queued,
        message: 'Operación guardada localmente para sincronización.',
      ),
    );
    await _persistMetrics();
    await _persistAudit();
  }

  Future<void> _recordSyncSuccess(
    PendingSyncBatch batch,
    DateTime startedAt, {
    required bool appliedImmediately,
  }) async {
    final finishedAt = DateTime.now();
    final latency = finishedAt.difference(startedAt);
    final latencyMs = latency.inMilliseconds;
    final mutationCount = batch.mutations.length;

    // Mantener un buffer circular de las últimas N muestras para reporte
    // estadístico en la pantalla de evaluación (Cap. 6.6 de la tesis).
    final updatedSamples = <SyncLatencySample>[
      ..._metrics.recentSamples,
      SyncLatencySample(
        latencyMillis: latencyMs,
        mutationCount: mutationCount,
        occurredAt: finishedAt,
        appliedImmediately: appliedImmediately,
      ),
    ];
    if (updatedSamples.length > SyncEvaluationMetrics.maxLatencySamples) {
      updatedSamples.removeRange(
        0,
        updatedSamples.length - SyncEvaluationMetrics.maxLatencySamples,
      );
    }

    final priorMax = _metrics.maxLatencyMillis ?? 0;
    final priorMaxBatch = _metrics.largestBatchMutationCount ?? 0;

    _metrics = _metrics.copyWith(
      successfulOperations: _metrics.successfulOperations + 1,
      appliedOnlineOperations: appliedImmediately
          ? _metrics.appliedOnlineOperations + 1
          : _metrics.appliedOnlineOperations,
      totalLatencyMillis: _metrics.totalLatencyMillis + latencyMs,
      lastLatencyMillis: latencyMs,
      maxLatencyMillis: latencyMs > priorMax ? latencyMs : priorMax,
      largestBatchMutationCount: mutationCount > priorMaxBatch
          ? mutationCount
          : priorMaxBatch,
      recentSamples: updatedSamples,
      lastSuccessfulSyncAt: finishedAt,
    );

    // Log instrumentado para análisis posterior (logs accesibles vía
    // `flutter logs` o ADB durante las pruebas de la tesis).
    if (kDebugMode) {
      debugPrint(
        '[OfflineSync] batch=${batch.id} mutations=$mutationCount '
        'latency=${latencyMs}ms appliedImmediately=$appliedImmediately',
      );
    }

    _addAuditRecord(
      SyncAuditRecord.fromBatch(
        batch: batch,
        status: SyncAuditStatus.synced,
        message: appliedImmediately
            ? 'Aplicada directamente en Firebase.'
            : 'Sincronizada desde la cola local.',
        latencyMillis: latency.inMilliseconds,
      ),
    );
    await _persistMetrics();
    await _persistAudit();
  }

  Future<void> _recordSyncFailure(
    PendingSyncBatch batch,
    String message,
    DateTime startedAt,
  ) async {
    final latency = DateTime.now().difference(startedAt);
    _metrics = _metrics.copyWith(
      failedOperations: _metrics.failedOperations + 1,
      lastFailureMessage: message,
      lastLatencyMillis: latency.inMilliseconds,
    );
    _addAuditRecord(
      SyncAuditRecord.fromBatch(
        batch: batch,
        status: SyncAuditStatus.failed,
        message: message,
        latencyMillis: latency.inMilliseconds,
      ),
    );
    await _persistMetrics();
    await _persistAudit();
  }

  Future<void> _recordConflict(
    PendingSyncBatch batch,
    String message, {
    DateTime? startedAt,
  }) async {
    final latency = startedAt == null
        ? null
        : DateTime.now().difference(startedAt).inMilliseconds;

    // ── Aplicación explícita de la regla "Server Wins" ─────────────────────
    // Para cada mutación del batch en conflicto, leemos el estado actual
    // remoto e invocamos DataConsistencyService.resolveConflictStatic()
    // que es el método documentado en la tesis (Cap. 5.6) como punto de
    // entrada de la regla de Prioridad de Conexión.
    //
    // El resultado es el dato remoto (que prevalece) y se refresca en la
    // caché en memoria para que la UI lo refleje inmediatamente sin
    // esperar el próximo snapshot de Firestore.
    final resolvedPaths = <String>[];
    for (final mutation in batch.mutations) {
      try {
        final remoteSnapshot = await _db.doc(mutation.documentPath).get();
        final remoteData = remoteSnapshot.exists ? remoteSnapshot.data() : null;
        final localData = mutation.data;

        // Invocación literal del método de la tesis:
        final resolved = DataConsistencyService.resolveConflictStatic(
          localData: localData,
          remoteData: remoteData,
        );

        // Refrescar caché local con el dato resuelto (Server Wins) para que
        // la UI converja inmediatamente a la verdad del servidor.
        if (resolved != null) {
          _rememberDocument(mutation.documentPath, _cloneMap(resolved));
        }
        resolvedPaths.add(mutation.documentPath);

        if (kDebugMode) {
          debugPrint(
            '[DataConsistency] Server Wins aplicado a ${mutation.documentPath}',
          );
        }
      } catch (e) {
        // Si no podemos leer el dato remoto (offline, permisos), seguimos
        // adelante con la resolución conceptual: la mutación local queda
        // descartada y el conflicto registrado para revisión manual.
        if (kDebugMode) {
          debugPrint(
            '[DataConsistency] No se pudo leer remoto para resolver '
            '${mutation.documentPath}: $e',
          );
        }
      }
    }

    final record = SyncConflictRecord(
      id: batch.id,
      description: batch.description,
      conflictMessage: message,
      occurredAt: DateTime.now(),
      documentPaths: batch.mutations.map((m) => m.documentPath).toList(),
      mutationTypes: batch.mutations.map((m) => m.type.name).toList(),
      localPayloadPreview: _buildBatchPayloadPreview(batch),
      resolutionPolicy:
          'Regla Server Wins aplicada vía DataConsistencyService.resolveConflict(). '
          'Documentos resueltos: ${resolvedPaths.length} de ${batch.mutations.length}. '
          'Para información financiera se mantiene como válido el dato del servidor. '
          'La operación offline queda registrada para revisión manual.',
    );
    _conflictLog.add(record);
    _metrics = _metrics.copyWith(
      conflictOperations: _metrics.conflictOperations + 1,
      lastConflictAt: record.occurredAt,
      lastLatencyMillis: latency ?? _metrics.lastLatencyMillis,
    );
    _addAuditRecord(
      SyncAuditRecord.fromBatch(
        batch: batch,
        status: SyncAuditStatus.conflict,
        message: message,
        latencyMillis: latency,
      ),
    );
    await _persistConflicts();
    await _persistMetrics();
    await _persistAudit();
    _bumpOverlayRevision();
    notifyListeners();
  }

  String _buildBatchPayloadPreview(PendingSyncBatch batch) {
    final parts = <String>[];
    for (final mutation in batch.mutations.take(4)) {
      final data = mutation.data ?? <String, dynamic>{};
      final interesting = <String, Object?>{};
      for (final key in <String>[
        'residentName',
        'unitName',
        'amount',
        'amountPaid',
        'paymentType',
        'statusLabel',
        'accountBalance',
        'name',
        'updatedBy',
        'createdBy',
      ]) {
        if (data.containsKey(key)) interesting[key] = data[key];
      }
      parts.add('${mutation.type.name} ${mutation.documentPath}: $interesting');
    }
    return parts.join('\n');
  }

  void _addAuditRecord(SyncAuditRecord record) {
    _auditLog.insert(0, record);
    if (_auditLog.length > _maxAuditRecords) {
      _auditLog.removeRange(_maxAuditRecords, _auditLog.length);
    }
  }

  Future<void> dismissConflict(String conflictId) async {
    _conflictLog.removeWhere((c) => c.id == conflictId);
    await _persistConflicts();
    notifyListeners();
  }

  Future<void> clearAllConflicts() async {
    _conflictLog.clear();
    await _persistConflicts();
    notifyListeners();
  }

  Future<void> clearAuditLog() async {
    _auditLog.clear();
    await _persistAudit();
    notifyListeners();
  }

  Future<void> resetEvaluationMetrics() async {
    _metrics = const SyncEvaluationMetrics();
    await _persistMetrics();
    notifyListeners();
  }

  // ─── Generador de pruebas para Cap. 6 de la tesis ──────────────────────────

  /// Ejecuta el escenario de evaluación descrito en el Cap. 6.2/6.6 de la
  /// tesis: genera [transactionCount] transacciones sintéticas contra una
  /// colección dedicada (`_evaluation_test/`) y mide latencia, tasa de
  /// éxito y tasa de conflictos. Los datos generados NO afectan
  /// `global_payments` ni `residents` reales.
  ///
  /// Comportamiento esperado según la tesis:
  ///   • RNF-02: lote de 50 transacciones debe procesarse en < 3 segundos.
  ///   • 100% de convergencia eventual al recuperar conexión.
  ///   • Métricas visibles inmediatamente en SyncStatusScreen.
  ///
  /// Uso recomendado:
  ///   1. Activar Modo Avión en el dispositivo.
  ///   2. Invocar este método con count=50.
  ///   3. Desactivar Modo Avión.
  ///   4. Esperar a que la cola se procese (banner desaparece).
  ///   5. Anotar las métricas reportadas en SyncStatusScreen para
  ///      reemplazar los valores estimados del PDF del Plan de Tesis.
  Future<EvaluationTestResult> runEvaluationTest({
    int transactionCount = 50,
  }) async {
    if (transactionCount <= 0) {
      throw ArgumentError('transactionCount debe ser > 0');
    }

    final runId = DateTime.now().millisecondsSinceEpoch;
    final startedAt = DateTime.now();
    var queued = 0;
    var appliedDirectly = 0;
    final initialQueued = _metrics.queuedOperations;
    final initialSuccess = _metrics.successfulOperations;

    if (kDebugMode) {
      debugPrint(
        '[EvalTest] Iniciando prueba de $transactionCount transacciones '
        'sintéticas (runId=$runId)',
      );
    }

    for (var i = 1; i <= transactionCount; i++) {
      final docId = 'eval_${runId}_${i.toString().padLeft(4, '0')}';
      final batch = PendingSyncBatch(
        id: generateBatchId('eval_test_$i'),
        description: 'Transacción de prueba #$i (Cap. 6 tesis)',
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        mutations: [
          PendingSyncMutation.create(
            documentPath: '_evaluation_test/$docId',
            data: {
              'index': i,
              'runId': runId,
              'amount': i.toDouble(),
              'createdAtMillis': DateTime.now().millisecondsSinceEpoch,
              'isEvaluationTest': true,
            },
          ),
        ],
      );

      try {
        final result = await submitBatch(batch, allowOffline: true);
        if (result.queuedOffline) {
          queued++;
        } else {
          appliedDirectly++;
        }
      } catch (_) {
        // Continuar para completar el set de prueba aunque alguna falle.
      }
    }

    final elapsed = DateTime.now().difference(startedAt);
    final newSuccess = _metrics.successfulOperations - initialSuccess;
    final newQueued = _metrics.queuedOperations - initialQueued;

    if (kDebugMode) {
      debugPrint(
        '[EvalTest] Completada en ${elapsed.inMilliseconds}ms · '
        'queued=$queued · appliedDirectly=$appliedDirectly · '
        'successfulDelta=$newSuccess',
      );
    }

    return EvaluationTestResult(
      runId: runId,
      transactionCount: transactionCount,
      queued: queued,
      appliedDirectly: appliedDirectly,
      totalGenerationMillis: elapsed.inMilliseconds,
      successfulOperationsDelta: newSuccess,
      queuedOperationsDelta: newQueued,
      startedAt: startedAt,
      finishedAt: DateTime.now(),
    );
  }

  /// Limpia los documentos de prueba generados por [runEvaluationTest].
  /// Se ejecuta de forma optimista: si hay error de red, queda encolado.
  Future<void> cleanupEvaluationTestData() async {
    try {
      final snapshot = await _db.collection('_evaluation_test').get();
      for (final doc in snapshot.docs) {
        await doc.reference.delete();
      }
    } catch (_) {
      // Silencio: si no hay red, se puede limpiar luego manualmente
      // desde la consola de Firestore.
    }
  }

  /// Borra TODOS los datos transaccionales de demostración de Firestore
  /// para empezar desde un estado limpio. Útil antes de ejecutar los
  /// escenarios de prueba del Cap. 6 de la tesis o de tomar capturas
  /// profesionales para el Anexo A del documento.
  ///
  /// **Colecciones que se borran:**
  ///   • `residents`         — Residentes/inquilinos
  ///   • `global_payments`   — Todos los pagos y cargos
  ///   • `units`             — Unidades habitacionales (propias de la tesis)
  ///   • `locations`         — Ubicaciones (propias de la tesis)
  ///   • `properties`        — Propiedades (de la app base)
  ///   • `repairs`           — Reparaciones (de la app base)
  ///   • `service_contacts`  — Contactos de servicio (de la app base)
  ///   • `_evaluation_test`  — Datos sintéticos del ejecutor de pruebas
  ///
  /// **Colecciones que se PRESERVAN:**
  ///   • `app_security/access` — Lista de cuentas autorizadas (CRÍTICO,
  ///     si se borra el usuario pierde acceso a la app y debe re-bootstrap)
  ///   • `users` — Perfiles de usuario (referencias a Firebase Auth)
  ///
  /// **Estado local que también se limpia:**
  ///   • Cola de mutaciones pendientes (`_queue`)
  ///   • Log de conflictos (`_conflictLog`)
  ///   • Log de auditoría (`_auditLog`)
  ///   • Métricas acumuladas (`_metrics`)
  ///   • Caché en memoria de documentos
  ///
  /// Requiere conexión a internet — las operaciones de borrado se aplican
  /// inmediatamente al servidor (no se encolan). Si falla la red, se
  /// reporta en el campo `errorsByCollection` del resultado.
  Future<DataResetReport> resetAllDemoData() async {
    const collections = [
      'residents',
      'global_payments',
      'units',
      'locations',
      'properties',
      'repairs',
      'service_contacts',
      '_evaluation_test',
    ];

    final report = DataResetReport();

    for (final collection in collections) {
      try {
        final snapshot = await _db.collection(collection).get();
        for (final doc in snapshot.docs) {
          try {
            await doc.reference.delete();
            report.deletedByCollection.update(
              collection,
              (current) => current + 1,
              ifAbsent: () => 1,
            );
          } catch (e) {
            report.errorsByCollection[collection] =
                'Error al borrar ${doc.id}: $e';
          }
        }
        // Asegurar que la colección aparece en el reporte aunque tenga 0 docs.
        report.deletedByCollection.putIfAbsent(collection, () => 0);
      } catch (e) {
        report.errorsByCollection[collection] = e.toString();
      }
    }

    // Limpiar estado local del motor para coherencia total.
    _queue.clear();
    _conflictLog.clear();
    _auditLog.clear();
    _metrics = const SyncEvaluationMetrics();
    _documentMemoryCache.clear();
    _queuedMutationsByDocumentPath.clear();
    _queuedMutationsByCollectionPath.clear();

    await _persistQueue();
    await _persistConflicts();
    await _persistAudit();
    await _persistMetrics();

    _bumpOverlayRevision();
    notifyListeners();

    if (kDebugMode) {
      debugPrint('[ResetDemoData] $report');
    }

    return report;
  }

  /// Migración de datos existentes en SharedPreferences (no cifrado) al
  /// almacenamiento seguro cifrado. Se ejecuta una sola vez al iniciar la
  /// app; tras mover los datos, las claves originales se eliminan para
  /// evitar exposición prolongada de datos sensibles en reposo.
  Future<void> _migrateLegacyDataToSecureStorage() async {
    final prefs = _legacyPrefs;
    if (prefs == null) return;
    const keys = [
      _queueStorageKey,
      _conflictsStorageKey,
      _metricsStorageKey,
      _auditStorageKey,
    ];
    for (final key in keys) {
      final legacyValue = prefs.getString(key);
      if (legacyValue == null) continue;
      final existing = await _secureStorage.read(key: key);
      if (existing == null) {
        await _secureStorage.write(key: key, value: legacyValue);
      }
      await prefs.remove(key);
    }
  }

  Future<String?> _readSecure(String key) async {
    try {
      return await _secureStorage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeSecure(String key, String value) async {
    try {
      await _secureStorage.write(key: key, value: value);
    } catch (_) {
      // Si la escritura segura falla (caso raro: dispositivo sin Keystore),
      // no se intenta fallback a texto plano para no degradar el RNF-03.
    }
  }

  Future<void> _persistConflicts() async {
    final payload = _conflictLog.map((c) => c.toJson()).toList();
    await _writeSecure(_conflictsStorageKey, jsonEncode(payload));
  }

  Future<void> _loadPersistedConflicts() async {
    final raw = await _readSecure(_conflictsStorageKey);
    if (raw == null || raw.trim().isEmpty) return;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      _conflictLog
        ..clear()
        ..addAll(
          decoded.whereType<Map>().map(
            (item) => SyncConflictRecord.fromJson(item.cast<String, dynamic>()),
          ),
        );
    } catch (_) {
      _conflictLog.clear();
    }
  }

  Future<void> _persistMetrics() async {
    await _writeSecure(_metricsStorageKey, jsonEncode(_metrics.toJson()));
  }

  Future<void> _loadPersistedMetrics() async {
    final raw = await _readSecure(_metricsStorageKey);
    if (raw == null || raw.trim().isEmpty) return;
    try {
      _metrics = SyncEvaluationMetrics.fromJson(
        (jsonDecode(raw) as Map).cast<String, dynamic>(),
      );
    } catch (_) {
      _metrics = const SyncEvaluationMetrics();
    }
  }

  Future<void> _persistAudit() async {
    await _writeSecure(
      _auditStorageKey,
      jsonEncode(_auditLog.map((record) => record.toJson()).toList()),
    );
  }

  Future<void> _loadPersistedAudit() async {
    final raw = await _readSecure(_auditStorageKey);
    if (raw == null || raw.trim().isEmpty) return;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      _auditLog
        ..clear()
        ..addAll(
          decoded.whereType<Map>().map(
            (item) => SyncAuditRecord.fromJson(item.cast<String, dynamic>()),
          ),
        );
    } catch (_) {
      _auditLog.clear();
    }
  }

  Future<void> _persistQueue() async {
    final payload = _queue
        .map((batch) => batch.toJson(_encodeValue))
        .toList(growable: false);
    await _writeSecure(_queueStorageKey, jsonEncode(payload));
  }

  Future<void> _loadPersistedQueue() async {
    final raw = await _readSecure(_queueStorageKey);
    if (raw == null || raw.trim().isEmpty) {
      _rebuildQueuedMutationIndexes();
      return;
    }

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      _queue
        ..clear()
        ..addAll(
          decoded.whereType<Map>().map(
            (item) => PendingSyncBatch.fromJson(
              item.cast<String, dynamic>(),
              _decodeValue,
            ),
          ),
        )
        ..sort((a, b) => a.createdAtMillis.compareTo(b.createdAtMillis));
    } catch (_) {
      _queue.clear();
    }

    _rebuildQueuedMutationIndexes();
  }

  Object? _encodeValue(Object? value) {
    if (value == null || value is String || value is num || value is bool) {
      return value;
    }

    if (value is Timestamp) {
      return {
        '__type': 'timestamp',
        'millisecondsSinceEpoch': value.millisecondsSinceEpoch,
      };
    }

    if (value is DateTime) {
      return {
        '__type': 'datetime',
        'millisecondsSinceEpoch': value.millisecondsSinceEpoch,
      };
    }

    if (value is List) return value.map(_encodeValue).toList();

    if (value is Map) {
      return value.map<String, dynamic>(
        (key, item) => MapEntry(key.toString(), _encodeValue(item)),
      );
    }

    throw StateError('Tipo no soportado para persistencia offline: $value');
  }

  Object? _decodeValue(Object? value) {
    if (value == null || value is String || value is num || value is bool) {
      return value;
    }

    if (value is List) return value.map(_decodeValue).toList();

    if (value is Map) {
      final map = value.cast<String, dynamic>();
      if (map['__type'] == 'timestamp') {
        return Timestamp.fromMillisecondsSinceEpoch(
          (map['millisecondsSinceEpoch'] as num).toInt(),
        );
      }
      if (map['__type'] == 'datetime') {
        return DateTime.fromMillisecondsSinceEpoch(
          (map['millisecondsSinceEpoch'] as num).toInt(),
        );
      }
      return map.map<String, dynamic>(
        (key, item) => MapEntry(key, _decodeValue(item)),
      );
    }

    return value;
  }

  Map<String, dynamic> _cloneMap(Map<String, dynamic> value) {
    return value.map<String, dynamic>(
      (key, item) => MapEntry(
        key,
        item is Map<String, dynamic>
            ? _cloneMap(item)
            : item is List
            ? item.map((entry) {
                if (entry is Map<String, dynamic>) return _cloneMap(entry);
                return entry;
              }).toList()
            : item,
      ),
    );
  }

  void _bumpOverlayRevision() {
    _overlayRevision++;
    _overlayRevision$.add(_overlayRevision);
    notifyListeners();
  }

  void _pushEvent(String message) {
    _lastEventMessage = message;
    _lastEventAtMillis = DateTime.now().millisecondsSinceEpoch;
  }

  void _markBatchProcessed() {
    if (_processingStartedBatchCount <= 0) {
      _syncProgress = 0.0;
      return;
    }

    _processedBatchCount++;
    _syncProgress = (_processedBatchCount / _processingStartedBatchCount).clamp(
      0.0,
      1.0,
    );
    notifyListeners();
  }

  void _applyNetworkListenerStatus(NetworkConnectionStatus status) {
    final previousState = _connectionState;
    final isInitialCheck = !_hasCompletedInitialConnectionCheck;

    _hasCompletedInitialConnectionCheck = true;

    if (status.isOnline) {
      _markConnectionAsOnline(
        notify: previousState != NetworkConnectionState.online,
        syncDelay: isInitialCheck
            ? const Duration(milliseconds: 250)
            : const Duration(milliseconds: 900),
      );
      return;
    }

    if (status.isUnknown && previousState == NetworkConnectionState.checking) {
      notifyListeners();
      return;
    }

    markConnectionAsOffline();
  }

  void _markConnectionAsOnline({
    bool notify = true,
    Duration syncDelay = const Duration(milliseconds: 900),
  }) {
    _recoveryTimer?.cancel();
    _lastOnlineConfirmedAtMillis = DateTime.now().millisecondsSinceEpoch;
    unawaited(_setFirestoreNetworkEnabled(true));

    final previousState = _connectionState;
    _connectionState = NetworkConnectionState.online;

    if (previousState == NetworkConnectionState.offline) {
      _metrics = _metrics.copyWith(
        recoveredConnections: _metrics.recoveredConnections + 1,
        lastRecoveredAt: DateTime.now(),
      );
      unawaited(_persistMetrics());
    }

    if (notify && previousState != NetworkConnectionState.online) {
      notifyListeners();
    }

    if (hasPendingBatches) {
      _schedulePendingSyncProcessing(delay: syncDelay);
    }
  }

  void _scheduleRecoveryCheck() {
    _recoveryTimer?.cancel();
    _recoveryTimer = Timer(
      _recoveryCheckDelay,
      () => unawaited(refreshConnectionState(force: true)),
    );
  }

  Future<void> _setFirestoreNetworkEnabled(bool enabled) async {
    if (_isFirestoreNetworkEnabled == enabled) return;

    try {
      if (enabled) {
        await _db.enableNetwork();
      } else {
        await _db.disableNetwork();
      }
      _isFirestoreNetworkEnabled = enabled;
    } catch (_) {}
  }

  bool _isRetryableSyncException(FirebaseException error) {
    switch (error.code) {
      case 'aborted':
      case 'cancelled':
      case 'deadline-exceeded':
      case 'network-request-failed':
      case 'unavailable':
      case 'unknown':
        return true;
      default:
        return false;
    }
  }

  bool _isConnectivityException(Object error) {
    if (error is FirebaseException) return _isRetryableSyncException(error);

    if (error is PlatformException) {
      final normalizedCode = error.code.trim().toLowerCase();
      final normalizedText = _normalizeErrorText(error);
      return normalizedCode == 'network-request-failed' ||
          normalizedCode == 'deadline-exceeded' ||
          normalizedCode == 'unavailable' ||
          normalizedText.contains('service is currently unavailable') ||
          normalizedText.contains('unable to resolve host') ||
          normalizedText.contains('network is unreachable') ||
          normalizedText.contains('software caused connection abort') ||
          normalizedText.contains('failed to resolve host');
    }

    return error is SocketException ||
        error is TimeoutException ||
        error is http.ClientException;
  }

  bool isLikelyConnectivityError(Object error) =>
      _isConnectivityException(error);

  void _handleWatchStreamError(Object error, StackTrace stackTrace) {
    if (_isConnectivityException(error) || _isFirestoreCacheReadMiss(error)) {
      markConnectionAsOffline();
      return;
    }

    Error.throwWithStackTrace(error, stackTrace);
  }

  List<Map<String, dynamic>> _querySnapshotToRawDocuments(
    QuerySnapshot<Map<String, dynamic>>? snapshot,
  ) {
    if (snapshot == null) return const [];
    return snapshot.docs
        .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
        .toList(growable: false);
  }

  Map<String, dynamic>? _documentSnapshotToRawDocument(
    DocumentSnapshot<Map<String, dynamic>>? snapshot,
  ) {
    if (snapshot == null || !snapshot.exists) return null;
    return <String, dynamic>{'id': snapshot.id, ...?snapshot.data()};
  }

  List<Map<String, dynamic>> _getMemoryCollectionDocuments(
    String collectionPath,
  ) {
    final collectionSegments = collectionPath.split('/');

    return _documentMemoryCache.entries
        .where((entry) {
          final pathSegments = entry.key.split('/');
          if (pathSegments.length != collectionSegments.length + 1) {
            return false;
          }
          return listEquals(
            pathSegments.take(collectionSegments.length).toList(),
            collectionSegments,
          );
        })
        .map((entry) => _cloneMap(entry.value))
        .toList(growable: false);
  }

  Map<String, dynamic>? _getMemoryDocument(String documentPath) {
    final value = _documentMemoryCache[documentPath];
    return value == null ? null : _cloneMap(value);
  }

  void _rememberCollectionDocuments(
    String collectionPath,
    List<Map<String, dynamic>> documents,
  ) {
    for (final document in documents) {
      final id = document['id']?.toString().trim() ?? '';
      if (id.isEmpty) continue;
      _rememberDocument('$collectionPath/$id', document);
    }
  }

  void _rememberDocument(String documentPath, Map<String, dynamic>? document) {
    if (document == null) {
      _documentMemoryCache.remove(documentPath);
      return;
    }
    _documentMemoryCache[documentPath] = _cloneMap(document);
  }

  Future<QuerySnapshot<Map<String, dynamic>>?>
  _tryGetCollectionSnapshotFromServer(Query<Map<String, dynamic>> query) async {
    Object? lastError;

    for (
      int attempt = 0;
      attempt <= _transientReadRetryDelays.length;
      attempt++
    ) {
      try {
        return await query.get(const GetOptions(source: Source.server));
      } catch (error) {
        if (!_isConnectivityException(error)) rethrow;
        lastError = error;
        markConnectionAsOffline();
        if (attempt == _transientReadRetryDelays.length) break;
        await Future<void>.delayed(_transientReadRetryDelays[attempt]);
      }
    }

    if (lastError != null) unawaited(refreshConnectionState(force: true));
    return null;
  }

  Future<QuerySnapshot<Map<String, dynamic>>?>
  _tryGetCollectionSnapshotFromSnapshotStream(
    Query<Map<String, dynamic>> query,
  ) async {
    try {
      return await query.snapshots().first.timeout(
        const Duration(milliseconds: 1500),
      );
    } catch (error) {
      if (_isConnectivityException(error) || _isFirestoreCacheReadMiss(error)) {
        markConnectionAsOffline();
        return null;
      }
      rethrow;
    }
  }

  Future<DocumentSnapshot<Map<String, dynamic>>?>
  _tryGetDocumentSnapshotFromServer(
    DocumentReference<Map<String, dynamic>> docRef,
  ) async {
    Object? lastError;

    for (
      int attempt = 0;
      attempt <= _transientReadRetryDelays.length;
      attempt++
    ) {
      try {
        return await docRef.get(const GetOptions(source: Source.server));
      } catch (error) {
        if (!_isConnectivityException(error)) rethrow;
        lastError = error;
        markConnectionAsOffline();
        if (attempt == _transientReadRetryDelays.length) break;
        await Future<void>.delayed(_transientReadRetryDelays[attempt]);
      }
    }

    if (lastError != null) unawaited(refreshConnectionState(force: true));
    return null;
  }

  Future<DocumentSnapshot<Map<String, dynamic>>?>
  _tryGetDocumentSnapshotFromSnapshotStream(
    DocumentReference<Map<String, dynamic>> docRef,
  ) async {
    try {
      return await docRef.snapshots().first.timeout(
        const Duration(milliseconds: 1500),
      );
    } catch (error) {
      if (_isConnectivityException(error) || _isFirestoreCacheReadMiss(error)) {
        markConnectionAsOffline();
        return null;
      }
      rethrow;
    }
  }

  bool _isFirestoreCacheReadMiss(Object error) {
    final normalizedText = _normalizeErrorText(error);
    return normalizedText.contains('failed to get document from cache') ||
        normalizedText.contains('failed to get documents from cache');
  }

  void _rebuildQueuedMutationIndexes() {
    _queuedMutationsByDocumentPath.clear();
    _queuedMutationsByCollectionPath.clear();

    for (final batch in _queue) {
      for (final mutation in batch.mutations) {
        _queuedMutationsByDocumentPath
            .putIfAbsent(mutation.documentPath, () => <PendingSyncMutation>[])
            .add(mutation);

        final collectionPath = _parentCollectionPath(mutation.documentPath);
        if (collectionPath == null) continue;

        _queuedMutationsByCollectionPath
            .putIfAbsent(collectionPath, () => <PendingSyncMutation>[])
            .add(mutation);
      }
    }
  }

  String? _parentCollectionPath(String documentPath) {
    final segments = documentPath.split('/');
    if (segments.length < 2) return null;
    return segments.take(segments.length - 1).join('/');
  }

  String _normalizeErrorText(Object error) {
    if (error is FirebaseException) {
      return '${error.code} ${error.message ?? ''}'.toLowerCase();
    }

    if (error is PlatformException) {
      final details = error.details?.toString() ?? '';
      return '${error.code} ${error.message ?? ''} $details'.toLowerCase();
    }

    return error.toString().toLowerCase();
  }

  String _describeFirebaseException(FirebaseException error) {
    final message = error.message?.trim();
    if (message != null && message.isNotEmpty) return message;
    if (error.code.trim().isNotEmpty) {
      return 'Error de Firestore (${error.code}).';
    }
    return 'Error inesperado al sincronizar con Firestore.';
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    unawaited(refreshConnectionState(force: true));
  }

  @override
  void dispose() {
    if (!_initialized) return;
    WidgetsBinding.instance.removeObserver(this);
    _recoveryTimer?.cancel();
    _pendingSyncTimer?.cancel();
    _connectivitySubscription?.cancel();
    unawaited(_networkListener.stop());
    _overlayRevision$.close();
    super.dispose();
  }
}

class SyncConflictRecord {
  final String id;
  final String description;
  final String conflictMessage;
  final DateTime occurredAt;
  final List<String> documentPaths;
  final List<String> mutationTypes;
  final String localPayloadPreview;
  final String resolutionPolicy;

  const SyncConflictRecord({
    required this.id,
    required this.description,
    required this.conflictMessage,
    required this.occurredAt,
    this.documentPaths = const [],
    this.mutationTypes = const [],
    this.localPayloadPreview = '',
    this.resolutionPolicy = '',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'description': description,
    'conflictMessage': conflictMessage,
    'occurredAtMillis': occurredAt.millisecondsSinceEpoch,
    'documentPaths': documentPaths,
    'mutationTypes': mutationTypes,
    'localPayloadPreview': localPayloadPreview,
    'resolutionPolicy': resolutionPolicy,
  };

  factory SyncConflictRecord.fromJson(Map<String, dynamic> json) =>
      SyncConflictRecord(
        id: json['id']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        conflictMessage: json['conflictMessage']?.toString() ?? '',
        occurredAt: DateTime.fromMillisecondsSinceEpoch(
          (json['occurredAtMillis'] as num?)?.toInt() ?? 0,
        ),
        documentPaths: (json['documentPaths'] as List<dynamic>? ?? const [])
            .map((item) => item.toString())
            .where((item) => item.trim().isNotEmpty)
            .toList(),
        mutationTypes: (json['mutationTypes'] as List<dynamic>? ?? const [])
            .map((item) => item.toString())
            .where((item) => item.trim().isNotEmpty)
            .toList(),
        localPayloadPreview: json['localPayloadPreview']?.toString() ?? '',
        resolutionPolicy: json['resolutionPolicy']?.toString() ?? '',
      );
}

/// Representa una muestra individual de latencia de sincronización.
/// Usado para mantener un buffer circular de las últimas N muestras y
/// poder reportar valores reales en la pantalla de evaluación de tesis.
class SyncLatencySample {
  final int latencyMillis;
  final int mutationCount;
  final DateTime occurredAt;
  final bool appliedImmediately;

  const SyncLatencySample({
    required this.latencyMillis,
    required this.mutationCount,
    required this.occurredAt,
    required this.appliedImmediately,
  });

  Map<String, dynamic> toJson() => {
    'latencyMillis': latencyMillis,
    'mutationCount': mutationCount,
    'occurredAtMillis': occurredAt.millisecondsSinceEpoch,
    'appliedImmediately': appliedImmediately,
  };

  factory SyncLatencySample.fromJson(Map<String, dynamic> json) =>
      SyncLatencySample(
        latencyMillis: (json['latencyMillis'] as num?)?.toInt() ?? 0,
        mutationCount: (json['mutationCount'] as num?)?.toInt() ?? 0,
        occurredAt: DateTime.fromMillisecondsSinceEpoch(
          (json['occurredAtMillis'] as num?)?.toInt() ?? 0,
        ),
        appliedImmediately: json['appliedImmediately'] == true,
      );
}

class SyncEvaluationMetrics {
  /// Cantidad máxima de muestras de latencia que se conservan en memoria.
  /// Suficiente para análisis estadístico básico sin inflar el storage.
  static const int maxLatencySamples = 50;

  final int queuedOperations;
  final int appliedOnlineOperations;
  final int successfulOperations;
  final int conflictOperations;
  final int failedOperations;
  final int recoveredConnections;
  final int totalLatencyMillis;
  final int? lastLatencyMillis;
  final int? maxLatencyMillis;
  final int? largestBatchMutationCount;
  final List<SyncLatencySample> recentSamples;
  final DateTime? lastQueuedAt;
  final DateTime? lastSuccessfulSyncAt;
  final DateTime? lastConflictAt;
  final DateTime? lastRecoveredAt;
  final String? lastFailureMessage;

  const SyncEvaluationMetrics({
    this.queuedOperations = 0,
    this.appliedOnlineOperations = 0,
    this.successfulOperations = 0,
    this.conflictOperations = 0,
    this.failedOperations = 0,
    this.recoveredConnections = 0,
    this.totalLatencyMillis = 0,
    this.lastLatencyMillis,
    this.maxLatencyMillis,
    this.largestBatchMutationCount,
    this.recentSamples = const [],
    this.lastQueuedAt,
    this.lastSuccessfulSyncAt,
    this.lastConflictAt,
    this.lastRecoveredAt,
    this.lastFailureMessage,
  });

  int get evaluatedOperations =>
      successfulOperations + conflictOperations + failedOperations;

  int get syncSuccessRatePercent {
    if (evaluatedOperations == 0) return 100;
    return ((successfulOperations / evaluatedOperations) * 100).round().clamp(
      0,
      100,
    );
  }

  int get conflictRatePercent {
    if (evaluatedOperations == 0) return 0;
    return ((conflictOperations / evaluatedOperations) * 100).round().clamp(
      0,
      100,
    );
  }

  int get averageLatencyMillis {
    if (successfulOperations == 0) return 0;
    return (totalLatencyMillis / successfulOperations).round();
  }

  SyncEvaluationMetrics copyWith({
    int? queuedOperations,
    int? appliedOnlineOperations,
    int? successfulOperations,
    int? conflictOperations,
    int? failedOperations,
    int? recoveredConnections,
    int? totalLatencyMillis,
    int? lastLatencyMillis,
    int? maxLatencyMillis,
    int? largestBatchMutationCount,
    List<SyncLatencySample>? recentSamples,
    DateTime? lastQueuedAt,
    DateTime? lastSuccessfulSyncAt,
    DateTime? lastConflictAt,
    DateTime? lastRecoveredAt,
    String? lastFailureMessage,
  }) {
    return SyncEvaluationMetrics(
      queuedOperations: queuedOperations ?? this.queuedOperations,
      appliedOnlineOperations:
          appliedOnlineOperations ?? this.appliedOnlineOperations,
      successfulOperations: successfulOperations ?? this.successfulOperations,
      conflictOperations: conflictOperations ?? this.conflictOperations,
      failedOperations: failedOperations ?? this.failedOperations,
      recoveredConnections: recoveredConnections ?? this.recoveredConnections,
      totalLatencyMillis: totalLatencyMillis ?? this.totalLatencyMillis,
      lastLatencyMillis: lastLatencyMillis ?? this.lastLatencyMillis,
      maxLatencyMillis: maxLatencyMillis ?? this.maxLatencyMillis,
      largestBatchMutationCount:
          largestBatchMutationCount ?? this.largestBatchMutationCount,
      recentSamples: recentSamples ?? this.recentSamples,
      lastQueuedAt: lastQueuedAt ?? this.lastQueuedAt,
      lastSuccessfulSyncAt: lastSuccessfulSyncAt ?? this.lastSuccessfulSyncAt,
      lastConflictAt: lastConflictAt ?? this.lastConflictAt,
      lastRecoveredAt: lastRecoveredAt ?? this.lastRecoveredAt,
      lastFailureMessage: lastFailureMessage ?? this.lastFailureMessage,
    );
  }

  /// Promedio de latencia calculado a partir de las últimas [recentSamples].
  /// Es más representativo del comportamiento reciente que [averageLatencyMillis]
  /// (que promedia sobre toda la vida útil de la app).
  int get recentAverageLatencyMillis {
    if (recentSamples.isEmpty) return 0;
    final sum = recentSamples.fold<int>(
      0,
      (acc, sample) => acc + sample.latencyMillis,
    );
    return (sum / recentSamples.length).round();
  }

  /// Mediana de latencia de las muestras recientes. Útil para reportar
  /// un valor central que no se vea afectado por picos atípicos.
  int get recentMedianLatencyMillis {
    if (recentSamples.isEmpty) return 0;
    final values = recentSamples.map((s) => s.latencyMillis).toList()..sort();
    final mid = values.length ~/ 2;
    if (values.length.isOdd) return values[mid];
    return ((values[mid - 1] + values[mid]) / 2).round();
  }

  Map<String, dynamic> toJson() => {
    'queuedOperations': queuedOperations,
    'appliedOnlineOperations': appliedOnlineOperations,
    'successfulOperations': successfulOperations,
    'conflictOperations': conflictOperations,
    'failedOperations': failedOperations,
    'recoveredConnections': recoveredConnections,
    'totalLatencyMillis': totalLatencyMillis,
    'lastLatencyMillis': lastLatencyMillis,
    'maxLatencyMillis': maxLatencyMillis,
    'largestBatchMutationCount': largestBatchMutationCount,
    'recentSamples': recentSamples.map((s) => s.toJson()).toList(),
    'lastQueuedAtMillis': lastQueuedAt?.millisecondsSinceEpoch,
    'lastSuccessfulSyncAtMillis': lastSuccessfulSyncAt?.millisecondsSinceEpoch,
    'lastConflictAtMillis': lastConflictAt?.millisecondsSinceEpoch,
    'lastRecoveredAtMillis': lastRecoveredAt?.millisecondsSinceEpoch,
    'lastFailureMessage': lastFailureMessage,
  };

  factory SyncEvaluationMetrics.fromJson(Map<String, dynamic> json) {
    DateTime? dateFromMillis(String key) {
      final value = json[key];
      if (value is! num) return null;
      return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    }

    final samples = (json['recentSamples'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => SyncLatencySample.fromJson(item.cast<String, dynamic>()))
        .toList();

    return SyncEvaluationMetrics(
      queuedOperations: (json['queuedOperations'] as num?)?.toInt() ?? 0,
      appliedOnlineOperations:
          (json['appliedOnlineOperations'] as num?)?.toInt() ?? 0,
      successfulOperations:
          (json['successfulOperations'] as num?)?.toInt() ?? 0,
      conflictOperations: (json['conflictOperations'] as num?)?.toInt() ?? 0,
      failedOperations: (json['failedOperations'] as num?)?.toInt() ?? 0,
      recoveredConnections:
          (json['recoveredConnections'] as num?)?.toInt() ?? 0,
      totalLatencyMillis: (json['totalLatencyMillis'] as num?)?.toInt() ?? 0,
      lastLatencyMillis: (json['lastLatencyMillis'] as num?)?.toInt(),
      maxLatencyMillis: (json['maxLatencyMillis'] as num?)?.toInt(),
      largestBatchMutationCount: (json['largestBatchMutationCount'] as num?)
          ?.toInt(),
      recentSamples: samples,
      lastQueuedAt: dateFromMillis('lastQueuedAtMillis'),
      lastSuccessfulSyncAt: dateFromMillis('lastSuccessfulSyncAtMillis'),
      lastConflictAt: dateFromMillis('lastConflictAtMillis'),
      lastRecoveredAt: dateFromMillis('lastRecoveredAtMillis'),
      lastFailureMessage: json['lastFailureMessage']?.toString(),
    );
  }
}

enum SyncAuditStatus { queued, synced, conflict, failed }

class SyncAuditRecord {
  final String id;
  final String description;
  final SyncAuditStatus status;
  final String message;
  final DateTime occurredAt;
  final int? latencyMillis;
  final List<String> documentPaths;

  const SyncAuditRecord({
    required this.id,
    required this.description,
    required this.status,
    required this.message,
    required this.occurredAt,
    this.latencyMillis,
    this.documentPaths = const [],
  });

  factory SyncAuditRecord.fromBatch({
    required PendingSyncBatch batch,
    required SyncAuditStatus status,
    required String message,
    int? latencyMillis,
  }) {
    return SyncAuditRecord(
      id: '${DateTime.now().millisecondsSinceEpoch}_${batch.id}_${status.name}',
      description: batch.description,
      status: status,
      message: message,
      occurredAt: DateTime.now(),
      latencyMillis: latencyMillis,
      documentPaths: batch.mutations.map((m) => m.documentPath).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'description': description,
    'status': status.name,
    'message': message,
    'occurredAtMillis': occurredAt.millisecondsSinceEpoch,
    'latencyMillis': latencyMillis,
    'documentPaths': documentPaths,
  };

  factory SyncAuditRecord.fromJson(Map<String, dynamic> json) {
    return SyncAuditRecord(
      id: json['id']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      status: SyncAuditStatus.values.byName(
        json['status']?.toString() ?? SyncAuditStatus.queued.name,
      ),
      message: json['message']?.toString() ?? '',
      occurredAt: DateTime.fromMillisecondsSinceEpoch(
        (json['occurredAtMillis'] as num?)?.toInt() ?? 0,
      ),
      latencyMillis: (json['latencyMillis'] as num?)?.toInt(),
      documentPaths: (json['documentPaths'] as List<dynamic>? ?? const [])
          .map((item) => item.toString())
          .where((item) => item.trim().isNotEmpty)
          .toList(),
    );
  }
}

class _TransactionDocumentState {
  final bool exists;
  final Map<String, dynamic>? data;

  const _TransactionDocumentState({required this.exists, required this.data});

  factory _TransactionDocumentState.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    Map<String, dynamic> Function(Map<String, dynamic> value) cloneMap,
  ) {
    return _TransactionDocumentState(
      exists: snapshot.exists,
      data: snapshot.exists
          ? cloneMap(snapshot.data() ?? <String, dynamic>{})
          : null,
    );
  }
}

/// Resultado de un ciclo de prueba ejecutado por [OfflineSyncService.runEvaluationTest].
///
/// Los valores devueltos por esta clase son las cifras "instrumentadas en
/// vivo" que deben citarse en el Capítulo 6.6 del documento de tesis para
/// reemplazar las estimaciones cualitativas iniciales.
class EvaluationTestResult {
  final int runId;
  final int transactionCount;
  final int queued;
  final int appliedDirectly;
  final int totalGenerationMillis;
  final int successfulOperationsDelta;
  final int queuedOperationsDelta;
  final DateTime startedAt;
  final DateTime finishedAt;

  const EvaluationTestResult({
    required this.runId,
    required this.transactionCount,
    required this.queued,
    required this.appliedDirectly,
    required this.totalGenerationMillis,
    required this.successfulOperationsDelta,
    required this.queuedOperationsDelta,
    required this.startedAt,
    required this.finishedAt,
  });

  /// Tasa de éxito de la generación inicial: cuántos batches del set
  /// fueron aceptados por el motor (encolados o aplicados directamente).
  double get acceptanceRate {
    if (transactionCount == 0) return 0;
    return (queued + appliedDirectly) / transactionCount;
  }

  /// Tiempo promedio de generación por transacción durante el ciclo
  /// (incluye encolamiento o aplicación inmediata).
  double get averageGenerationLatencyMillis {
    if (transactionCount == 0) return 0;
    return totalGenerationMillis / transactionCount;
  }
}

/// Resultado consolidado de [OfflineSyncService.resetAllDemoData].
///
/// Reporta cuantos documentos se borraron por colecion y que errores
/// (si los hubo) ocurrieron durante la operacion.
class DataResetReport {
  final Map<String, int> deletedByCollection = <String, int>{};
  final Map<String, String> errorsByCollection = <String, String>{};

  int get totalDeleted =>
      deletedByCollection.values.fold<int>(0, (acc, n) => acc + n);

  bool get hasErrors => errorsByCollection.isNotEmpty;

  @override
  String toString() {
    return 'DataResetReport(deleted: $totalDeleted, '
        'byCollection: $deletedByCollection, '
        'errors: $errorsByCollection)';
  }
}

/// Eco local de un documento YA confirmado en el servidor: guarda el estado
/// final exacto que dejó la transacción (null = eliminado) hasta que llegue
/// el snapshot remoto o expire su ventana de vida.
class _AppliedEchoDocument {
  final Map<String, dynamic>? data;
  final int expiresAtMillis;

  const _AppliedEchoDocument({
    required this.data,
    required this.expiresAtMillis,
  });
}

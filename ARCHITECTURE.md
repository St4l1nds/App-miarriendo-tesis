# 📐 Arquitectura: Firestore vs. Motor Offline-First Propio

**Anexo técnico del Proyecto de Tesis**
*Sistema de Arriendo de Departamentos con arquitectura offline-first*

---

## 🎯 Pregunta central

> *"Si Cloud Firestore ya provee persistencia offline, cola de sincronización
> y resolución de conflictos por timestamp del servidor, ¿qué aporta esta
> tesis que Firestore no haga por sí mismo?"*

Este documento responde esa pregunta delimitando con precisión la frontera entre
**lo que Firestore hace por defecto** y **lo que agrega el motor propio**
implementado en `lib/core/services/offline_sync_service.dart`.

---

## 1. Lo que hace Firestore por defecto

Habilitando `persistenceEnabled = true` en la configuración del SDK (ver
`_configureFirestorePersistence()` en el código), Firestore aporta de fábrica:

| Característica | Comportamiento |
|---|---|
| **Cache local** | LRU en memoria + persistencia disco (IndexedDB en web, SQLite en móvil) |
| **Lecturas offline** | `snapshots()` y `get()` devuelven datos cacheados sin red |
| **Cola de escrituras** | Cada `set()` / `update()` se encola individualmente |
| **Re-sincronización** | Al detectar red, el SDK reenvía las escrituras encoladas |
| **Resolución de conflictos** | **Last-Write-Wins silencioso** basado en `serverTimestamp` |
| **Snapshots reactivos** | Listeners se actualizan al converger con el servidor |

**Limitaciones del modelo nativo de Firestore para esta tesis**:

1. **Conflictos invisibles**: si dos dispositivos modifican el mismo documento,
   el último escritor gana sin notificar a los demás. El usuario nunca se entera
   de que su edición fue sobrescrita.
2. **Atomicidad solo por documento**: no hay forma nativa de garantizar que
   "pago + actualización del saldo del residente" se apliquen como uno solo
   sin escribir manualmente una `runTransaction`.
3. **Cache sin cifrado**: los datos en disco están en texto plano accesible
   si el dispositivo es comprometido (incumple el RNF-03 de la tesis).
4. **Sin instrumentación**: Firestore no expone métricas de latencia, tasa
   de éxito ni tasa de conflictos para análisis cuantitativo.
5. **Sin UI de estado**: el SDK no provee componentes visuales para mostrar
   "tienes N operaciones pendientes" o "hay un conflicto sin resolver".

---

## 2. Lo que agrega esta tesis

El servicio `OfflineSyncService` (1,800+ líneas) y el servicio auxiliar
`DataConsistencyService` envuelven al SDK de Firestore para aportar siete
capacidades que no existen de forma nativa:

### 2.1 Batches multi-documento atómicos

**Firestore puro**: una operación de negocio que requiere modificar dos
documentos (ej: crear un pago + restar el saldo del residente) implica dos
`set()` independientes. Si la red falla entre uno y otro, los datos quedan
inconsistentes.

**Aporte de la tesis**: la estructura `PendingSyncBatch` agrupa lógicamente
N mutaciones que deben aplicarse como una unidad. Al sincronizar, el motor
las envuelve en una única `_db.runTransaction()`. Si cualquiera de las
mutaciones del batch falla, **ninguna** se aplica:

```dart
// lib/core/services/offline_sync_service.dart, método _applyBatch:
await _db.runTransaction((transaction) async {
  for (final mutation in batch.mutations) {
    // Si una mutación falla aquí, toda la transacción se aborta.
  }
});
```

**Uso real en el código**: `ResidentsRepository.assignUnitAtomic()` envía
en un único batch la actualización del residente Y de la unidad. Si la
escritura del residente fallara después de la unidad, los datos quedarían
incoherentes; con el batch atómico esto no ocurre.

---

### 2.2 Optimistic Concurrency Control con `syncVersion`

**Firestore puro**: cuando dos dispositivos escriben el mismo documento, el
último gana. No hay forma nativa de detectarlo desde el cliente.

**Aporte de la tesis**: cada documento mantiene un campo `syncVersion`
(entero monotónico). Las mutaciones de tipo `update`, `patch` y `delete`
que modifican información transaccional envían `expectedSyncVersion`.
Dentro de la transacción Firestore se compara contra el valor real del
servidor:

```dart
// lib/core/services/offline_sync_service.dart, dentro de _applyBatch:
case PendingMutationType.update:
  if (mutation.expectedSyncVersion != currentSyncVersion) {
    throw SyncConflictException(
      'Otro dispositivo actualizó ${mutation.documentPath} antes de '
      'esta sincronización.',
    );
  }
```

El mismo control se aplica en `patch`, que es la ruta usada por los flujos
reales de negocio para editar residentes, unidades, cargos y saldos de pagos.

**Esto convierte el LWW silencioso de Firestore en un Server Wins
explícito y detectable** — fundamento del RF-05 del plan de tesis.

---

### 2.3 Log persistente de conflictos + resolución vía UI

**Firestore puro**: no expone al usuario qué escrituras locales "perdieron"
contra el servidor.

**Aporte de la tesis**:

1. `_conflictLog` persiste cada conflicto detectado.
2. Cuando se detecta una colisión, `_recordConflict()` invoca
   **literalmente** `DataConsistencyService.resolveConflictStatic(localData,
   remoteData)` para aplicar la regla "Server Wins":
   ```dart
   final resolved = DataConsistencyService.resolveConflictStatic(
     localData: localData,
     remoteData: remoteData,
   );
   ```
3. La pantalla `SyncStatusScreen` muestra cada conflicto con su
   `localPayloadPreview` para que el administrador decida si necesita una
   conciliación manual.

---

### 2.4 Cifrado AES-256 de la cola y los logs (RNF-03)

**Firestore puro**: el cache local en disco está sin cifrar.

**Aporte de la tesis**: la cola `_queue`, el `_conflictLog`, las `_metrics`
y el `_auditLog` se persisten en `flutter_secure_storage`:

- **Android**: `EncryptedSharedPreferences` con **AES-256 GCM** respaldado
  por el **Android Keystore** (hardware-backed cuando el dispositivo lo
  soporta).
- **iOS**: `Keychain` con AES-256 (Secure Enclave en dispositivos modernos).

```dart
// lib/core/services/offline_sync_service.dart, propiedad _secureStorage:
final FlutterSecureStorage _secureStorage = const FlutterSecureStorage(
  aOptions: AndroidOptions(encryptedSharedPreferences: true),
  iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
);
```

Esto cumple el RNF-03 del Cap. 4.1.2 del plan de tesis.

---

### 2.5 UI reactiva de estado offline-first

**Firestore puro**: el SDK no provee componentes Flutter para visualizar
el estado de sincronización.

**Aporte de la tesis**:

| Componente | Función |
|---|---|
| `OfflineSyncBanner` | Banner global con conteo de operaciones pendientes |
| `SyncIconButton` | Icono en barra superior con estado de procesamiento |
| `_PillTabBar` | Pestañas con contadores reactivos de pendientes/historial |
| Chips `PaymentSyncStatus` | En cada tarjeta de pago: synced/pending/syncing/conflict |
| `SyncStatusScreen` | Pantalla dedicada con métricas, conflictos y auditoría |

---

### 2.6 Instrumentación cuantitativa (Cap. 6.6)

**Firestore puro**: no publica métricas de latencia ni tasa de conflictos
por cliente.

**Aporte de la tesis**: `SyncEvaluationMetrics` recolecta en tiempo real:

- Buffer circular de 50 `SyncLatencySample` (latencia + mutationCount +
  timestamp + appliedImmediately).
- Latencia máxima registrada en la sesión.
- Lote más grande procesado.
- Tasa de sincronización exitosa (%).
- Tasa de conflictos (%).
- Latencia promedio y mediana reciente.

Estas métricas se muestran en vivo en `SyncStatusScreen` y son los valores
que se reportan en el Capítulo 6.6 de la tesis.

---

### 2.7 Patrón Queue-Based Load Leveling (Cap. 2.4.2)

**Firestore puro**: envía cada `set()` / `update()` por separado al
recuperar conexión. Si hay 50 escrituras encoladas, son 50 peticiones
individuales.

**Aporte de la tesis**: las mutaciones se agrupan lógicamente en
`PendingSyncBatch`. Por ejemplo, `assignUnitAtomic()` envía dos mutaciones
(residente + unidad) en un único batch que viaja al servidor como una
sola transacción.

Esto reduce el throughput requerido al recuperar la red y disminuye la
probabilidad de throttling por parte de Firestore.

---

## 3. Resumen ejecutivo en una tabla

| Responsabilidad | Firestore por defecto | Motor propio (esta tesis) |
|---|:---:|:---:|
| Cache local | ✅ | — |
| Lecturas offline | ✅ | — |
| Cola de escrituras individuales | ✅ | — |
| Re-sincronización automática | ✅ | — |
| LWW silencioso (timestamp servidor) | ✅ | (lo intercepta) |
| **Batches multi-doc atómicos** | ❌ | ✅ `PendingSyncBatch` + `runTransaction` |
| **OCC con `syncVersion`** | ❌ | ✅ `expectedSyncVersion` |
| **Server Wins explícito y detectable** | ❌ | ✅ `DataConsistencyService.resolveConflict()` |
| **Log de conflictos visible al usuario** | ❌ | ✅ `_conflictLog` + `SyncStatusScreen` |
| **Cifrado AES-256 en reposo** | ❌ | ✅ `flutter_secure_storage` |
| **UI reactiva de estado** | ❌ | ✅ Banner, icono, chips, pantalla sync |
| **Métricas cuantitativas** | ❌ | ✅ `SyncEvaluationMetrics` |
| **Queue-Based Load Leveling** | ❌ | ✅ Agrupamiento lógico en batches |

---

## 4. Verificación práctica

Cada afirmación anterior se puede verificar abriendo el código fuente:

- **Batch atómico**: `lib/core/services/offline_sync_service.dart` línea ~640
  (`_applyBatch` con `runTransaction`).
- **OCC con syncVersion**: misma función, `case PendingMutationType.update`,
  `patch` y `delete` con `expectedSyncVersion`.
- **Server Wins en runtime**: línea ~927 (`_recordConflict` invoca
  `DataConsistencyService.resolveConflictStatic`).
- **Cifrado AES-256**: línea ~52 (propiedad `_secureStorage`).
- **Métricas**: línea ~793 (`_recordSyncSuccess` recolecta latencia y tamaño).
- **UI reactiva**: `lib/core/widgets/offline_sync_banner.dart` y
  `lib/features/sync/screens/sync_status_screen.dart`.

---

## 5. Conclusión

Firestore aporta un **subsistema de cache + sincronización transparente**
adecuado para aplicaciones simples. Esta tesis lo utiliza como capa de
transporte y persistencia remota, pero **agrega siete capacidades de capa
de aplicación** que Firestore no resuelve nativamente:

1. Atomicidad multi-documento.
2. Control de concurrencia optimista con detección de conflictos.
3. Resolución explícita "Server Wins" visible al usuario.
4. Cifrado AES-256 en reposo (RNF-03).
5. UI reactiva de estado de sincronización.
6. Instrumentación cuantitativa de métricas.
7. Patrón Queue-Based Load Leveling con batches lógicos.

El motor propio NO reemplaza a Firestore — lo complementa con la
funcionalidad transaccional y de gobernanza de datos que se requiere para
una aplicación de gestión financiera en condiciones de red intermitente.

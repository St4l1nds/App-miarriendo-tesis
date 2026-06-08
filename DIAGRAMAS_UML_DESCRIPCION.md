# 📐 Especificación de los 3 Diagramas UML para el Anexo C

**Cómo usar este documento**: Abre [draw.io](https://app.diagrams.net) (gratis, sin
instalar) y dibuja cada diagrama siguiendo las especificaciones de abajo.
Cada diagrama tiene **TODOS los elementos enumerados** que debes representar.

Tiempo total: **~2-3 horas** para los 3.

---

## 🧩 Diagrama C.1 — Diagrama de Casos de Uso

**Propósito**: Mostrar las interacciones del Administrador y del Sistema con
los módulos del aplicativo.

### Notación draw.io

- Casos de uso = **elipses**
- Actores = **stick figures**
- Relaciones = **líneas continuas** (asociación), **flechas con `<<include>>`** (inclusión)
- Sistema = **rectángulo grande** que contiene los casos

### Actores (2)

1. **Administrador** (actor principal, lado izquierdo)
2. **Sistema (`OfflineSyncService`)** (actor secundario, lado derecho — se dibuja como stick figure con anotación `<<actor>>` o `<<system>>`)

### Casos de uso (organizar dentro del sistema)

| Caso de uso | Conexión | Actor que inicia |
|---|---|---|
| UC-01: Autenticarse | — | Administrador |
| UC-02: Cerrar sesión | — | Administrador |
| UC-03: Recuperar contraseña | — | Administrador |
| UC-04: Gestionar Cuentas Autorizadas | — | Administrador (solo owner) |
| UC-05: Crear Residente | `<<include>>` UC-12 | Administrador |
| UC-06: Editar Residente | `<<include>>` UC-12 | Administrador |
| UC-07: Asignar Unidad a Residente | `<<include>>` UC-12 | Administrador |
| UC-08: Dar de baja a Residente | `<<include>>` UC-12 | Administrador |
| UC-09: Crear Ubicación/Unidad | `<<include>>` UC-12 | Administrador |
| UC-10: Registrar Pago | `<<include>>` UC-12 | Administrador |
| UC-11: Generar Cargo Manual | `<<include>>` UC-12 | Administrador |
| UC-12: **Encolar Transacción Local** | — | (incluido por los anteriores) |
| UC-13: Sincronizar Cola de Datos | — | Sistema (`OfflineSyncService`) |
| UC-14: Resolver Conflictos de Concurrencia | — | Sistema (`DataConsistencyService`) |
| UC-15: Ejecutar Prueba de Evaluación | — | Administrador |
| UC-16: Revisar Conflictos | — | Administrador |
| UC-17: Ver Métricas del Motor | — | Administrador |

### Disposición sugerida

```
                  ┌──────────────────────────────────────────────┐
                  │  SISTEMA MI ARRIENDO (Offline-First)         │
                  │                                              │
   👤              │   ◯ UC-01 Autenticarse                       │
 Administrador───►│   ◯ UC-02 Cerrar sesión                      │
                  │   ◯ UC-03 Recuperar contraseña               │
                  │   ◯ UC-04 Gestionar Cuentas (owner only)     │
                  │                                              │
                  │   ◯ UC-05 Crear Residente                    │
                  │   ◯ UC-06 Editar Residente   ──┐             │
                  │   ◯ UC-07 Asignar Unidad     ──┼─<<include>>─►◯ UC-12
                  │   ◯ UC-08 Dar de baja        ──┘  Encolar Transacción Local
                  │                                              │
                  │   ◯ UC-09 Crear Ubicación/Unidad             │
                  │   ◯ UC-10 Registrar Pago                     │
                  │   ◯ UC-11 Generar Cargo                      │
                  │                                              │
                  │   ◯ UC-15 Ejecutar Prueba de Evaluación      │
                  │   ◯ UC-16 Revisar Conflictos                 │
                  │   ◯ UC-17 Ver Métricas del Motor             │
                  │                                              │
                  │   ◯ UC-13 Sincronizar Cola◄──── 🤖 OfflineSync│
                  │   ◯ UC-14 Resolver Conflictos◄── 🤖 DataConsist│
                  └──────────────────────────────────────────────┘
```

### Notas para el diagrama

- Los casos UC-05 a UC-11 todos llevan flecha `<<include>>` apuntando a UC-12
- UC-13 y UC-14 NO los inicia el administrador, sino el sistema (línea desde el actor sistema)
- Marca UC-04 con anotación "(solo owner)" como restricción
- Puedes agrupar los casos por colores: azul para "Gestión", verde para "Operaciones", rojo para "Sistema/Background"

---

## 🧩 Diagrama C.2 — Diagrama de Secuencia: Resolución de Conflictos (Server Wins)

**Propósito**: Mostrar el flujo exacto de mensajes cuando dos dispositivos
modifican el mismo registro y uno está offline.

### Notación draw.io

- Actores/objetos = **rectángulos** en la parte superior
- Líneas de vida = **líneas verticales discontinuas** bajo cada actor
- Mensajes = **flechas horizontales** etiquetadas
- Activaciones = **rectángulos delgados** sobre la línea de vida
- Mensajes de retorno = **flechas discontinuas**

### Participantes (de izquierda a derecha)

1. **AdministradorA** (👤) — usuario en el dispositivo offline
2. **DeviceA**: `PaymentsProvider` / UI
3. **DeviceA**: `OfflineSyncService`
4. **DeviceA**: `DataConsistencyService`
5. **Cloud Firestore**
6. **DeviceB**: `OfflineSyncService` (otro dispositivo, online)
7. **AdministradorB** (👤)

### Secuencia de mensajes (numerados en orden)

| # | Origen | Destino | Mensaje | Notas |
|---|---|---|---|---|
| 1 | AdministradorA | DeviceA.UI | `editarResidente("Juan→Modificado A")` | DeviceA está offline |
| 2 | DeviceA.UI | DeviceA.OfflineSync | `submitBatch(PendingSyncBatch{ update, syncVersion=N })` | |
| 3 | DeviceA.OfflineSync | DeviceA.OfflineSync | `_enqueueBatch(batch)` | Persiste en flutter_secure_storage |
| 4 | DeviceA.OfflineSync | DeviceA.UI | `return SyncSubmissionResult.queued()` | UI muestra estado "pending" |
| | | | | |
| 5 | AdministradorB | DeviceB.UI | `editarResidente("Juan→Modificado B")` | DeviceB está online |
| 6 | DeviceB.UI | DeviceB.OfflineSync | `submitBatch(PendingSyncBatch{ update, syncVersion=N })` | |
| 7 | DeviceB.OfflineSync | Firestore | `runTransaction { compare syncVersion → update }` | OK, syncVersion sube a N+1 |
| 8 | Firestore | DeviceB.OfflineSync | `transaction success` | |
| | | | | |
| 9 | (DeviceA recupera red) | DeviceA.OfflineSync | `processPendingBatches()` | Detector de red dispara esto |
| 10 | DeviceA.OfflineSync | Firestore | `runTransaction { read doc → syncVersion = N+1 }` | |
| 11 | DeviceA.OfflineSync | DeviceA.OfflineSync | `expectedSyncVersion(N) ≠ currentSyncVersion(N+1)` | DETECTA CONFLICTO |
| 12 | DeviceA.OfflineSync | DeviceA.OfflineSync | `throw SyncConflictException` | |
| 13 | DeviceA.OfflineSync | DeviceA.DataConsist | `resolveConflictStatic(localData, remoteData)` | INVOCACIÓN LITERAL |
| 14 | DeviceA.DataConsist | DeviceA.OfflineSync | `return remoteData` (regla Server Wins) | |
| 15 | DeviceA.OfflineSync | DeviceA.OfflineSync | `_conflictLog.add(SyncConflictRecord)` | |
| 16 | DeviceA.OfflineSync | DeviceA.OfflineSync | `_rememberDocument(path, remoteData)` | Cache local refrescada |
| 17 | DeviceA.OfflineSync | DeviceA.UI | `notifyListeners()` | |
| 18 | DeviceA.UI | AdministradorA | mostrar chip `CONFLICTO` + notificación en SyncStatusScreen | |

### Notas clave para el diagrama

- Entre el paso 8 y el paso 9 hay un **gap temporal** — DeviceA está offline durante un tiempo arbitrario.
- El paso 11 es el momento CLAVE: ahí se detecta la divergencia.
- El paso 13 es lo que debes destacar en la defensa: `DataConsistencyService.resolveConflictStatic()` ES INVOCADO LITERALMENTE.
- El paso 18 es la "alerta al usuario" del RF-05.

### Cómo dibujar en draw.io

1. Activa la plantilla "UML > Sequence diagram"
2. Pon los 7 participantes arriba (horizontalmente)
3. Bajo cada uno, traza una línea de vida discontinua
4. Dibuja las 18 flechas en orden de arriba hacia abajo
5. Usa fondo amarillo para los pasos 11-14 (lo crítico)
6. Agrega una nota en lateral: "Aplicación literal de la regla Server Wins descrita en el Cap. 5.6"

---

## 🧩 Diagrama C.3 — Modelo Entidad-Relación / Colecciones NoSQL

**Propósito**: Mostrar la estructura de las colecciones Firestore y sus
relaciones lógicas.

### Notación

Aunque Firestore es NoSQL (sin foreign keys reales), dibujamos las relaciones
lógicas con notación de **diagrama de clases UML** o **ERD adaptado**:

- Cada colección = **rectángulo** con 3 secciones: nombre, campos, restricciones
- Relaciones = **líneas** con cardinalidad (1, N, 0..1)

### Colecciones a documentar

#### 📦 `residents/` (compartida con app base)

```
┌──────────────────────────────────────┐
│         residents                    │
├──────────────────────────────────────┤
│ + id: String (UUID v4)         [PK]  │
│ + name: String                       │
│ + phone: String                      │
│ + idNumber: String                   │
│ + email: String                      │
│ + currentPropertyId: String?    [FK] │
│ + currentPropertyName: String?       │
│ + currentLocationId: String?    [FK] │
│ + currentLocationName: String?       │
│ + isActive: bool                     │
│ + accountBalance: double             │
│ + stayHistory: List<HistoryItem>     │
│ + securityDepositTotal: double       │
│ + securityDepositPayments: List      │
│ + createdAt: Timestamp               │
│ + updatedAt: Timestamp               │
│ + syncVersion: int  [control sync]   │
└──────────────────────────────────────┘
```

#### 📦 `global_payments/` (compartida con app base)

```
┌──────────────────────────────────────┐
│         global_payments              │
├──────────────────────────────────────┤
│ + id: String                    [PK] │
│ + unitId: String                [FK] │
│ + unitName: String                   │
│ + residentId: String            [FK] │
│ + residentName: String               │
│ + amount: double                     │
│ + amountPaid: double?                │
│ + dueDate: Timestamp                 │
│ + paidDate: Timestamp?               │
│ + sortDate: Timestamp                │
│ + isPaid: bool                       │
│ + paymentType: String                │
│ + paymentMethod: String?             │
│ + statusLabel: String                │
│ + balanceAfterPayment: double        │
│ + isManualAdjustment: bool           │
│ + description: String?               │
│ + proofUrl: String?                  │
│ + registeredBy: String?              │
│ + localTimestamp: Timestamp [sync]   │
│ + syncVersion: int  [control sync]   │
│ + conflictKey: String                │
│ + createdAt: Timestamp               │
│ + createdBy: String                  │
│ + updatedAt: Timestamp               │
│ + updatedBy: String                  │
└──────────────────────────────────────┘
```

#### 📦 `units/` (propia de la app de tesis)

```
┌──────────────────────────────────────┐
│         units                        │
├──────────────────────────────────────┤
│ + id: String                    [PK] │
│ + locationId: String            [FK] │
│ + locationName: String               │
│ + name: String                       │
│ + description: String?               │
│ + price: double                      │
│ + paymentDueDay: int                 │
│ + orderIndex: int                    │
│ + currentResidentId: String?    [FK] │
│ + currentResidentName: String?       │
│ + syncVersion: int  [control sync]   │
└──────────────────────────────────────┘
```

#### 📦 `locations/` (propia de la app de tesis)

```
┌──────────────────────────────────────┐
│         locations                    │
├──────────────────────────────────────┤
│ + id: String                    [PK] │
│ + name: String                       │
│ + address: String?                   │
│ + createdAt: Timestamp               │
│ + updatedAt: Timestamp               │
└──────────────────────────────────────┘
```

#### 📦 `app_security/access` (documento singleton)

```
┌──────────────────────────────────────┐
│   app_security/access (singleton)    │
├──────────────────────────────────────┤
│ + ownerUid: String              [PK] │
│ + ownerEmail: String                 │
│ + authorizedEmails: List<String>     │
│ + authorizedUids: List<String>       │
│ + createdAt: Timestamp               │
│ + updatedAt: Timestamp               │
└──────────────────────────────────────┘
```

#### 📦 `users/` (perfiles de usuarios autorizados)

```
┌──────────────────────────────────────┐
│         users                        │
├──────────────────────────────────────┤
│ + uid: String                   [PK] │
│ + email: String                      │
│ + name: String                       │
│ + photoUrl: String?                  │
│ + role: String (owner|collaborator)  │
│ + isAuthorized: bool                 │
│ + providers: List<String>            │
│ + lastSignInAt: Timestamp            │
│ + createdAt: Timestamp               │
│ + updatedAt: Timestamp               │
└──────────────────────────────────────┘
```

#### 📦 Almacenamiento LOCAL (cifrado AES-256 en flutter_secure_storage)

Estas NO son colecciones Firestore — son estructuras locales del motor:

```
┌──────────────────────────────────────┐
│ LOCAL (flutter_secure_storage)       │
├──────────────────────────────────────┤
│ offline_sync_queue_v1                │
│   = List<PendingSyncBatch>           │
│     • id, description                │
│     • createdAtMillis                │
│     • mutations: List                │
│        (create|update|patch|delete)  │
│                                      │
│ offline_sync_conflicts_v1            │
│   = List<SyncConflictRecord>         │
│     • id, conflictMessage            │
│     • occurredAt                     │
│     • documentPaths                  │
│     • localPayloadPreview            │
│     • resolutionPolicy               │
│                                      │
│ offline_sync_metrics_v1              │
│   = SyncEvaluationMetrics            │
│     • successfulOperations           │
│     • conflictOperations             │
│     • recentSamples[]                │
│     • maxLatencyMillis               │
│                                      │
│ offline_sync_audit_v1                │
│   = List<SyncAuditRecord>            │
└──────────────────────────────────────┘
```

### Relaciones (líneas en el diagrama)

| De | A | Cardinalidad | Descripción |
|---|---|---|---|
| `residents.currentPropertyId` | `units.id` | N → 0..1 | Un residente puede tener una unidad asignada |
| `residents.currentLocationId` | `locations.id` | N → 0..1 | Un residente está en una ubicación |
| `units.locationId` | `locations.id` | N → 1 | Cada unidad pertenece a una ubicación |
| `units.currentResidentId` | `residents.id` | 1 → 0..1 | Una unidad puede tener un residente asignado |
| `global_payments.residentId` | `residents.id` | N → 1 | Cada pago corresponde a un residente |
| `global_payments.unitId` | `units.id` | N → 1 | Cada pago corresponde a una unidad |
| `users.uid` | `auth.uid` | 1 → 1 | Perfil ligado al UID de Firebase Auth |

### Notas para el diagrama

- Marca con **borde grueso/color azul** las colecciones `residents` y
  `global_payments` para indicar que son COMPARTIDAS con la app base.
- Marca con **borde verde** `units`, `locations`, `app_security`, `users`
  para indicar que son PROPIAS de la app de tesis.
- Marca con **borde dorado/amarillo** los campos de control de
  sincronización (`syncVersion`, `localTimestamp`) — son el aporte de la
  tesis (Cap. 4.2.3).
- En el almacenamiento LOCAL, agrega una nota: *"Cifrado AES-256 GCM vía
  Android Keystore / iOS Keychain (RNF-03)"*.

---

## 🎨 Recomendaciones generales para draw.io

### Paleta de colores sugerida

- **Azul (#2962FF)**: Sistema/UI/Casos del administrador
- **Verde (#00C853)**: Operaciones exitosas/locales
- **Naranja (#F57C00)**: Estados pendientes
- **Rojo (#D32F2F)**: Conflictos
- **Gris (#64748B)**: Elementos del sistema operativo/red

### Exportar las imágenes

1. File → Export As → PNG
2. Resolución: **300 DPI** (alta calidad para PDF)
3. Tamaño: **A4 horizontal** para C.1 y C.2, **A4 vertical** para C.3
4. Fondo: blanco transparente

### Nombrar los archivos

- `Figura_C1_Casos_de_Uso.png`
- `Figura_C2_Secuencia_ServerWins.png`
- `Figura_C3_Modelo_NoSQL.png`

Insértalos en el PDF en el Anexo C reemplazando los placeholders actuales.

---

## ✅ Checklist final por diagrama

### Diagrama C.1 (Casos de Uso)
- [ ] 17 casos de uso enumerados
- [ ] 2 actores (Administrador + Sistema)
- [ ] 7+ flechas `<<include>>` apuntando a UC-12 "Encolar Transacción Local"
- [ ] Anotación "(solo owner)" en UC-04
- [ ] Exportado en PNG 300 DPI

### Diagrama C.2 (Secuencia Server Wins)
- [ ] 7 participantes (2 admins, 2 OfflineSyncService, 1 DataConsistency, 1 UI, Firestore)
- [ ] 18 mensajes numerados en orden
- [ ] Resalte de los pasos 11-14 (detección + resolveConflict)
- [ ] Nota lateral mencionando Cap. 5.6 de la tesis
- [ ] Exportado en PNG 300 DPI

### Diagrama C.3 (Modelo NoSQL)
- [ ] 6 colecciones Firestore documentadas
- [ ] 4 estructuras locales (queue, conflicts, metrics, audit)
- [ ] 7 relaciones con cardinalidad
- [ ] Marcado visual de colecciones compartidas vs propias
- [ ] Campos de sincronización destacados
- [ ] Nota sobre cifrado AES-256 en la sección local
- [ ] Exportado en PNG 300 DPI

---

**Tiempo estimado total: 2-3 horas** (40 min C.1, 45 min C.2, 45 min C.3 + retoques)

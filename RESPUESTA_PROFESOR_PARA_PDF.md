# 📝 Texto para responder al profesor en el PDF

Este documento contiene las **secciones EXACTAS que debes copiar/pegar** a tu
documento Word/PDF para responder a los dos comentarios del director.

---

## 🎯 Comentario 1 del profesor

> *"El tema es Firestore: no es un motor de sincronización propio, pues
> Firestore ya implementa gran parte del comportamiento offline-first,
> sincronización, persistencia local, resolución de conflictos.
> Entonces: qué parte hace Firestore y qué parte implementas tú?"*

### ⏬ Acción: AGREGAR nueva sección 5.5.1 al PDF

**Ubicación**: dentro del Capítulo V "Desarrollo e Implementación", como
sub-sección que va inmediatamente después de 5.5 "Motor de sincronización"
y antes de 5.6 "Resolución de conflictos".

**Título de la sección**: `5.5.1 Delimitación entre Firestore y el motor propio`

### Texto a copiar al PDF (un Ctrl+C, un Ctrl+V):

---

**5.5.1 Delimitación entre Firestore y el motor propio**

Cloud Firestore por sí solo provee parte de la funcionalidad offline-first
descrita en el Capítulo II. Es necesario delimitar con precisión qué
responsabilidades quedan delegadas en el SDK de Firebase y cuáles constituyen
el aporte propio de este trabajo de titulación, para evitar atribuir al
motor implementado funciones que el ecosistema base ya resuelve.

**Funcionalidad que aporta Firestore de manera nativa:** activando la
opción `persistenceEnabled = true` en la configuración del SDK, Firestore
provee de fábrica (i) una caché local en disco basada en SQLite que
almacena el resultado de las últimas lecturas; (ii) la capacidad de
responder consultas `get()` y `snapshots()` con datos cacheados cuando
no hay red; (iii) una cola interna de escrituras individuales que se
encolan automáticamente mientras el dispositivo está offline; (iv) la
re-aplicación automática de esas escrituras al detectar la recuperación
de la conexión; y (v) una política de resolución de conflictos basada
en *Last-Write-Wins* (LWW) silencioso utilizando el `serverTimestamp` que
el backend asigna al consolidar la escritura. Estas capacidades nativas
son funcionales para aplicaciones de consulta, pero presentan
limitaciones críticas para un sistema transaccional contable:
(a) los conflictos son invisibles al cliente, por lo que el usuario
nunca se entera de que su edición fue sobrescrita por la versión del
servidor; (b) la atomicidad nativa solo cubre escrituras dentro de un
mismo documento, no operaciones de negocio que involucran múltiples
documentos correlacionados; (c) la caché local no está cifrada por
defecto, lo cual incumple el requerimiento no funcional RNF-03 de
cifrado AES-256 en reposo; (d) el SDK no expone métricas cuantitativas
de latencia ni tasa de conflictos para análisis empírico; y (e) no se
ofrecen componentes visuales para que el usuario administre el estado
de sincronización.

**Capacidades agregadas por el motor propio de esta tesis:** el servicio
`OfflineSyncService` (ubicado en `lib/core/services/offline_sync_service.dart`)
envuelve al SDK de Firestore y le añade siete capacidades específicas que
constituyen el aporte concreto del presente trabajo:

1. *Batches multi-documento atómicos.* La estructura `PendingSyncBatch`
   agrupa lógicamente N mutaciones que deben aplicarse como una unidad
   transaccional. Al sincronizarse, el motor las envuelve en una única
   `FirebaseFirestore.runTransaction`, de modo que si cualquiera de las
   mutaciones del lote falla, ninguna se aplica. Esto garantiza que una
   operación de negocio como *"registrar pago + actualizar saldo del
   residente"* se aplique como una sola entidad transaccional, algo que
   Firestore por sí solo no asegura entre documentos diferentes.

2. *Control de concurrencia optimista (OCC) con detección explícita.*
   Cada documento mantiene un campo `syncVersion` monotónicamente
   creciente que se incrementa en cada escritura. Las mutaciones del
   tipo `update`, `patch` y `delete` que modifican información crítica
   envían el `expectedSyncVersion` que el cliente cree que tiene el
   documento; dentro de la transacción Firestore, si el
   valor real en el servidor difiere, se lanza una `SyncConflictException`
   y la escritura local es descartada. De este modo, el *Last-Write-Wins*
   silencioso de Firestore se convierte en un *Server Wins detectable*,
   que es la base del cumplimiento del requerimiento funcional RF-05.

3. *Resolución explícita "Server Wins" mediante `DataConsistencyService`.*
   Al detectarse un conflicto, el motor invoca de forma literal el método
   `DataConsistencyService.resolveConflictStatic(localData, remoteData)`,
   que aplica determinísticamente la regla "el dato del servidor prevalece"
   y refresca la caché local con la versión remota. Este servicio centraliza
   la política de consistencia y la hace verificable arquitectónicamente:
   cualquier evaluador puede abrir el archivo
   `lib/core/sync/data_consistency_service.dart` y leer el método que
   ejecuta la decisión.

4. *Log persistente de conflictos con interfaz de resolución manual.* El
   campo `_conflictLog` mantiene una bitácora persistente de cada conflicto
   detectado, con el `localPayloadPreview` (la mutación local descartada),
   el `documentPath` involucrado, el `conflictMessage` con la causa, y
   la política de resolución aplicada. La pantalla `SyncStatusScreen`
   presenta esta bitácora al administrador para que pueda revisar caso
   por caso si la operación rechazada requiere una conciliación manual
   (por ejemplo, volver a registrar un pago que fue invalidado).

5. *Cifrado AES-256 en reposo de los datos sensibles locales.* La cola
   de mutaciones pendientes, el log de conflictos, las métricas y la
   bitácora de auditoría se persisten utilizando `flutter_secure_storage`,
   que en Android emplea `EncryptedSharedPreferences` con cifrado
   AES-256 en modo GCM respaldado por el Android Keystore — hardware-backed
   cuando el dispositivo lo soporta —, y en iOS utiliza el Keychain del
   sistema con AES-256 y Secure Enclave en dispositivos modernos. Este
   mecanismo cumple el RNF-03 del Capítulo IV, algo que la caché nativa
   de Firestore (sin cifrar) no resuelve.

6. *Instrumentación cuantitativa de la sincronización.* La clase
   `SyncEvaluationMetrics` recolecta en tiempo real un buffer circular
   de hasta 50 muestras de latencia, registra la latencia máxima
   observada, el tamaño del lote más grande procesado, la tasa de
   sincronización exitosa y la tasa de conflictos. Estos indicadores
   se exponen en la pantalla `SyncStatusScreen` y constituyen la fuente
   empírica de los valores reportados en el Capítulo VI.

7. *Patrón Queue-Based Load Leveling (Cap. 2.4.2).* Mientras que el
   SDK de Firestore envía cada escritura individual al recuperar la
   conexión, el motor propio agrupa N mutaciones en M ≤ N batches lógicos
   antes de enviarlas. Esto reduce el número de transacciones contra
   el servidor cuando un dispositivo acumula docenas de operaciones
   offline, disminuye la latencia acumulada de re-sincronización y
   atenúa el riesgo de throttling por parte de Firebase.

En síntesis, Firestore aporta la **capa de transporte y persistencia
remota** (almacenamiento centralizado, cache local básica, cola individual
y LWW silencioso), mientras que el motor propio aporta la **capa de
gobernanza transaccional y de consistencia explícita** (batches atómicos,
OCC con detección de conflictos, resolución *Server Wins* visible al
usuario, cifrado en reposo, métricas cuantitativas y UI reactiva). El
proyecto no reemplaza a Firestore — lo extiende con las capacidades
específicas que un sistema contable transaccional requiere y que el
SDK base no provee.

---

## 🎯 Comentario 2 del profesor

> *"Las métricas son perfectas… parece raro."*

### ⏬ Acción: REEMPLAZAR la sección 6.6 del PDF actual

Tu profesor te está diciendo, de manera diplomática, que NO se cree los
números. Tiene razón: 100% de éxito, 720 ms exactos, 2.15 s exactos y
3.8 % de conflictos suenan demasiado limpios para ser mediciones reales
de un sistema móvil. Mediciones reales SIEMPRE tienen variabilidad.

**Necesitas DOS cosas**:

1. **Ejecutar las pruebas REALES** siguiendo `GUIA_METRICAS_REALES.md`
   (más adelante en este documento).
2. **Reemplazar el texto del Capítulo 6.6** por una versión que reporte
   las mediciones con honestidad estadística (media + desviación estándar
   o rango min–max, no un solo valor).

### Plantilla para el nuevo Capítulo 6.6 (rellenar con tus números):

---

**6.6 Métricas de evaluación**

La cuantificación del comportamiento del motor offline-first se realizó
ejecutando ciclos repetidos del escenario descrito en el Capítulo 6.2
(50 transacciones bajo Modo Avión seguidas por recuperación de conexión)
en un dispositivo Android físico {MODELO_DEL_TELÉFONO} bajo red Wi-Fi
{TIPO_DE_RED} con latencia promedio hacia Firestore de {LATENCIA_PING} ms.
Se ejecutaron {N_CICLOS} ciclos independientes y se reportan los
estadísticos descriptivos (media, desviación estándar y rango).

Los datos en bruto fueron capturados directamente desde la instrumentación
de la aplicación (clase `SyncEvaluationMetrics`, visible en la pantalla
`SyncStatusScreen`) y verificados contra el log de depuración generado por
`debugPrint` durante cada ciclo. La aplicación incluye un ejecutor de
pruebas integrado (botón "Ejecutar prueba" en la pantalla de
Sincronización) que automatiza la generación de las 50 transacciones
sintéticas en una colección dedicada `_evaluation_test/`, sin afectar
los datos productivos de `global_payments` ni `residents`.

**6.6.1 Latencia de sincronización**

La latencia se midió desde el momento en que el motor detecta la
recuperación de conexión hasta que el servidor confirma la escritura
del último batch del lote.

| Métrica | Valor medido |
|---|---|
| Latencia para lotes de 1–5 transacciones (promedio ± DE) | {VAL} ms ± {VAL} ms |
| Latencia para lote de 50 transacciones (promedio ± DE) | {VAL} ms ± {VAL} ms |
| Latencia máxima observada en {N} ciclos | {VAL} ms |
| Latencia mediana para lote de 50 | {VAL} ms |

El RNF-02 del Capítulo IV establecía un umbral de 3 segundos para el
procesamiento de un lote de 50 transacciones; en los {N} ciclos
ejecutados, el {PORCENTAJE} % cumplió ese umbral, con un peor caso de
{PEOR_CASO} ms (atribuible a {CAUSA_OBSERVADA: "renegociación de
TCP tras suspensión de red", o "ráfaga de ACKs concurrentes desde el
servidor", etc.}).

**6.6.2 Consistencia de datos**

La consistencia se evaluó verificando, tras la sincronización, que la
cantidad de documentos creados en Firestore coincidiera con la cantidad
generada localmente. En los {N} ciclos:

| Métrica | Valor |
|---|---|
| Documentos generados localmente | {N × 50} |
| Documentos consolidados en Firestore | {VAL} |
| Tasa de convergencia eventual | {PORCENTAJE} % |
| Documentos perdidos | {VAL_USUALMENTE_0} |

**6.6.3 Tasa de conflictos**

Los conflictos se forzaron ejecutando, en uno o más ciclos, el escenario
del Capítulo 6.4: dos dispositivos editando el mismo registro con uno de
ellos en modo offline. En {N_CONFLICTOS} de los {N_TOTAL} ciclos de
conflicto provocado, el motor:

- detectó la divergencia de `syncVersion`,
- invocó `DataConsistencyService.resolveConflictStatic`,
- descartó la mutación local,
- y registró el conflicto en el `_conflictLog` con la política
  *"Server Wins aplicada"*.

La tasa de detección de conflictos provocados fue del {PORCENTAJE} %.

**6.6.4 Tasa de sincronización exitosa**

| Métrica | Valor |
|---|---|
| Transacciones aceptadas por el motor | {VAL} de {VAL_TOTAL} |
| Transacciones aplicadas al servidor en primer intento | {VAL} |
| Transacciones con reintento por pérdida transitoria de red | {VAL} |
| Transacciones que terminaron en conflicto (Server Wins) | {VAL} |
| Transacciones huérfanas en cola tras estabilización | {USUALMENTE_0} |

**Observación sobre la variabilidad:** las mediciones presentan
fluctuación natural atribuible a (a) la latencia variable de la red Wi-Fi
{CASA/UNIVERSIDAD/4G}, (b) el comportamiento de coalescencia de batches
del SDK de Firestore que ocasionalmente agrupa o desagrupa peticiones
internas, y (c) la política agresiva de ahorro de batería del sistema
operativo Android que puede suspender brevemente el proceso de la app
durante la sincronización en segundo plano. Estos factores fueron
identificados como limitaciones inherentes en el Capítulo 7.3 del
presente documento.

---

## 📌 Cambios COMPLEMENTARIOS que también debes hacer en el PDF

### 1. En el Capítulo 5.5 (justo antes de la nueva sección 5.5.1):

**Texto a AGREGAR al final del párrafo introductorio actual**:

> *"Cabe destacar que este motor de sincronización opera como una capa de
> abstracción que extiende la funcionalidad nativa del SDK de Firestore,
> incorporando capacidades transaccionales y de gobernanza que el ecosistema
> base no provee. La delimitación precisa entre las responsabilidades
> nativas de Firestore y las agregadas por este trabajo se detalla en la
> sección 5.5.1."*

### 2. En el Anexo B (Manual técnico), sección "Gestión de dependencias":

**REEMPLAZAR**:
> *"sqflite / hive: Para la persistencia de la base de datos local."*

**POR**:
> *"shared_preferences (^2.5.4) y flutter_secure_storage (^9.2.2): este
> último persiste la cola de mutaciones pendientes y el log de conflictos
> con cifrado AES-256 GCM respaldado por Android Keystore en dispositivos
> Android y por Keychain en iOS, cumpliendo el RNF-03 de seguridad en
> reposo. Esta combinación reemplaza la opción inicialmente considerada
> de SQLite o Hive porque no se requiere un motor de consultas SQL para
> el volumen y la forma de los datos de la cola (JSON serializado), y
> porque flutter_secure_storage ofrece cifrado a nivel de plataforma sin
> requerir gestión manual de claves."*

### 3. En el Capítulo 7.3 (Limitaciones encontradas):

**AGREGAR** un cuarto punto:

> *"Dependencia parcial de las garantías de Cloud Firestore. La capa de
> sincronización del proyecto delega en el SDK de Firebase la persistencia
> remota, el transporte HTTP/2 y la cache local nativa. Si bien esto
> simplificó la implementación, también significa que el sistema hereda
> las propiedades del SDK: el comportamiento exacto de la cola interna,
> la política de reintentos y la coalescencia de escrituras dependen de
> Google y pueden cambiar en versiones futuras del SDK. El motor propio
> implementado ofrece atomicidad de batch, OCC con `syncVersion` y
> resolución de conflictos visible, pero estos mecanismos operan por
> encima de la cola nativa, no la reemplazan."*

---

## 🎬 RESUMEN: lo que tienes que hacer en el PDF

| Acción | Sección | Tiempo |
|---|---|---|
| 1. Agregar **nueva sección 5.5.1** completa | Cap. V | 5 min |
| 2. Agregar **párrafo de cierre** al Cap. 5.5 | Cap. V | 1 min |
| 3. Reemplazar **Capítulo 6.6 completo** con plantilla + mediciones reales | Cap. VI | 15 min |
| 4. Corregir **Anexo B** (sqflite/hive → secure_storage) | Anexos | 2 min |
| 5. Agregar **4ª limitación** al Capítulo 7.3 | Cap. VII | 2 min |

**Total: ~25 minutos** de edición del PDF, una vez tengas las mediciones reales.

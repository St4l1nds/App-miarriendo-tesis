# 🎤 Guía paso a paso para la DEMO EN VIVO de la defensa

**Duración**: 15-20 minutos
**Audiencia**: Tu director (Rafael Melgarejo) y el tribunal de tesis

Esta guía te lleva de la mano por una demo fluida que demuestra cada uno
de los aportes técnicos del proyecto. **Imprime esto o ten una segunda
pantalla con esto abierto durante la defensa.**

---

## 📋 ANTES DE EMPEZAR (15 min antes de la defensa)

### Checklist técnico

- [ ] APK instalado en tu teléfono (usado durante la defensa)
- [ ] APK instalado también en un emulador Android (como dispositivo B para el conflicto)
- [ ] Ambos dispositivos con la sesión cerrada (empezamos desde login)
- [ ] Wi-Fi del salón verificado: prueba que ambos dispositivos pueden conectarse
- [ ] Cable HDMI/proyector listo (espejo de tu teléfono — usa `scrcpy` para Android, gratis)
- [ ] Esta guía abierta en una segunda pantalla
- [ ] La cuenta `prueba1@gmail.com` ya creada y `prueba@gmail.com` ya autorizándola
- [ ] Al menos 1 ubicación + 1 unidad creadas como base
- [ ] Al menos 1 residente activo asignado a la unidad

### Material físico

- [ ] Tu computador con el PDF de tesis abierto
- [ ] Tu teléfono cargado >80%
- [ ] Emulador encendido o segundo teléfono
- [ ] Hoja A4 con los números reales de las métricas (de `PLANTILLA_METRICAS.csv`)
- [ ] Diagramas C.1, C.2, C.3 impresos por si los necesitas señalar

---

## 🎬 GUIÓN DE LA DEMO (15-20 min)

### 🔹 ACTO 1: Apertura y arquitectura (2 minutos)

**Lo que dices** (literal):

> *"Voy a demostrar el funcionamiento del módulo móvil offline-first
> implementado. Primero les muestro la arquitectura de la app desde el
> dispositivo, luego ejecuto el escenario crítico del Capítulo 6: 50
> transacciones offline + recuperación + conflicto Server Wins, y termino
> mostrando las métricas reales capturadas durante esta misma demo."*

**Lo que haces**:

1. Abre la app en tu teléfono. **No te loguees todavía.**
2. Señala el banner superior si está visible (estado de red).
3. Procede a loguearte con `prueba1@gmail.com` / `qwerty12`.

📸 *Punto de captura para la presentación*: pantalla de login limpia.

---

### 🔹 ACTO 2: Tour rápido por la app (3 minutos)

**Lo que dices**:

> *"La app sigue una arquitectura orientada a features, con módulos
> separados para residentes, unidades, ubicaciones y pagos. Lo crítico
> aquí es que cada pantalla consume datos desde una caché local
> alimentada por el motor `OfflineSyncService`, no directamente desde
> Firestore. Eso garantiza el RNF-01 de respuesta inferior a 200ms."*

**Lo que haces**:

1. Toca el tab **Dashboard** → muestra métricas del negocio (residentes, unidades, ingresos)
2. Toca **Residentes** → señala la lista que carga instantáneamente
3. Toca **Pagos** → muestra Pendientes / Historial
4. Toca **Sync** → ESTA es la pantalla que vamos a usar el resto de la demo

**Si preguntan**: *"¿La pantalla Sync es solo para diagnóstico?"*
→ *"Sí, es la ventana del motor offline. En producción comercial la ocultaríamos al usuario final, pero para la evaluación de la tesis se mantiene visible para demostrar las métricas y la cola en vivo."*

---

### 🔹 ACTO 3: Crear datos con red activa (2 minutos)

**Lo que dices**:

> *"Antes del escenario offline, demuestro la creación normal con red
> activa para que vean el flujo base."*

**Lo que haces**:

1. Tab **Residentes** → toca **+** → crea un residente nuevo:
   - Nombre: `Defensa Demo`
   - Teléfono: `0999000111`
   - Cédula: `1799000111`
2. Una vez creado, abre su detalle → **Asignar unidad** → elige una unidad libre
3. Tab **Pagos** → **+** → **Nuevo cargo** → selecciona `Defensa Demo`, monto `300`
4. El cargo aparece en Pendientes inmediatamente

**Si preguntan**: *"¿Esto va al servidor o queda local?"*
→ *"Con red activa, va directo al servidor en menos de un segundo. Sin red, queda en la cola local cifrada que les mostraré ahora."*

---

### 🔹 ACTO 4: 💥 ESCENARIO OFFLINE (5 minutos) — el momento clave

**Lo que dices**:

> *"Ahora voy a simular el escenario del Capítulo 6.2 de la tesis:
> activar Modo Avión y generar 50 transacciones. La app debe seguir
> funcionando como si nada y al recuperar la red sincronizar todo
> automáticamente."*

**Lo que haces**:

1. Desliza desde arriba en Android → activa **Modo Avión**
2. Apunta al banner naranja "Sin conexión a internet" que aparece automáticamente
3. Tab **Sync**
4. En la tarjeta **"Ejecutor de pruebas (Cap. 6 tesis)"**:
   - Selecciona **50**
   - Toca **"Ejecutar prueba"**
5. Espera 1-2 segundos → muestra los resultados

**Lo que dices mientras esperas**:

> *"En lugar de manualmente crear 50 cargos uno por uno, la app incluye
> un ejecutor de pruebas integrado que genera transacciones sintéticas
> en una colección dedicada `_evaluation_test`. Esto es la
> instrumentación que respalda el Capítulo 6.6 de la tesis."*

6. Apunta a los resultados: "Encoladas: 50", "Tiempo de generación: XXX ms"
7. Sube en la pantalla hasta **"Cambios pendientes"** → muestra **50 pendientes**

**Lo que dices**:

> *"Las 50 transacciones están en la cola local cifrada con AES-256 vía
> `flutter_secure_storage`, cumpliendo el RNF-03. Si la app se cierra
> ahora, la cola sobrevive."*

🎬 **MOMENTO DE EFECTO**: Cierra la app por completo (recientes → cerrar)

8. Vuelve a abrir la app, login con `prueba1@gmail.com`
9. Tab Sync → la cola DEBE seguir mostrando "50 pendientes" ✅

> *"La cola persistió. Esto demuestra el cumplimiento del RF-03
> (registro transaccional offline)."*

10. **Desactiva Modo Avión**
11. Inmediatamente vuelve a la pantalla Sync
12. **Cronometra** mentalmente cuánto tarda en procesar — verás el icono de sync girando
13. El banner naranja desaparece, las "50 pendientes" bajan a 0

**Lo que dices al terminar**:

> *"Sincronización completa. Aquí abajo en la tarjeta de Métricas pueden
> ver los valores reales que reporté en el Capítulo 6.6: latencia
> máxima registrada {X.XX} segundos para 50 mutaciones — cumple el
> RNF-02 que exigía menos de 3 segundos."*

📸 *Punto de captura*: Tarjeta de Métricas con los valores actualizados.

---

### 🔹 ACTO 5: 💥 CONFLICTO SERVER WINS (5 minutos)

**Lo que dices**:

> *"Ahora el escenario más interesante para la defensa de la
> arquitectura: provocar un conflicto de concurrencia y mostrar cómo
> el `DataConsistencyService` aplica la regla Server Wins literalmente."*

**Lo que haces**:

1. En el **emulador o segundo dispositivo**, login con `prueba@gmail.com`
2. En ambos dispositivos, navega al residente `Defensa Demo`
3. **Dispositivo A** (teléfono): activa Modo Avión
4. **Dispositivo A**: edita el nombre del residente a `Modificado en Dispositivo A`, guarda
5. **Dispositivo B** (emulador, online): edita el nombre a `Modificado en Dispositivo B`, guarda
6. **Dispositivo B** ya sincronizó al servidor → muestra al tribunal que se aplicó en línea
7. **Dispositivo A**: desactiva Modo Avión
8. Tab Sync en Dispositivo A → verás aparecer un conflicto en la tarjeta roja

**Lo que dices**:

> *"El motor detectó que cuando intentó aplicar mi edición offline, el
> documento ya tenía un syncVersion mayor en el servidor — porque el
> Dispositivo B lo modificó primero. En ese momento, mi código invoca
> literalmente `DataConsistencyService.resolveConflict(localData,
> remoteData)`, que aplica la regla Server Wins: descarta mi versión
> local y conserva la del servidor."*

9. Toca el conflicto detectado → "Ver detalle"
10. Apunta a la sección **"Política de resolución"**: la app dice textualmente:
    > *"Regla Server Wins aplicada vía DataConsistencyService.resolveConflict()"*
11. Cierra el detalle → regresa al detalle del residente
12. El nombre del residente debe ser `Modificado en Dispositivo B` (el del servidor ganó)

📸 *Punto de captura*: Detalle del conflicto con la política de resolución visible.

**Si preguntan: "¿Por qué es 'Server Wins' y no algo como 'Last-Write-Wins'?"**

→ *"Firestore por defecto hace Last-Write-Wins silencioso basado en
timestamp del servidor — el cliente nunca se entera de que perdió. En
mi implementación, el motor DETECTA explícitamente la divergencia vía
syncVersion, REGISTRA el conflicto en un log persistente, NOTIFICA al
usuario en la UI, y aplica el dato del servidor como resolución. El
resultado es el mismo que LWW, pero el control de concurrencia es
explícito y trazable — eso es lo que Firestore no provee por sí solo."*

---

### 🔹 ACTO 6: Cierre y métricas (2 minutos)

**Lo que dices**:

> *"Para cerrar, les muestro las métricas reales capturadas durante esta
> misma demo, que respaldan el Capítulo 6.6 de la tesis."*

**Lo que haces**:

1. Tab Sync → tarjeta **"Métricas de evaluación"**
2. Apunta a:
   - **Latencia máxima registrada**: `{X.XX} s` ← señalar este valor
   - **Lote más grande procesado**: `50 mutaciones`
   - **Tasa de sincronización exitosa**: `{XX}%`
   - **Tasa de conflictos**: `{XX}%`
3. Apunta a la sección **"Últimas muestras"** y di:
   > *"Estos son los timestamps reales de cada batch procesado. No
   > son números estimados — vienen de la instrumentación integrada
   > en el motor."*

**Lo que dices para cerrar**:

> *"Esto cierra la demo. He demostrado:
> 1) El RF-01 al RF-05 todos en funcionamiento
> 2) El cumplimiento del RNF-02 con latencia medida en vivo
> 3) El cumplimiento del RNF-03 con cifrado AES-256 verificable en la
>    cola persistente
> 4) La regla Server Wins ejecutada literalmente vía
>    `DataConsistencyService.resolveConflict()`
> 5) La delimitación clara entre lo que Firestore aporta y lo que
>    agrega mi motor propio.
>
> Estoy disponible para sus preguntas."*

---

## 🛡️ PREGUNTAS PROBABLES + RESPUESTAS PREPARADAS

### Pregunta 1 (la que YA hizo tu director): *"¿Qué hace Firestore y qué haces tú?"*

**Respuesta corta** (memorizar):

> *"Firestore aporta la capa de transporte y persistencia remota: cache
> local básica, cola individual de escrituras y Last-Write-Wins
> silencioso. Mi motor agrega siete capacidades específicas que
> Firestore no provee: batches multi-documento atómicos, control de
> concurrencia optimista con `syncVersion`, resolución Server Wins
> explícita y visible al usuario, cifrado AES-256 vía
> `flutter_secure_storage`, UI reactiva de estado, instrumentación
> cuantitativa de métricas, y patrón Queue-Based Load Leveling. El
> motor NO reemplaza a Firestore — lo extiende con la gobernanza
> transaccional que un sistema contable requiere."*

**Si insisten**: muestra el archivo `ARCHITECTURE.md` o el bloque de
comentarios al inicio de `OfflineSyncService.dart` líneas 20-110.

---

### Pregunta 2 (la otra que YA hizo): *"¿Estos números son reales?"*

**Respuesta**:

> *"Son mediciones empíricas. La app incluye una instrumentación
> integrada — la clase `SyncEvaluationMetrics` con un buffer circular
> de 50 muestras. Acabo de capturar estos valores durante esta misma
> demo, no son estimados. En la versión final del PDF reporto N
> ciclos independientes con media, desviación estándar y rango.
> Los valores en bruto están en la tabla del Anexo {X}."*

---

### Pregunta 3: *"¿Por qué no usaste WorkManager para background sync?"*

**Respuesta**:

> *"Lo identifico explícitamente como limitación en el Capítulo 7.3 y
> recomendación de trabajo futuro en el 8.2. La integración con
> WorkManager y Background Tasks de iOS añade complejidad de ciclo de
> vida del proceso y políticas de batería del SO, que están fuera del
> alcance del modelo de evaluación de la arquitectura central. El
> motor actual procesa la cola al recuperar foreground, que es
> suficiente para validar la propuesta arquitectónica."*

---

### Pregunta 4: *"¿Cómo manejas la pérdida del dispositivo?"*

**Respuesta**:

> *"La cola pendiente y el log de conflictos viven en
> `flutter_secure_storage`, que en Android usa
> `EncryptedSharedPreferences` con AES-256 GCM respaldado por el
> Android Keystore — hardware-backed cuando el dispositivo lo
> soporta. En iOS usa Keychain con Secure Enclave. Si el dispositivo
> se pierde sin haber sincronizado, los datos en la cola están
> cifrados con una llave que no sale del Keystore. Esto cumple el
> RNF-03 y se alinea con la LOPDP ecuatoriana del Capítulo 2.5."*

---

### Pregunta 5: *"¿Y si dos usuarios están offline simultáneamente?"*

**Respuesta**:

> *"En ese caso, cuando el primero recupera red, su mutación se aplica
> exitosamente y el `syncVersion` del documento sube. Cuando el
> segundo recupera red más tarde, su mutación tendrá un
> `expectedSyncVersion` ya obsoleto, se detecta el conflicto, y se
> aplica Server Wins descartando su versión. Es exactamente el
> escenario del Capítulo 6.4 — el motor está preparado para ese
> caso porque no asume orden temporal, solo compara versiones."*

---

### Pregunta 6: *"¿Qué pasa si el `syncVersion` es manipulado por un cliente malicioso?"*

**Respuesta**:

> *"El `syncVersion` se incrementa exclusivamente del lado del servidor
> mediante reglas de Firestore. Un cliente puede ENVIAR cualquier
> valor en `expectedSyncVersion`, pero ese valor se compara contra el
> real del servidor dentro de una transacción Firestore — el cliente
> nunca asigna el valor real. Esto está blindado por las reglas de
> seguridad que limitan la escritura del campo `syncVersion` solo a
> escrituras autenticadas y validadas."*

---

### Pregunta 7: *"¿La aplicación escalaría a 10,000 residentes?"*

**Respuesta**:

> *"La instrumentación actual fue probada con lotes de hasta 50
> transacciones. Para 10,000 residentes, las lecturas seguirían siendo
> rápidas por la caché de Firestore, pero la cola local de mutaciones
> sin sincronizar tendría un límite práctico determinado por el
> almacenamiento del Keystore (~5MB típico). Lo identifico como
> limitación de escala en el Capítulo 7.3 y como recomendación de
> trabajo futuro en el 8.2 — específicamente la paginación de cola
> y sincronización por chunks."*

---

### Pregunta 8: *"¿Tienes tests automatizados?"*

**Respuesta**:

> *"Sí, 36 tests unitarios automatizados en `/test`. Cubren las reglas
> financieras (cálculo de saldos tras pagos completos, parciales,
> anticipos, eliminaciones), la clasificación de estados de pago, la
> serialización del `PendingSyncBatch` con `expectedSyncVersion`, el
> registro de conflictos, las métricas, y la lógica de
> `DataConsistencyService.resolveConflictStatic`. Se ejecutan con
> `flutter test` y forman parte del repositorio del Anexo D."*

(Opcional: si tienes el computador a mano, abre terminal y ejecuta:
`cd <proyecto> && flutter test` para mostrar que pasan los 36.)

---

## 🚨 SI ALGO FALLA DURANTE LA DEMO

### La app no abre
→ Cierra completamente y reabre. Si persiste, reinicia el dispositivo.

### El Wi-Fi del salón no funciona
→ Comparte datos móviles desde tu computador o desde otro teléfono.

### El emulador se cuelga
→ Salta el escenario de conflicto. Explica verbalmente cómo funciona
   apoyándote en el diagrama C.2 impreso.

### Los 50 batches no se procesan
→ Espera 30 segundos. Si no procesan, fuerza un cierre y reapertura
   de la app — la cola persiste, se reanudará. Mientras esperas,
   explica el patrón Queue-Based Load Leveling.

### Te quedas en blanco
→ Vuelve al guion paso a paso. No improvises. Lee este documento.

---

## 🎓 Tip final de comunicación

**No leas literalmente los textos** que están entre comillas — son guías.
Léelos en voz alta antes de la defensa varias veces para que te salgan
naturales.

**Si te trabas**, di:

> *"Permítanme demostrarlo directamente en la app."*

Y procede con la acción siguiente. La demo en vivo cubre cualquier
trabazón verbal.

**Mucho éxito, Stalin.** 🚀

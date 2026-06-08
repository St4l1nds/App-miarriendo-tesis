# 🎓 GUÍA DE PRUEBAS — Proyecto de Tesis

## Sistema de Arriendo de Departamentos con Arquitectura Offline-First

Esta guía te lleva paso a paso por todas las pruebas que debes ejecutar y capturar para la defensa de tesis. Sigue cada sección en orden.

---

## 📋 Pre-requisitos

- ✅ APK compilado en: `build\app\outputs\flutter-apk\app-debug.apk` (204 MB)
- ✅ Un dispositivo Android físico (recomendado) o emulador con conexión Wi-Fi
- ✅ Cable USB para instalar el APK
- ✅ Acceso a la cuenta `prueba@gmail.com` (la cuenta owner actual)
- ✅ Cuenta de Gmail/email nueva para `prueba1@gmail.com` (puede ser cualquier email que controles)

---

## 🔧 PASO 0 — Instalación

```bash
adb install build\app\outputs\flutter-apk\app-debug.apk
```

O copia el APK al teléfono por USB/Drive y ábrelo desde el explorador de archivos.

> ⚠️ Es probable que Android te pida confirmar la instalación de "apps de fuentes desconocidas". Acepta.

---

## 🔐 PASO 1 — Crear la cuenta `prueba1@gmail.com`

### ⚠️ ACLARACIÓN IMPORTANTE SOBRE LA CONTRASEÑA

Tu app tiene una **política de seguridad** que exige:
- Mínimo **8 caracteres**
- Al menos **una letra**
- Al menos **un número**

La contraseña `qwerty` **NO va a pasar** (solo 6 caracteres, sin números). Es parte del Capítulo 4 de tu tesis (RNF-03 de seguridad).

**📌 Recomendación**: Usa una contraseña como `qwerty12` o `qwerty1234`. Es prácticamente igual a `qwerty` pero cumple la política.

### Procedimiento

#### 1.1 — Autorizar el nuevo correo (necesita estar logueado como owner)

1. Abre la app y haz login con **`prueba@gmail.com`** (la cuenta owner actual)
2. Toca el icono de perfil (arriba a la derecha en cualquier pantalla, o navegando a Perfil)
3. En la sección **"Cuentas autorizadas"** verás tu correo marcado como `OWNER`
4. Toca el botón azul **"Agregar correo autorizado"**
5. Escribe `prueba1@gmail.com`
6. Toca **Agregar**

Deberías ver un SnackBar verde diciendo *"prueba1@gmail.com ahora puede acceder a la app"*.

📸 **Captura 1**: tarjeta "Cuentas autorizadas" mostrando ambos correos

#### 1.2 — Cerrar sesión y registrar el nuevo usuario

1. En la misma pantalla de Perfil, toca **"Cerrar sesión"** → Confirmar
2. En la pantalla de Login, toca **"Regístrate aquí"** (texto azul subrayado)
3. Llena el formulario:
   - **Nombre**: `Usuario Prueba`
   - **Correo**: `prueba1@gmail.com`
   - **Contraseña**: `qwerty12` (o la que elegiste)
   - **Confirmar contraseña**: `qwerty12`
4. Toca **REGISTRARSE**

Te debería loguear automáticamente.

📸 **Captura 2**: pantalla de Login mostrando el nombre `prueba1@gmail.com`

---

## 🏠 PASO 2 — Setup de datos de prueba

Antes de medir métricas, necesitas crear datos mínimos para poder hacer pagos.

### 2.1 — Crear una ubicación

1. Tab **Ubicaciones** (4° del menú inferior)
2. Toca el botón **+** y crea una nueva ubicación llamada `Edificio Tesis`
3. Adentro, toca **+** y crea una unidad:
   - Nombre: `Apt 101`
   - Precio mensual: `300`
   - Día de cobro: `1`

📸 **Captura 3**: lista de ubicaciones con `Edificio Tesis` y su unidad

### 2.2 — Crear un residente

1. Tab **Residentes** (2° del menú)
2. Toca **+** y crea:
   - Nombre: `Juan Pérez Prueba`
   - Teléfono: `0991234567`
   - Cédula: `1700000001`
   - Email: (opcional)
3. Una vez creado, abre su detalle
4. Toca **Asignar unidad** → elige `Apt 101` del `Edificio Tesis`

📸 **Captura 4**: detalle del residente con su unidad asignada

---

## 📊 PASO 3 — Pruebas funcionales (Capítulo 6.1 de la tesis)

> *"Se diseñaron y ejecutaron pruebas de caja negra y pruebas de integración sobre los flujos principales del sistema."*

### 3.1 — Crear un cargo manual

1. Tab **Pagos** → Pestaña **Pendientes**
2. Botón **+** flotante → **Nuevo cargo**
3. Selecciona `Juan Pérez Prueba`
4. Monto: `300`
5. Descripción: `Arriendo Marzo 2026`
6. Confirma

📸 **Captura 5**: tarjeta del cargo pendiente con chip rojo "VENCIDO" o naranja "ATRASADO"

### 3.2 — Pagar el cargo

1. En la misma tarjeta de pendientes, toca **Registrar pago**
2. Verás que el monto se pre-rellena automáticamente con `$300` (esto es el fix de pre-llenar que hicimos)
3. Selecciona método de pago: `Efectivo`
4. Confirma

📸 **Captura 6**: el cargo desapareció de Pendientes y aparece en Historial con chip "PAGADO"

---

## 🔌 PASO 4 — Prueba OFFLINE (Capítulo 6.2 de la tesis) ⭐ CLAVE

> *"Se activó Modo Avión en el dispositivo y se procedieron a registrar 50 transacciones continuas."*

### 4.1 — Activar Modo Avión

1. Desliza desde arriba en tu Android → toca **Modo Avión** (icono de avión)
2. Espera unos segundos — la app debería mostrar el banner naranja `Sin conexión`

📸 **Captura 7**: banner naranja "Sin conexión a internet" en la parte superior

### 4.2 — Ejecutar la prueba automatizada de 50 transacciones

1. Tab **Sync** (último del menú inferior, icono de nube)
2. Busca la tarjeta morada **"Ejecutor de pruebas (Cap. 6 tesis)"**
3. En el selector de tamaño, elige **50**
4. Toca **"Ejecutar prueba"**
5. Espera 1-3 segundos a que aparezcan los resultados

📸 **Captura 8**: tarjeta morada con los resultados:
- Transacciones generadas: **50**
- Encoladas (offline): **50**
- Tiempo total de generación: **{XXX} ms**
- Promedio por transacción: **{X.X} ms**
- Tasa de aceptación: **100.0%**

📌 **ANOTA**: el tiempo total de generación → este es uno de los números para tu Capítulo 6.6.

### 4.3 — Verificar que se encolaron las 50 transacciones

1. Sube en la pantalla Sync hasta ver la tarjeta **"Cambios pendientes"**
2. Debe mostrar **50 pendientes**

📸 **Captura 9**: tarjeta de pendientes mostrando los 50 batches en cola

### 4.4 — Verificar la cola persistente (Cap. 2.2.4)

1. **Cierra la app por completo** (deslizar hacia arriba desde el botón de tareas)
2. Vuelve a abrirla
3. Login con `prueba1@gmail.com`
4. Tab **Sync** → la cola **DEBE seguir mostrando 50 pendientes**

📸 **Captura 10**: la cola persistió tras cerrar la app

### 4.5 — Desactivar Modo Avión y medir latencia REAL

1. Desliza desde arriba → desactiva **Modo Avión**
2. Inmediatamente regresa a la app → tab **Sync**
3. Verás el icono de sincronización girando arriba
4. **Cronometra** con tu reloj/celular cuánto tarda en procesar las 50 (banner desaparece)
5. Una vez procesado, mira la tarjeta de **"Métricas de evaluación"** arriba

📸 **Captura 11**: tarjeta de Métricas con valores reales actualizados:
- **Latencia promedio reciente**: `{XXX} ms`
- **Latencia mediana reciente**: `{XXX} ms`
- **Latencia máxima registrada**: `{X.X} s` ← número clave para el RNF-02
- **Lote más grande procesado**: `50 mutaciones`
- **Muestras de latencia**: `XX / 50`
- **Tasa de sincronización exitosa**: `100%`
- **Tasa de conflictos**: `0%`

📌 **ANOTA TODOS LOS NÚMEROS**: estos reemplazan las cifras estimadas (720ms, 2.15s, 100%, 3.8%) del PDF actual.

---

## ⚔️ PASO 5 — Prueba de conflictos (Capítulo 6.4) ⭐ CLAVE

> *"Se forzó un escenario de concurrencia simulando el trabajo de dos administradores sobre el mismo registro"*

### 5.1 — Preparar el escenario

Necesitas DOS dispositivos (o uno físico + un emulador), ambos logueados con la misma cuenta (o cuentas autorizadas distintas).

**Setup**:
- **Dispositivo A**: tu teléfono con `prueba1@gmail.com`
- **Dispositivo B**: emulador Android Studio o segundo teléfono con `prueba@gmail.com`

### 5.2 — Generar el conflicto

1. Ambos dispositivos abren el mismo residente (`Juan Pérez Prueba`)
2. **Dispositivo A**: activa Modo Avión, edita el nombre a `Juan Pérez Modificado A`, guarda (queda encolado)
3. **Dispositivo B** (online): edita el nombre a `Juan Pérez Modificado B`, guarda (se aplica directo)
4. **Dispositivo A**: desactiva Modo Avión
5. El motor intenta sincronizar la mutación de A → **detecta el conflicto** (syncVersion diferente)

### 5.3 — Verificar la resolución Server Wins

1. En el Dispositivo A, ve a tab **Sync** → tarjeta roja **"Conflictos detectados"**
2. Debes ver el conflicto registrado
3. Toca el icono del ojo (Ver detalle)
4. Verás:
   - Mensaje: *"Otro dispositivo actualizó {path} antes de esta sincronización"*
   - **Política de resolución**: *"Regla Server Wins aplicada vía DataConsistencyService.resolveConflict(). Documentos resueltos: 1 de 1. Para información financiera se mantiene como válido el dato del servidor."*

📸 **Captura 12**: detalle del conflicto mostrando que se invocó `DataConsistencyService.resolveConflict()`

5. Regresa al detalle del residente → el nombre debe ser `Juan Pérez Modificado B` (lo que ganó del Dispositivo B)

📸 **Captura 13**: el nombre final es el del Dispositivo B (Server Wins funcionó)

### 5.4 — Marcar el conflicto como revisado

1. Toca **"Marcar como revisado"**
2. El conflicto desaparece del log

📸 **Captura 14**: log de conflictos vacío después de la resolución

---

## 🔄 PASO 6 — Prueba de recuperación de conexión (Cap. 6.3)

### 6.1 — Generar pagos durante intermitencia

1. Crea 5 cargos seguidos en el Dispositivo A
2. Mientras estás en el segundo, activa Modo Avión
3. Continúa creando hasta llegar a 5
4. Espera 30 segundos
5. Desactiva Modo Avión
6. Observa cómo la cola se procesa automáticamente

📸 **Captura 15**: progresión: banner offline → banner sincronizando → todo verde

---

## 📈 PASO 7 — Capturar datos finales para el PDF

Después de todas las pruebas anteriores, ve a **Sync** → tarjeta **"Métricas de evaluación"** y anota:

| Métrica del PDF (Cap. 6.6) | Valor estimado actual | Tu valor REAL medido |
|---|---|---|
| Latencia para lotes pequeños (1-5) | 720 ms | `_______ ms` |
| Latencia para lote de 50 (RNF-02 <3s) | 2.15 s | `_______ s` |
| Tasa de sincronización exitosa | 100% | `_______%` |
| Tasa de conflictos | 3.8% | `_______%` |
| Operaciones offline encoladas (total) | 500 | `_______` |
| Lote más grande procesado | 50 | `_______` |

📸 **Captura 16**: pantalla completa de Métricas como evidencia de los números reales

---

## 📝 PASO 8 — Actualizar el PDF de tesis

Con todos los números reales anotados, abre tu PDF de tesis y actualiza:

### En el Capítulo 6.6:
- **6.6.1 Latencia**: reemplaza "720 ms" y "2.15 segundos" por tus valores reales
- **6.6.2 Consistencia**: confirma "100%" o ajusta según tu medición
- **6.6.3 Tasa de conflictos**: reemplaza "3.8%" por el valor real
- **6.6.4 Tasa de éxito**: reemplaza "481 de 500" por tus números reales

### En el Anexo B (Manual técnico), corrige las dependencias:
**Reemplaza**:
> `sqflite / hive: Para la persistencia de la base de datos local`

**Por**:
> `shared_preferences + flutter_secure_storage (^9.2.2): para persistencia local cifrada con AES-256 vía EncryptedSharedPreferences (Android Keystore) e iOS Keychain. Reemplaza las anteriores opciones SQLite/Hive por ofrecer cifrado en reposo a nivel de plataforma sin overhead de ORM, suficiente para el volumen transaccional de la app.`

### En el Capítulo 6.2 (opcional pero recomendado):
Agrega una mención al **Ejecutor de pruebas integrado**:
> *"La aplicación incluye un ejecutor de pruebas automatizado en la pantalla de Sincronización (Cap. 5.5) que permite reproducir el escenario de 50 transacciones offline con un click, generando datos sintéticos en la colección `_evaluation_test` sin contaminar los datos reales. Este ejecutor fue utilizado para capturar las métricas reportadas en la sección 6.6."*

---

## ✅ Checklist final antes de la defensa

- [ ] APK instalado en el dispositivo de demo
- [ ] Cuenta `prueba1@gmail.com` creada y funcionando
- [ ] Al menos 1 residente + 1 unidad creados
- [ ] Al menos 1 pago registrado y visible en historial
- [ ] Capturas 1-16 organizadas en una carpeta
- [ ] Números reales del Paso 7 anotados
- [ ] PDF actualizado con los números reales (Paso 8)
- [ ] Demo de Modo Avión practicada (5 pagos offline → sync exitosa)
- [ ] Demo de conflicto practicada (al menos 1 conflicto Server Wins resuelto)

---

## 🎤 Tips para la defensa oral

### Si te preguntan sobre…

**"¿Dónde está la clase `DataConsistencyService`?"**
→ Abre `lib/core/sync/data_consistency_service.dart`, muéstrales `resolveConflict()` línea ~55

**"¿Cómo demuestras que `Server Wins` funciona?"**
→ Abre la app, ve a Sync, muéstrales el log de conflictos con la política de resolución que dice *"Regla Server Wins aplicada vía DataConsistencyService.resolveConflict()"*

**"¿El cifrado AES-256 está realmente activo?"**
→ Muestra `pubspec.yaml` (línea con `flutter_secure_storage`) y `offline_sync_service.dart` línea ~52 con el comentario `AndroidOptions(encryptedSharedPreferences: true)`

**"¿De dónde salieron tus métricas?"**
→ Ejecutas en vivo el botón **"Ejecutar prueba"** en la tab Sync con `count=50` mientras estás en Modo Avión. Después desactivas Modo Avión y ven la latencia real en la tarjeta de Métricas.

**"¿Por qué `shared_preferences` y no SQLite?"**
→ Para el volumen de datos de la app (cola de mutaciones JSON, no consultas relacionales), `shared_preferences` cifrado con `flutter_secure_storage` ofrece la misma persistencia con menos overhead y cumple el RNF-03 (AES-256 vía Android Keystore) sin necesidad de un motor SQL completo.

---

## 📞 Si algo falla

| Problema | Solución |
|---|---|
| `flutter build apk` falla con error SSL | Ya está resuelto vía `android/thesis-cacerts.jks`. Si persiste: `flutter clean && flutter pub get && flutter build apk --debug` |
| Login dice "no autorizada" para `prueba1@gmail.com` | Confirma que el correo está en `app_security/access` → `authorizedEmails` en Firestore (vía Paso 1.1) |
| La contraseña `qwerty12` da error de política | Verifica que tenga 8+ caracteres y al menos 1 letra + 1 número |
| Los conflictos no se generan | Asegúrate de tener dos dispositivos editando el MISMO registro y solo uno offline |
| El ejecutor de pruebas no muestra resultados | Verifica conexión a Firestore (en línea para ver el guardado real) |

---

## 🚀 Listo

Si completas todos los pasos de esta guía, tendrás:
- **16 capturas** que demuestran cada afirmación de tu tesis
- **Números reales** medidos en tu propio dispositivo
- **Un PDF coherente** con la implementación
- **Defensa fluida** ante cualquier pregunta técnica

**Mucho éxito en tu defensa, Stalin.** 🎓

# Informe tecnico final - Auditoria tesis vs. proyecto

**Estado del codigo**: listo para tesis. `flutter analyze` sin issues, 36 tests unitarios pasando y APK debug generado correctamente.
**Estado del documento Word/PDF**: pendiente de completar con capturas, diagramas, metricas reales y enlace de repositorio.
**Plan aprobado contrastado**: el proyecto implementa el alcance aprobado: residentes, unidades, pagos transaccionales, trabajo offline, cola pendiente, sincronizacion, Server Wins, trazabilidad y metricas.

---

## Resumen ejecutivo

| Categoria | Estado |
|---|---|
| Requerimientos funcionales del plan aprobado | Cumplidos en codigo |
| Requerimientos no funcionales | Implementados, pero RNF de rendimiento debe medirse en dispositivo real |
| Arquitectura offline-first | Implementada sobre Firestore + motor propio |
| Control de conflictos | Implementado con `syncVersion` + `expectedSyncVersion` en `update`, `patch` y `delete` |
| Seguridad local | `flutter_secure_storage` con EncryptedSharedPreferences / Keychain |
| Evidencia automatizada | 36 tests unitarios |
| Evidencia empirica de tesis | Pendiente de ejecutar y documentar |

El codigo ya no debe vender metricas especulativas como resultados reales. La tesis debe presentar las pruebas reales que se ejecuten en el dispositivo.

---

## Cambios tecnicos ya cerrados

1. **OCC real en flujos de negocio**
   - `PendingSyncMutation.patch` ahora conserva `expectedSyncVersion`.
   - `OfflineSyncService._applyBatch` valida version en `patch`, igual que en `update` y `delete`.
   - Repositorios de residentes, unidades y pagos consultan el estado actual del documento antes de encolar cambios criticos.

2. **NetworkListener integrado**
   - `OfflineSyncService` usa `NetworkListener` para detectar conectividad con una abstraccion clara.
   - El listener puede disparar `processPendingBatches()` cuando la red vuelve.

3. **Versionado y datos consistentes**
   - Las creaciones inicializan `syncVersion = 1`.
   - Las actualizaciones incrementan `syncVersion` si el repositorio no lo envia explicitamente.
   - Los residentes nuevos guardan tambien su `id` en el payload.

4. **Android minimo para cifrado**
   - `android/app/build.gradle.kts` usa `minSdk = maxOf(flutter.minSdkVersion, 23)`.
   - Esto garantiza API 23+ para EncryptedSharedPreferences sin pelear con el migrador de Flutter.

5. **Tests reforzados**
   - Se agregaron pruebas para verificar que `patch` conserva `expectedSyncVersion`.
   - Se agrego prueba para version esperada en creaciones antes de consolidar.

---

## Evidencia de verificacion ejecutada

```bash
flutter analyze
flutter test --reporter expanded
flutter build apk --debug
```

Resultado verificado:

- `flutter analyze`: sin problemas.
- `flutter test`: 36 tests pasando.
- `flutter build apk --debug`: APK generado correctamente.

---

## Lo que falta en el documento de tesis

### 1. Metricas reales del Capitulo 6.6

Todavia no debes afirmar valores como si fueran resultados empiricos si no los ejecutaste. Reemplaza cualquier valor especulativo por resultados medidos.

Debes medir como minimo:

- Latencia promedio de sincronizacion.
- Latencia maxima.
- Porcentaje de sincronizacion exitosa.
- Tasa de conflictos.
- Tiempo de recuperacion tras volver la conexion.
- Consistencia local-cloud despues de sincronizar.

### 2. Capturas de Anexo A

Faltan capturas reales de la aplicacion:

- Login.
- Lista de residentes.
- Crear/editar residente.
- Lista de unidades.
- Registrar pago/cargo.
- Banner offline.
- Icono de sincronizacion procesando.
- Pantalla de estado de sincronizacion.
- Conflicto registrado en la pantalla de sincronizacion.
- Historial de pagos o estado financiero del residente.

### 3. Diagramas de Anexo C

Faltan imagenes finales:

- Diagrama de casos de uso.
- Diagrama de secuencia de conflicto Server Wins.
- Modelo NoSQL / colecciones Firestore.
- Opcional recomendable: diagrama de arquitectura offline-first.

### 4. Repositorio de Anexo D

El Word todavia necesita el enlace real a GitHub/GitLab y un repositorio limpio, sin secretos.

### 5. Correcciones de redaccion tecnica

Reemplazos que deben quedar en el Word:

| Donde | Evitar | Usar |
|---|---|---|
| Cap. 5 / Anexo B | `sqflite / hive` | `shared_preferences + flutter_secure_storage + cache Firestore` |
| Cap. 5.3 | `UUIDs` si no se explica | `identificadores unicos generados por Firestore / IDs deterministas transaccionales` |
| Cap. 6.6 | `500 ciclos automatizados con Network Throttler` si no se hizo | `ciclos ejecutados manualmente alternando Modo Avion y verificando SyncEvaluationMetrics` |
| Cap. 4.2.2 | `NetworkListener` inexistente | ahora si puede decir `NetworkListener`, porque existe en codigo |
| Cap. 6.2 | `PaymentStatus.pending` | `PaymentSyncStatus.pending` |

---

## Checklist final del proyecto

### Codigo

- [x] Analisis estatico sin errores.
- [x] Tests unitarios pasando.
- [x] APK debug compilado.
- [x] OCC aplicado tambien a `patch`.
- [x] `NetworkListener` integrado.
- [x] `minSdk` protegido para API 23+.
- [ ] APK probado por el tesista en telefono fisico.
- [ ] Repositorio GitHub/GitLab creado y compartido.

### Documento

- [ ] Insertar capturas reales.
- [ ] Insertar diagramas finales.
- [ ] Reemplazar metricas especulativas por metricas reales.
- [ ] Agregar enlace del repositorio.
- [ ] Revisar que no queden placeholders.
- [ ] Alinear conclusiones con resultados medidos.

### Defensa

- [ ] APK instalado.
- [ ] Usuario administrador listo.
- [ ] Datos de prueba cargados.
- [ ] Demo offline ensayada.
- [ ] Demo de conflicto ensayada con dos dispositivos o dos sesiones.
- [ ] Tabla de mediciones disponible como respaldo.

---

## Veredicto

El proyecto de codigo queda en estado defendible para una tesis offline-first. Lo pendiente fuerte ya no es arquitectura ni implementacion: es evidencia academica final. Para cerrar al 100%, el Word debe completarse con capturas, diagramas, metricas reales y anexos verificables.

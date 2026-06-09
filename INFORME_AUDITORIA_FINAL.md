# Informe tecnico final - Estado del proyecto de tesis

## Resumen ejecutivo

El proyecto `app-mi-arriendo-version-tesis` queda en estado defendible para la presentacion de tesis. La aplicacion implementa el alcance tecnico aprobado: gestion de residentes, unidades, cargos, pagos, operacion offline-first, cola local de mutaciones, sincronizacion automatica, deteccion de conflictos con `syncVersion`, politica Server Wins, metricas de evaluacion y pruebas unitarias de reglas criticas.

## Verificacion tecnica ejecutada

Validaciones ejecutadas sobre el proyecto:

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test --reporter expanded
flutter build apk --debug
```

Resultado:

- Formato Dart: sin archivos pendientes de formatear.
- Analisis estatico: sin issues.
- Pruebas unitarias: 36 pruebas aprobadas.
- Build Android debug: APK generado correctamente.

## Estado del repositorio

Repositorio remoto:

```text
https://github.com/St4l1nds/App-miarriendo-tesis
```

La rama `main` contiene el proyecto Flutter de tesis y esta preparada para revision tecnica.

Se versionan los archivos necesarios para reproducibilidad Android:

- `android/gradlew`
- `android/gradlew.bat`
- `android/gradle/wrapper/gradle-wrapper.jar`
- `android/gradle/wrapper/gradle-wrapper.properties`

No se versionan archivos privados ni generados:

- `_tesis_work/`
- documentos Word/PDF
- APK/AAB generados
- `lib/firebase_options.dart`
- `android/app/google-services.json`
- `ios/Runner/GoogleService-Info.plist`
- `.env`
- keystores, truststores, `.jks`, `.p12`, `.pem`
- `local.properties`
- `build/`

## Componentes implementados

### Offline-first

- Cache local de Cloud Firestore con `persistenceEnabled = true`.
- Cola propia de mutaciones mediante `PendingSyncBatch`.
- Persistencia segura de cola, conflictos, metricas y auditoria con `flutter_secure_storage`.
- Fusion reactiva de datos remotos/cache con operaciones locales pendientes.

### Sincronizacion

- `OfflineSyncService` como motor central.
- `NetworkListener` para detectar recuperacion de conectividad.
- Procesamiento automatico de cola al recuperar conexion.
- Metricas de latencia, operaciones evaluadas, sincronizadas, fallidas, conflictos y reconexiones.

### Consistencia y conflictos

- `syncVersion` como token monotonicamente creciente.
- `expectedSyncVersion` en mutaciones criticas.
- Deteccion de divergencia antes de aplicar cambios.
- Registro persistente de conflictos.
- Resolucion determinista Server Wins mediante `DataConsistencyService.resolveConflictStatic`.

### Modulos funcionales

- Autenticacion con Firebase Auth y Google Sign-In.
- Control de acceso con documento `app_security/access`.
- Gestion de residentes activos e inactivos.
- Gestion de unidades y ubicaciones.
- Registro de cargos, pagos, abonos y reversos financieros.
- Pantalla Sync con cola, historial, conflictos, metricas y ejecutor de pruebas de tesis.

## Cobertura de pruebas

Las pruebas unitarias cubren:

- Estados de sincronizacion de pagos.
- Resolucion Server Wins.
- Deteccion de conflictos por `syncVersion`.
- Serializacion de `PendingSyncBatch`.
- Conservacion de `expectedSyncVersion`.
- Metricas de sincronizacion.
- Estados de conectividad.
- Reglas financieras: pago completo, abono parcial, saldo a favor, cargo pendiente y reversos.

## Limitaciones tecnicas documentadas

El proyecto queda listo para tesis, manteniendo como limitaciones conocidas:

- La ejecucion de sincronizacion en segundo plano profundo depende de politicas del sistema operativo.
- La cola local usa la hora del dispositivo para orden cronologico.
- Archivos binarios pesados offline requieren una estrategia futura de chunking.
- El repositorio publico no incluye configuracion privada de Firebase; cada entorno debe generar sus propios archivos con FlutterFire CLI.

## Veredicto

El codigo esta listo para presentacion de tesis. No se detectan errores de analisis estatico, las pruebas pasan, el APK compila y el repositorio publico no expone credenciales ni documentos privados.

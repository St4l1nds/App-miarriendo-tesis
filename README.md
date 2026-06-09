# Mi Arriendo - App de tesis

Aplicacion movil Flutter para la gestion de arriendos, residentes, unidades, cargos y pagos, desarrollada como proyecto de tesis con una arquitectura offline-first sobre Firebase.

## Objetivo

El proyecto permite administrar informacion de arriendos desde un dispositivo movil, incluso cuando no hay conexion a Internet. Las operaciones realizadas sin conexion se almacenan localmente y se sincronizan automaticamente con Cloud Firestore al recuperar conectividad.

## Funcionalidades principales

- Autenticacion con Firebase Auth y Google Sign-In.
- Gestion de residentes activos e inactivos.
- Gestion de unidades y ubicaciones.
- Registro de cargos, pagos, abonos y saldos pendientes.
- Historial financiero por residente.
- Cola offline de operaciones pendientes.
- Sincronizacion automatica al reconectar.
- Deteccion de conflictos mediante `syncVersion`.
- Politica de resolucion Server Wins para conservar el dato remoto confirmado.
- Pantalla de metricas para pruebas reales del capitulo VI de la tesis.
- Pruebas unitarias enfocadas en reglas offline-first, serializacion, conflictos y metricas.

## Arquitectura

El codigo esta organizado por capas y funcionalidades:

- `lib/core`: servicios compartidos, sincronizacion, constantes y widgets globales.
- `lib/features`: modulos funcionales de autenticacion, residentes, pagos, unidades y sync.
- `lib/models`: modelos de dominio usados por la aplicacion.
- `test`: pruebas unitarias de reglas de negocio y arquitectura offline-first.

La persistencia principal usa Cloud Firestore. Para operacion offline se combina la cache local de Firestore con una cola propia de mutaciones persistida de forma segura en el dispositivo.

## Tecnologias

- Flutter / Dart
- Firebase Auth
- Cloud Firestore
- Firebase Storage
- Provider
- Connectivity Plus
- Flutter Secure Storage
- Shared Preferences
- UUID v4

## Configuracion local

Este repositorio no incluye claves ni archivos privados de Firebase.

Antes de ejecutar la app, cada entorno debe generar sus propios archivos:

- `lib/firebase_options.dart`
- `android/app/google-services.json`
- `ios/Runner/GoogleService-Info.plist`

Una forma recomendada es usar FlutterFire CLI:

```bash
flutterfire configure
```

Luego instalar dependencias:

```bash
flutter pub get
```

Ejecutar la aplicacion:

```bash
flutter run
```

## Verificacion

Comandos usados para validar el proyecto:

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test --reporter expanded
flutter build apk --debug
```

## Alcance academico

Este repositorio contiene el codigo fuente del proyecto de tesis. No se versionan documentos Word, PDF de tesis, capturas privadas, APK generados ni credenciales/API keys.

# <h1 align="center"> 📍 GPS Aura - Geolocalización en Tiempo Real con Flutter / Codex 💜 </h1>

## Descripción

Aplicación móvil desarrollada con Flutter y Dart que utiliza las capacidades de geolocalización del dispositivo para obtener y mostrar la ubicación actual del usuario en tiempo real, con soporte para seguimiento continuo en segundo plano mediante un Foreground Service de Android.

La aplicación permite:

- Solicitar permisos de ubicación en primer y segundo plano
- Obtener coordenadas GPS precisas mediante stream continuo
- Mostrar latitud, longitud y precisión actuales
- Mostrar la hora de la última actualización
- Iniciar y detener el seguimiento GPS en primer y segundo plano
- Registrar un historial persistente de ubicaciones obtenidas
- Mantener el seguimiento activo incluso con la app minimizada mediante un Foreground Service
- Mostrar notificación persistente con coordenadas actualizadas durante el seguimiento
- Guardar el historial localmente con `shared_preferences` (hasta 80 registros)
- Reanudar el seguimiento automáticamente al reiniciar el dispositivo (`RECEIVE_BOOT_COMPLETED`)

---

## Autora

- Nayely Ayol

---

## Tecnologías utilizadas

- Flutter
- Dart
- Geolocator / Geolocator Android
- Flutter Background Service
- Shared Preferences
- Intl
- Android Studio

---

## Herramienta de IA utilizada

Este proyecto fue desarrollado utilizando **Codex** como herramienta de asistencia para la generación y optimización del código fuente.

---

## Funcionalidades

- Obtención de ubicación GPS en tiempo real mediante stream continuo
- Solicitud automática de permisos de ubicación en primer y segundo plano
- Validación de coordenadas y manejo de errores GPS
- Visualización de precisión GPS y velocidad
- Panel de permisos con acceso directo a ajustes de app y ajustes de GPS
- Seguimiento GPS en segundo plano con `FlutterBackgroundService` como Foreground Service
- Canal de notificación `gps_tracker_location` creado desde `MainActivity.kt`
- Notificación persistente con coordenadas actualizadas en tiempo real
- Historial persistente de ubicaciones (últimos 80 puntos guardados con `shared_preferences`)
- Interfaz moderna y responsiva con Material 3 y paleta púrpura/rosado
- Ícono personalizado y splash screen configurados
- Inicio automático del servicio al encender el dispositivo

---

## Proceso de desarrollo

### 1. Creación del proyecto con Codex

Para el desarrollo de la aplicación se utilizó **Codex** como asistente de programación.

#### Prompt utilizado

Se ingresó el siguiente prompt para generar la aplicación:

```text
Crea una aplicación Flutter que obtenga la ubicación GPS actual usando Capacitor Geolocation y geolocator, con manejo de permisos y errores. Una interfaz clara y con componentes bien distribuidos, colores que combinen tonos morados claros y oscuros, y corales claros, no muy saturado e icono y splash screen. Y que funcione en segundo plano y registra correctamente las ubicaciones, pese a que la aplicación esté minimizada. 
```

#### Generación automática del código

Codex analizó el requerimiento y generó automáticamente la lógica necesaria para:

- Solicitar permisos de ubicación en primer y segundo plano.
- Obtener coordenadas GPS mediante stream continuo.
- Validar los datos obtenidos y manejar errores de geolocalización.
- Mostrar información detallada de la ubicación en tiempo real.
- Diseñar una interfaz moderna con Material 3.


<img width="886" height="394" alt="image" src="https://github.com/user-attachments/assets/d605f0ee-77da-4bac-94f1-b9efcf58c0f5" />


#### Implementación del seguimiento en segundo plano

Posteriormente se amplió la funcionalidad para incorporar el seguimiento continuo mediante `FlutterBackgroundService`, integrando un canal de notificación personalizado definido directamente en `MainActivity.kt` para garantizar compatibilidad con Android 8+.

#### Ejecución del proyecto

Una vez finalizada la generación del código, se ejecutó la aplicación mediante:

```bash
flutter run
```

Posteriormente se verificó el correcto funcionamiento de la interfaz y de la lectura GPS.

<img width="886" height="585" alt="image" src="https://github.com/user-attachments/assets/17b4702a-7277-462e-ac4b-4d421030fe01" />


---

### 2. Instalación de dependencias

```bash
flutter pub get
```

Dependencias del proyecto (`pubspec.yaml`):

```yaml
dependencies:
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.8
  flutter_background_service: ^5.1.0
  flutter_background_service_android: ^6.3.1
  geolocator: ^14.0.3
  geolocator_android: ^5.0.3
  intl: ^0.20.3
  shared_preferences: ^2.5.5
```

---

### 3. Configuración de permisos Android

Archivo:

```
android/app/src/main/AndroidManifest.xml
```

Permisos agregados:

```xml
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_LOCATION" />
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
<uses-permission android:name="android.permission.WAKE_LOCK" />
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED" />
```

Servicio de segundo plano registrado dentro de `<application>`:

```xml
<service
    android:name="id.flutter.flutter_background_service.BackgroundService"
    android:foregroundServiceType="location"
    android:exported="true"
    tools:replace="android:exported" />
```

---

### 4. Configuración del canal de notificación (`MainActivity.kt`)

El canal de notificación requerido por el Foreground Service se crea directamente en `MainActivity.kt` para garantizar compatibilidad con Android 8 (Oreo) y versiones superiores:

```kotlin
package com.example.flutter_application_gps_ag

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannel()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "gps_tracker_location",
                "GPS Tracker",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Canal para seguimiento GPS en segundo plano"
                setShowBadge(false)
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(channel)
        }
    }
}
```

---

### 5. Implementación de geolocalización

Importaciones utilizadas:

```dart
import 'package:geolocator/geolocator.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
```

Verificación de permisos:

```dart
bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
LocationPermission permission = await Geolocator.checkPermission();
if (permission == LocationPermission.denied) {
  permission = await Geolocator.requestPermission();
}
```

Obtención continua de ubicación en primer plano:

```dart
_foregroundSubscription = Geolocator.getPositionStream(
  locationSettings: _foregroundLocationSettings(),
).listen((Position position) {
  final record = LocationRecord.fromPosition(position);
  _saveLocationRecord(record);
});
```

---

### 6. Implementación del seguimiento en segundo plano

El servicio en segundo plano se configura con `FlutterBackgroundService` antes de iniciar la app:

```dart
await service.configure(
  androidConfiguration: AndroidConfiguration(
    onStart: _onBackgroundServiceStart,
    autoStart: false,
    autoStartOnBoot: true,
    isForegroundMode: true,
    notificationChannelId: 'gps_tracker_location',
    initialNotificationTitle: 'GPS activo',
    initialNotificationContent: 'Registrando ubicaciones en segundo plano',
    foregroundServiceNotificationId: 912,
  ),
  ...
);
```

Inicio del seguimiento:

```dart
await FlutterBackgroundService().startService();
_startForegroundStream();
setState(() => _isTracking = true);
```

Detención del seguimiento:

```dart
await _foregroundSubscription?.cancel();
FlutterBackgroundService().invoke('stopService');
setState(() => _isTracking = false);
```

Durante el seguimiento se actualizan automáticamente:

- Coordenadas GPS, precisión y velocidad
- Hora de actualización
- Historial persistente (SharedPreferences)
- Notificación del sistema con coordenadas en tiempo real
- Estado visual del seguimiento (punto indicador en el header)

---

### 7. Persistencia del historial

Cada lectura GPS se almacena en `SharedPreferences` para consultar el historial entre sesiones.

Cada registro almacena:

- Latitud
- Longitud
- Precisión
- Velocidad
- Hora de captura (ISO 8601)

El historial conserva los últimos **80 puntos** y puede eliminarse con el botón **Limpiar**. Al iniciar la app, el historial se carga automáticamente desde almacenamiento local.

---

### 8. Manejo de errores

La aplicación incorpora validaciones y control de errores para distintos escenarios:

- GPS desactivado en el dispositivo
- Permisos denegados por el usuario
- Permisos denegados permanentemente (con botón directo a ajustes)
- Fallo en el stream de ubicación en primer o segundo plano
- Error al iniciar el servicio de fondo

---

## Interfaz principal

La interfaz permite al usuario:

- Ver el estado del seguimiento GPS con indicador visual (punto verde/rosado)
- Obtener su ubicación actual con un toque
- Iniciar el seguimiento GPS continuo (primer y segundo plano)
- Detener el seguimiento cuando lo desee
- Consultar el historial persistente de ubicaciones
- Visualizar latitud, longitud y precisión GPS en el header
- Gestionar permisos desde la propia app

Header con gradiente y métricas:

```dart
_MetricPill(label: 'Latitud', value: current!.latitude.toStringAsFixed(6)),
_MetricPill(label: 'Longitud', value: current!.longitude.toStringAsFixed(6)),
_MetricPill(label: 'Precision', value: '${current!.accuracy.toStringAsFixed(1)} m'),
```

Botones de acción principales:

```dart
FilledButton.icon(
  onPressed: isBusy ? null : onGetLocation,
  icon: Icon(Icons.my_location_rounded),
  label: Text('Ubicacion actual'),
),
FilledButton.tonalIcon(
  onPressed: isBusy || isTracking ? null : onStart,
  icon: Icon(Icons.play_arrow_rounded),
  label: Text('Iniciar seguimiento'),
),
IconButton.filledTonal(
  onPressed: isBusy || !isTracking ? null : onStop,
  icon: Icon(Icons.stop_rounded),
),
```

---

## Ejecución en dispositivo Android

Verificar dispositivo conectado:

```bash
flutter devices
```

Ejecutar en modo debug:

```bash
flutter run
```

Generar APK de release:

```bash
flutter clean
flutter pub get
flutter build apk --release
```

El APK generado se encuentra en:

```
build/app/outputs/flutter-apk/app-release.apk
```

---

## Capturas de la funcionalidad

| Sin ubicación obtenida | Seguimiento activo |
| :--------------------: | :----------------: |
| <img width="720" height="1600" alt="WhatsApp Image 2026-06-26 at 12 49 38 AM" src="https://github.com/user-attachments/assets/ba5ccee7-fa85-4804-8dfc-5bdabdb5f8c8" />| <img width="720" height="1600" alt="WhatsApp Image 2026-06-26 at 12 49 38 AM (1)" src="https://github.com/user-attachments/assets/bc6243d9-0657-44d4-8795-5f39a7e8acbd" />|

| Permisos | Historial de ubicaciones |
| :------: | :----------------------: |
| <img width="720" height="1600" alt="WhatsApp Image 2026-06-26 at 12 53 33 AM" src="https://github.com/user-attachments/assets/fa90f927-7b16-435e-a590-325037891275" />| <img width="720" height="1600" alt="WhatsApp Image 2026-06-26 at 12 49 38 AM (2)" src="https://github.com/user-attachments/assets/5c6522e9-a613-49e4-9cf6-53b131cf4a8c" />|

| Notificación en segundo plano | Ícono |
| :---------------------------: | :-----------: |
| <img width="720" height="1600" alt="WhatsApp Image 2026-06-26 at 12 49 38 AM (3)" src="https://github.com/user-attachments/assets/cafb1bb9-6f6f-43c7-99b8-e739d9b36d5b" />| <img width="720" height="1600" alt="WhatsApp Image 2026-06-26 at 12 51 04 AM" src="https://github.com/user-attachments/assets/fc711fcb-7614-40f8-9777-29d4b08d9779" />|

---

## Video de funcionamiento

- https://vt.tiktok.com/ZSCjEoaEx/

---

## Descarga la APK

- https://drive.google.com/drive/folders/1xEO-F8B-8T2HltvsaPEGCXxRJsV7I2yT?usp=sharing

---

## Resultados

- Se obtuvo correctamente la ubicación GPS del dispositivo mediante stream continuo en primer plano.
- Se implementó la solicitud y validación de permisos de ubicación en primer y segundo plano.
- Se visualizaron coordenadas geográficas precisas con actualización en tiempo real.
- Se implementó seguimiento GPS en segundo plano mediante `FlutterBackgroundService` como Foreground Service.
- Se configuró el canal de notificación `gps_tracker_location` en `MainActivity.kt` para Android 8+.
- Se mostró notificación persistente con coordenadas actualizadas durante el seguimiento.
- Se persistió el historial de ubicaciones con `shared_preferences`.
- Se implementó inicio automático del servicio al reiniciar el dispositivo.
- Se configuró el ícono personalizado y splash screen de la aplicación.
- Se obtuvo un APK funcional para dispositivos Android.
- Proyecto desarrollado con apoyo de **Codex**.

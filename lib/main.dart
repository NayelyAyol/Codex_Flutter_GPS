import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _historyKey = 'location_history';
const _maxStoredLocations = 80;
const _notificationChannelId = 'gps_tracker_location';
const _notificationId = 912;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _configureBackgroundService();
  runApp(const GpsTrackerApp());
}

Future<void> _configureBackgroundService() async {
  if (kIsWeb) return;

  final service = FlutterBackgroundService();
  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: _onBackgroundServiceStart,
      autoStart: false,
      autoStartOnBoot: true,
      isForegroundMode: true,
      notificationChannelId: _notificationChannelId,
      initialNotificationTitle: 'GPS activo',
      initialNotificationContent: 'Registrando ubicaciones en segundo plano',
      foregroundServiceNotificationId: _notificationId,
    ),
    iosConfiguration: IosConfiguration(
      autoStart: false,
      onForeground: _onBackgroundServiceStart,
      onBackground: _onIosBackground,
    ),
  );
}

@pragma('vm:entry-point')
Future<bool> _onIosBackground(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  return true;
}

@pragma('vm:entry-point')
void _onBackgroundServiceStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  StreamSubscription<Position>? subscription;

  Future<void> stop() async {
    await subscription?.cancel();
    if (service is AndroidServiceInstance) {
      await service.setAsBackgroundService();
    }
    service.stopSelf();
  }

  service.on('stopService').listen((_) => stop());

  if (service is AndroidServiceInstance) {
    await service.setAsForegroundService();
    service.setForegroundNotificationInfo(
      title: 'GPS activo',
      content: 'Esperando la primera ubicacion...',
    );
  }

  final permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    service.invoke('error', {'message': 'Permiso de ubicacion no disponible'});
    await stop();
    return;
  }

  subscription = Geolocator.getPositionStream(
    locationSettings: _backgroundLocationSettings(),
  ).listen(
    (position) async {
      final record = LocationRecord.fromPosition(position);
      await _saveLocationRecord(record);
      service.invoke('location', record.toJson());

      if (service is AndroidServiceInstance) {
        service.setForegroundNotificationInfo(
          title: 'GPS activo',
          content:
              '${record.latitude.toStringAsFixed(5)}, ${record.longitude.toStringAsFixed(5)}',
        );
      }
    },
    onError: (Object error) {
      service.invoke('error', {'message': error.toString()});
    },
  );
}

LocationSettings _foregroundLocationSettings() {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10,
      intervalDuration: const Duration(seconds: 12),
    );
  }

  return const LocationSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: 10,
  );
}

LocationSettings _backgroundLocationSettings() {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 15,
      intervalDuration: const Duration(seconds: 15),
    );
  }

  return const LocationSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: 15,
  );
}

Future<void> _saveLocationRecord(LocationRecord record) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final current = prefs.getStringList(_historyKey) ?? <String>[];
  final updated = <String>[
    jsonEncode(record.toJson()),
    ...current,
  ].take(_maxStoredLocations).toList();
  await prefs.setStringList(_historyKey, updated);
}

Future<List<LocationRecord>> _loadLocationHistory() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final values = prefs.getStringList(_historyKey) ?? <String>[];
  return values
      .map((value) => LocationRecord.fromJson(jsonDecode(value)))
      .toList();
}

class LocationRecord {
  const LocationRecord({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.speed,
    required this.timestamp,
  });

  factory LocationRecord.fromPosition(Position position) {
    return LocationRecord(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracy: position.accuracy,
      speed: position.speed,
      timestamp: position.timestamp,
    );
  }

  factory LocationRecord.fromJson(Map<String, dynamic> json) {
    return LocationRecord(
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      accuracy: (json['accuracy'] as num).toDouble(),
      speed: (json['speed'] as num).toDouble(),
      timestamp: DateTime.parse(json['timestamp'] as String),
    );
  }

  final double latitude;
  final double longitude;
  final double accuracy;
  final double speed;
  final DateTime timestamp;

  Map<String, dynamic> toJson() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'accuracy': accuracy,
      'speed': speed,
      'timestamp': timestamp.toIso8601String(),
    };
  }
}

class GpsTrackerApp extends StatelessWidget {
  const GpsTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF6D4A8D);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'GPS Aura',
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Roboto',
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ).copyWith(
          primary: const Color(0xFF5B3B77),
          secondary: const Color(0xFFE6A094),
          tertiary: const Color(0xFF9C7AC2),
          surface: const Color(0xFFFFF8FA),
        ),
        scaffoldBackgroundColor: const Color(0xFFF9F2FF),
      ),
      home: const TrackerHomePage(),
    );
  }
}

class TrackerHomePage extends StatefulWidget {
  const TrackerHomePage({super.key});

  @override
  State<TrackerHomePage> createState() => _TrackerHomePageState();
}

class _TrackerHomePageState extends State<TrackerHomePage> {
  StreamSubscription<Position>? _foregroundSubscription;
  StreamSubscription<Map<String, dynamic>?>? _serviceLocationSubscription;
  StreamSubscription<Map<String, dynamic>?>? _serviceErrorSubscription;
  List<LocationRecord> _history = <LocationRecord>[];
  LocationRecord? _current;
  String _status = 'Listo para solicitar ubicacion';
  String? _error;
  bool _isTracking = false;
  bool _isBusy = false;
  LocationPermission? _permission;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await _refreshPermission();
    await _refreshHistory();
    await _refreshServiceState();

    if (!kIsWeb) {
      final service = FlutterBackgroundService();
      _serviceLocationSubscription = service.on('location').listen((event) {
        if (event == null || !mounted) return;
        final record = LocationRecord.fromJson(event);
        setState(() {
          _current = record;
          _status = 'Ubicacion registrada en segundo plano';
          _error = null;
        });
        _refreshHistory();
      });

      _serviceErrorSubscription = service.on('error').listen((event) {
        if (event == null || !mounted) return;
        setState(() => _error = event['message']?.toString());
      });
    }
  }

  Future<void> _refreshPermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      setState(() {
        _permission = null;
        _error = 'El GPS del dispositivo esta desactivado.';
      });
      return;
    }

    final permission = await Geolocator.checkPermission();
    setState(() => _permission = permission);
  }

  Future<void> _refreshHistory() async {
    final history = await _loadLocationHistory();
    if (!mounted) return;
    setState(() {
      _history = history;
      _current ??= history.isEmpty ? null : history.first;
    });
  }

  Future<void> _refreshServiceState() async {
    if (kIsWeb) return;
    final running = await FlutterBackgroundService().isRunning();
    if (!mounted) return;
    setState(() {
      _isTracking = running;
      if (running) _status = 'Seguimiento activo';
    });
  }

  Future<bool> _ensurePermission({bool needsBackground = false}) async {
    setState(() {
      _isBusy = true;
      _error = null;
    });

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        setState(() => _error = 'Activa el GPS para registrar ubicaciones.');
        return false;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      setState(() => _permission = permission);

      if (permission == LocationPermission.denied) {
        setState(() => _error = 'Permiso de ubicacion rechazado.');
        return false;
      }

      if (permission == LocationPermission.deniedForever) {
        setState(() {
          _error = 'Permiso bloqueado. Abre ajustes y habilita ubicacion.';
        });
        return false;
      }

      if (needsBackground && permission != LocationPermission.always) {
        setState(() {
          _error =
              'Para registrar con la app minimizada, cambia el permiso a "Permitir siempre".';
        });
      }

      return true;
    } catch (error) {
      setState(() => _error = error.toString());
      return false;
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _getCurrentLocation() async {
    if (!await _ensurePermission()) return;

    setState(() {
      _isBusy = true;
      _status = 'Buscando senal GPS...';
    });

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: _foregroundLocationSettings(),
      );
      final record = LocationRecord.fromPosition(position);
      await _saveLocationRecord(record);
      await _refreshHistory();

      setState(() {
        _current = record;
        _status = 'Ubicacion actualizada';
        _error = null;
      });
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _startTracking() async {
    if (!await _ensurePermission(needsBackground: true)) return;

    setState(() {
      _isBusy = true;
      _status = 'Iniciando seguimiento...';
    });

    try {
      if (kIsWeb) {
        _startForegroundStream();
      } else {
        await FlutterBackgroundService().startService();
        _startForegroundStream();
      }

      setState(() {
        _isTracking = true;
        _status = 'Seguimiento activo';
      });
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _startForegroundStream() {
    _foregroundSubscription?.cancel();
    _foregroundSubscription = Geolocator.getPositionStream(
      locationSettings: _foregroundLocationSettings(),
    ).listen(
      (position) async {
        final record = LocationRecord.fromPosition(position);
        await _saveLocationRecord(record);
        await _refreshHistory();
        if (!mounted) return;
        setState(() {
          _current = record;
          _status = 'Ubicacion registrada';
          _error = null;
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() => _error = error.toString());
      },
    );
  }

  Future<void> _stopTracking() async {
    setState(() => _isBusy = true);

    await _foregroundSubscription?.cancel();
    _foregroundSubscription = null;

    if (!kIsWeb) {
      FlutterBackgroundService().invoke('stopService');
    }

    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _isTracking = false;
      _status = 'Seguimiento pausado';
    });
  }

  Future<void> _clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
    if (!mounted) return;
    setState(() {
      _history = <LocationRecord>[];
      _current = null;
      _status = 'Historial limpio';
    });
  }

  @override
  void dispose() {
    _foregroundSubscription?.cancel();
    _serviceLocationSubscription?.cancel();
    _serviceErrorSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await _refreshPermission();
            await _refreshHistory();
            await _refreshServiceState();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            children: [
              _HeaderCard(
                isTracking: _isTracking,
                status: _status,
                current: _current,
              ),
              const SizedBox(height: 16),
              _ActionPanel(
                isBusy: _isBusy,
                isTracking: _isTracking,
                onGetLocation: _getCurrentLocation,
                onStart: _startTracking,
                onStop: _stopTracking,
              ),
              const SizedBox(height: 14),
              _PermissionPanel(
                permission: _permission,
                error: _error,
                onOpenAppSettings: Geolocator.openAppSettings,
                onOpenLocationSettings: Geolocator.openLocationSettings,
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Registros',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _history.isEmpty ? null : _clearHistory,
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('Limpiar'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_history.isEmpty)
                const _EmptyHistory()
              else
                ..._history.map((record) => _LocationTile(record: record)),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.isTracking,
    required this.status,
    required this.current,
  });

  final bool isTracking;
  final String status;
  final LocationRecord? current;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF4B2A6F), Color(0xFF8262A6), Color(0xFFE7A195)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.explore_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'GPS Aura',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0,
                          ),
                    ),
                    Text(
                      status,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.white.withValues(alpha: 0.82),
                          ),
                    ),
                  ],
                ),
              ),
              _StatusDot(active: isTracking),
            ],
          ),
          const SizedBox(height: 22),
          if (current == null)
            Text(
              'Sin coordenadas registradas todavia',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _MetricPill(
                  label: 'Latitud',
                  value: current!.latitude.toStringAsFixed(6),
                ),
                _MetricPill(
                  label: 'Longitud',
                  value: current!.longitude.toStringAsFixed(6),
                ),
                _MetricPill(
                  label: 'Precision',
                  value: '${current!.accuracy.toStringAsFixed(1)} m',
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ActionPanel extends StatelessWidget {
  const _ActionPanel({
    required this.isBusy,
    required this.isTracking,
    required this.onGetLocation,
    required this.onStart,
    required this.onStop,
  });

  final bool isBusy;
  final bool isTracking;
  final VoidCallback onGetLocation;
  final VoidCallback onStart;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE9DDF2)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: isBusy ? null : onGetLocation,
                    icon: const Icon(Icons.my_location_rounded),
                    label: const Text('Ubicacion actual'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: isBusy || isTracking ? null : onStart,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Iniciar seguimiento'),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton.filledTonal(
                  tooltip: 'Detener seguimiento',
                  onPressed: isBusy || !isTracking ? null : onStop,
                  icon: const Icon(Icons.stop_rounded),
                ),
              ],
            ),
            if (isBusy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(minHeight: 3),
            ],
          ],
        ),
      ),
    );
  }
}

class _PermissionPanel extends StatelessWidget {
  const _PermissionPanel({
    required this.permission,
    required this.error,
    required this.onOpenAppSettings,
    required this.onOpenLocationSettings,
  });

  final LocationPermission? permission;
  final String? error;
  final Future<bool> Function() onOpenAppSettings;
  final Future<bool> Function() onOpenLocationSettings;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = switch (permission) {
      LocationPermission.always => 'Siempre permitido',
      LocationPermission.whileInUse => 'Permitido en uso',
      LocationPermission.denied => 'Pendiente',
      LocationPermission.deniedForever => 'Bloqueado',
      null => 'GPS inactivo',
      LocationPermission.unableToDetermine => 'Sin determinar',
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFF0D7D3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.privacy_tip_rounded, color: colors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colors.primary,
                      ),
                ),
              ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(
              error!,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF8E4F45),
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: onOpenAppSettings,
                icon: const Icon(Icons.settings_rounded),
                label: const Text('Ajustes app'),
              ),
              OutlinedButton.icon(
                onPressed: onOpenLocationSettings,
                icon: const Icon(Icons.gps_fixed_rounded),
                label: const Text('Ajustes GPS'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LocationTile extends StatelessWidget {
  const _LocationTile({required this.record});

  final LocationRecord record;

  @override
  Widget build(BuildContext context) {
    final time = DateFormat('dd/MM HH:mm:ss').format(record.timestamp.toLocal());

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE9DDF2)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFFF0E4FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.location_on_rounded,
              color: Color(0xFF5B3B77),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${record.latitude.toStringAsFixed(5)}, ${record.longitude.toStringAsFixed(5)}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$time  |  ${record.accuracy.toStringAsFixed(1)} m  |  ${record.speed.toStringAsFixed(1)} m/s',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF6F607B),
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 132),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.17),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Colors.white.withValues(alpha: 0.72),
                ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
          ),
        ],
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: active ? 'Seguimiento activo' : 'Seguimiento detenido',
      child: Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: active ? const Color(0xFFBFE7C7) : const Color(0xFFFFD2CB),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
        ),
      ),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE9DDF2)),
      ),
      child: Column(
        children: [
          Icon(
            Icons.route_rounded,
            size: 42,
            color: Theme.of(context).colorScheme.tertiary,
          ),
          const SizedBox(height: 8),
          Text(
            'Aun no hay ubicaciones guardadas',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }
}

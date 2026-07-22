import 'dart:async';
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_background_service_android/flutter_background_service_android.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../firebase_options.dart';

const String kTrackingChannelId = 'bustrack_tracking';
const int kTrackingNotificationId = 8412;

/// Register (but do NOT start) the Android/iOS background service. Called once
/// from main(). The service only actually runs between Start Trip and End Trip.
Future<void> initLocationService() async {
  final service = FlutterBackgroundService();
  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onServiceStart,
      autoStart: false,
      isForegroundMode: true,
      notificationChannelId: kTrackingChannelId,
      initialNotificationTitle: 'Vidya TrackIt',
      initialNotificationContent: 'Preparing to share live location...',
      foregroundServiceNotificationId: kTrackingNotificationId,
      foregroundServiceTypes: [AndroidForegroundType.location],
    ),
    iosConfiguration: IosConfiguration(
      autoStart: false,
      onForeground: onServiceStart,
      onBackground: onIosBackground,
    ),
  );
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async => true;

Future<void> _ensureFirebase() async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (e) {
    // Second isolate may race; try default Android options.
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
      }
    } catch (e2) {
      debugPrint('Firebase init in background failed: $e2');
      rethrow;
    }
  }
}

Future<void> _writeLocation(
  FirebaseDatabase db,
  String busId,
  Map<String, dynamic> payload,
) async {
  await db.ref('liveLocations/$busId').set(payload);
}

/// Entry point for the background isolate. Streams GPS and writes the latest
/// position to /liveLocations/{busId} on a ~5s throttle.
@pragma('vm:entry-point')
void onServiceStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  var firebaseOk = false;
  try {
    await _ensureFirebase();
    firebaseOk = true;
  } catch (e) {
    service.invoke('status', {
      'error': 'Firebase failed to start: $e',
    });
  }

  // Explicit URL so background isolate never points at the wrong project.
  final db = FirebaseDatabase.instanceFor(
    app: Firebase.app(),
    databaseURL: DefaultFirebaseOptions.android.databaseURL,
  );

  String busId = 'bus_12';
  final startedAt = DateTime.now();
  DateTime lastWrite = DateTime.fromMillisecondsSinceEpoch(0);
  final List<Map<String, dynamic>> queue = [];
  var writeErrors = 0;

  service.on('setBus').listen((event) {
    final b = event?['busId'];
    if (b is String && b.isNotEmpty) busId = b;
  });
  service.on('stopService').listen((event) async {
    service.stopSelf();
  });

  // Immediate first fix so the map is not stuck on "waiting for driver".
  try {
    final first = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
    final now = DateTime.now();
    final payload = <String, dynamic>{
      'lat': first.latitude,
      'lng': first.longitude,
      'speed': (first.speed * 3.6).clamp(0, 200).toDouble(),
      'heading': first.heading < 0 ? 0.0 : first.heading,
      'timestamp': now.millisecondsSinceEpoch,
    };
    if (firebaseOk) {
      await _writeLocation(db, busId, payload);
      lastWrite = now;
      service.invoke('update', payload);
    }
  } catch (e) {
    service.invoke('status', {'error': 'First GPS fix failed: $e'});
  }

  const settings = LocationSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: 5, // was 15m — tighter so short moves still update
  );

  StreamSubscription<Position>? sub;
  sub = Geolocator.getPositionStream(locationSettings: settings).listen(
    (pos) async {
      if (DateTime.now().difference(startedAt).inHours >= 12) {
        await sub?.cancel();
        service.stopSelf();
        return;
      }

      final now = DateTime.now();
      if (now.difference(lastWrite).inSeconds < 5) return;
      lastWrite = now;

      final payload = <String, dynamic>{
        'lat': pos.latitude,
        'lng': pos.longitude,
        'speed': (pos.speed * 3.6).clamp(0, 200).toDouble(),
        'heading': pos.heading < 0 ? 0.0 : pos.heading,
        'timestamp': now.millisecondsSinceEpoch,
      };

      queue.add(payload);
      if (queue.length > 20) queue.removeAt(0);

      if (!firebaseOk) {
        service.invoke('update', {
          ...payload,
          'error': 'Firebase not ready - location not uploaded',
        });
        return;
      }

      try {
        final latest = queue.last;
        await _writeLocation(db, busId, latest);
        queue.clear();
        writeErrors = 0;
        service.invoke('update', latest);
      } catch (e) {
        writeErrors++;
        service.invoke('update', {
          ...payload,
          'error': 'Upload failed ($writeErrors): $e',
        });
      }

      if (service is AndroidServiceInstance) {
        final hh = now.hour.toString().padLeft(2, '0');
        final mm = now.minute.toString().padLeft(2, '0');
        service.setForegroundNotificationInfo(
          title: 'Vidya TrackIt - sharing live location',
          content: writeErrors > 0
              ? 'Upload error - retrying…'
              : 'Bus $busId - last update $hh:$mm',
        );
      }
    },
    onError: (e) {
      service.invoke('status', {'error': 'GPS stream error: $e'});
    },
  );
}

/// Controls trip lifecycle from the Driver Home UI.
class TripController {
  TripController._();
  static final TripController instance = TripController._();

  final FlutterBackgroundService _service = FlutterBackgroundService();

  Future<bool> isRunning() => _service.isRunning();
  Stream<Map<String, dynamic>?> updates() => _service.on('update');
  Stream<Map<String, dynamic>?> status() => _service.on('status');

  /// Returns null on success, or a user-facing error string.
  Future<String?> startTrip(String busId) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return 'Please turn on location services to start a trip.';
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return 'Location permission is required to share the bus location.';
    }

    await Permission.locationAlways.request();
    await Permission.notification.request();
    if (!await Permission.ignoreBatteryOptimizations.isGranted) {
      await Permission.ignoreBatteryOptimizations.request();
    }

    // Warm Firebase on the main isolate so RTDB is ready before the service.
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
    } catch (_) {/* service will try again */}

    // Publish busId before start so first isolate ticks use the right key.
    if (await _service.isRunning()) {
      _service.invoke('setBus', {'busId': busId});
    }

    await _service.startService();
    // Retry setBus a few times — isolate needs a moment to register listeners.
    for (var i = 0; i < 5; i++) {
      await Future.delayed(const Duration(milliseconds: 300));
      _service.invoke('setBus', {'busId': busId});
    }

    // Also push one fix from the UI isolate immediately (belt + suspenders).
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      final payload = <String, dynamic>{
        'lat': pos.latitude,
        'lng': pos.longitude,
        'speed': (pos.speed * 3.6).clamp(0, 200).toDouble(),
        'heading': pos.heading < 0 ? 0.0 : pos.heading,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      };
      await FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: DefaultFirebaseOptions.android.databaseURL,
      ).ref('liveLocations/$busId').set(payload);
    } catch (e) {
      // Don't fail Start Trip — background stream may still succeed.
      debugPrint('Immediate RTDB write failed: $e');
    }

    return null;
  }

  Future<void> endTrip() async {
    if (await _service.isRunning()) {
      _service.invoke('stopService');
    }
  }
}

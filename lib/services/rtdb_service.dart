import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

import '../config.dart';
import '../firebase_options.dart';
import '../models/bus_location.dart';

/// Firebase Realtime Database wrapper for the LIVE GPS stream only:
///   /liveLocations/{busId}   (driver writes, student map reads)
///
/// Relational data (buses, routes, stops, students, staff) and proximity
/// subscriptions live in Supabase (see SupabaseService). Every method no-ops
/// when Firebase isn't configured so the demo UI keeps working.
class RtdbService {
  RtdbService._();
  static final RtdbService instance = RtdbService._();

  FirebaseDatabase get _db {
    final url = DefaultFirebaseOptions.android.databaseURL;
    if (url != null && url.isNotEmpty) {
      return FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: url,
      );
    }
    return FirebaseDatabase.instance;
  }

  DatabaseReference _busRef(String busId) => _db.ref('liveLocations/$busId');

  /// Overwrite the bus's latest position (called by the background service).
  Future<void> writeLocation(String busId, BusLocation loc) async {
    if (!gFirebaseReady) return;
    await _busRef(busId).set(loc.toMap());
  }

  /// Live stream of a bus's position for the map screen.
  Stream<BusLocation?> watchBus(String busId) {
    if (!gFirebaseReady) return const Stream.empty();
    return _busRef(busId).onValue.map((event) {
      final v = event.snapshot.value;
      if (v is Map) return BusLocation.fromMap(v);
      return null;
    });
  }

  /// One-time fetch used as an initial value before the stream warms up.
  Future<BusLocation?> fetchBus(String busId) async {
    if (!gFirebaseReady) return null;
    final snap = await _busRef(busId).get();
    final v = snap.value;
    if (v is Map) return BusLocation.fromMap(v);
    return null;
  }
}

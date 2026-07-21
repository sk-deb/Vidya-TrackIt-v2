import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../models/bus.dart';
import '../models/bus_stop.dart';
import '../models/proximity_alert.dart';
import '../models/staff.dart';
import '../models/student.dart';

/// All reads/writes against Supabase (Postgres). Every method degrades
/// gracefully to null / empty when Supabase isn't configured, so the app still
/// runs in demo mode.
class SupabaseService {
  SupabaseService._();
  static final SupabaseService instance = SupabaseService._();

  SupabaseClient get _c => Supabase.instance.client;

  /// Initialize the SDK. Returns true if a real project was configured.
  static Future<bool> init() async {
    if (!isSupabaseConfigured) return false;
    await Supabase.initialize(
      url: kSupabaseUrl,
      anonKey: kSupabaseAnonKey,
    );
    gSupabaseReady = true;
    return true;
  }

  bool get ready => gSupabaseReady;

  // ---- Profiles ----
  Future<Student?> fetchStudent(String id) async {
    if (!ready) return null;
    final row = await _c
        .from('students')
        .select('*, buses(bus_number, routes(name))')
        .eq('id', id)
        .maybeSingle();
    if (row == null) return null;
    return _studentFromRow(row);
  }

  /// First student on record - used by the demo student login.
  Future<Student?> fetchAnyStudent() async {
    if (!ready) return null;
    final row = await _c
        .from('students')
        .select('*, buses(bus_number, routes(name))')
        .limit(1)
        .maybeSingle();
    if (row == null) return null;
    return _studentFromRow(row);
  }

  Future<Staff?> fetchStaff(String id) async {
    if (!ready) return null;
    final row = await _c
        .from('staff')
        .select('*, buses(bus_number, routes(name))')
        .eq('id', id)
        .maybeSingle();
    if (row == null) return null;
    final bus = row['buses'];
    final busNumber = bus is Map ? '${bus['bus_number'] ?? ''}' : '';
    final route = bus is Map ? bus['routes'] : null;
    final routeName = route is Map ? '${route['name'] ?? ''}' : '';
    return Staff(
      staffId: '${row['id']}',
      name: '${row['name'] ?? ''}',
      busId: '${row['bus_id'] ?? kDemoBusId}',
      busNumber: busNumber,
      routeName: routeName,
    );
  }

  Student _studentFromRow(Map<String, dynamic> row) {
    double d(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
    final bus = row['buses'];
    final busNumber = bus is Map ? '${bus['bus_number'] ?? ''}' : '';
    final route = bus is Map ? bus['routes'] : null;
    final routeName = route is Map ? '${route['name'] ?? ''}' : '';
    return Student(
      id: '${row['id']}',
      name: '${row['name'] ?? ''}',
      rollNo: '${row['roll_no'] ?? ''}',
      department: '${row['department'] ?? ''}',
      boardingStop: '${row['boarding_stop'] ?? ''}',
      homeLat: d(row['home_lat']),
      homeLng: d(row['home_lng']),
      busId: '${row['bus_id'] ?? kDemoBusId}',
      busNumber: busNumber,
      routeName: routeName,
      guardianMasked: '${row['guardian_masked'] ?? ''}',
    );
  }

  // ---- Buses / routes / stops ----
  Future<Bus?> fetchBus(String busId) async {
    if (!ready) return null;
    final row = await _c
        .from('buses')
        .select('*, routes(name)')
        .eq('id', busId)
        .maybeSingle();
    if (row == null) return null;
    return Bus.fromMap(row);
  }

  Future<List<BusStop>> fetchRouteStops(String routeId) async {
    if (!ready) return const [];
    final rows = await _c
        .from('stops')
        .select()
        .eq('route_id', routeId)
        .order('seq', ascending: true);
    return (rows as List)
        .map((r) => BusStop.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  /// Look up which route a bus is on (used to load its stops on the map).
  Future<String?> routeIdForBus(String busId) async {
    if (!ready) return null;
    final row = await _c
        .from('buses')
        .select('route_id')
        .eq('id', busId)
        .maybeSingle();
    return row == null ? null : '${row['route_id']}';
  }

  // ---- Proximity subscriptions ----
  Future<void> upsertSubscription(ProximityAlert a) async {
    if (!ready) return;
    await _c.from('proximity_subscriptions').upsert(
      {
        'user_id': a.userId,
        'bus_id': a.busId,
        'home_lat': a.homeLat,
        'home_lng': a.homeLng,
        'threshold_meters': a.thresholdMeters,
        'fcm_token': a.fcmToken,
        'timezone': a.timezone,
        'enabled': a.enabled,
        'updated_at': DateTime.now().toIso8601String(),
      },
      onConflict: 'user_id,bus_id',
    );
  }

  Future<void> disableSubscription(String userId, String busId) async {
    if (!ready) return;
    await _c
        .from('proximity_subscriptions')
        .update({'enabled': false})
        .eq('user_id', userId)
        .eq('bus_id', busId);
  }
}

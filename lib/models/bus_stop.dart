/// An ordered stop along a route (maps to Supabase `stops`).
class BusStop {
  final String id;
  final String routeId;
  final String name;
  final double lat;
  final double lng;
  final int seq;

  const BusStop({
    required this.id,
    required this.routeId,
    required this.name,
    required this.lat,
    required this.lng,
    required this.seq,
  });

  factory BusStop.fromMap(Map<String, dynamic> m) {
    double d(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
    int i(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    return BusStop(
      id: '${m['id']}',
      routeId: '${m['route_id'] ?? ''}',
      name: '${m['name'] ?? ''}',
      lat: d(m['lat']),
      lng: d(m['lng']),
      seq: i(m['seq']),
    );
  }
}

/// A bus (maps to Supabase `buses`). routeName is denormalized from the joined
/// route for convenient display.
class Bus {
  final String id; // matches the Firebase RTDB /liveLocations key
  final String busNumber;
  final String routeId;
  final String routeName;
  final int capacity;

  const Bus({
    required this.id,
    required this.busNumber,
    required this.routeId,
    required this.routeName,
    this.capacity = 40,
  });

  factory Bus.fromMap(Map<String, dynamic> m) {
    final route = m['routes'];
    final routeName = route is Map ? '${route['name'] ?? ''}' : '';
    int i(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 40;
    return Bus(
      id: '${m['id']}',
      busNumber: '${m['bus_number'] ?? ''}',
      routeId: '${m['route_id'] ?? ''}',
      routeName: routeName,
      capacity: i(m['capacity']),
    );
  }
}

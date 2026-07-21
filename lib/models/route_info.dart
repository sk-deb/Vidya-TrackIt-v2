/// A bus route (maps to Supabase `routes`).
class RouteInfo {
  final String id;
  final String name;
  final String color;

  const RouteInfo({required this.id, required this.name, this.color = '#7C3AED'});

  factory RouteInfo.fromMap(Map<String, dynamic> m) => RouteInfo(
        id: '${m['id']}',
        name: '${m['name'] ?? ''}',
        color: '${m['color'] ?? '#7C3AED'}',
      );
}

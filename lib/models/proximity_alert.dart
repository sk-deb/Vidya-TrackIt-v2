/// A student's proximity-alert subscription. Upserted into the Supabase
/// `proximity_subscriptions` table (keyed by user_id + bus_id) when the student
/// taps "Set Proximity Alert" on the live map. The Cloudflare Worker reads these
/// and fires FCM pushes.
class ProximityAlert {
  final String busId;
  final String userId;
  final double homeLat;
  final double homeLng;
  final int thresholdMeters;
  final bool enabled;
  final String fcmToken;
  final String timezone; // e.g. Asia/Kolkata - used for the daily reset

  const ProximityAlert({
    required this.busId,
    required this.userId,
    required this.homeLat,
    required this.homeLng,
    required this.thresholdMeters,
    required this.enabled,
    required this.fcmToken,
    required this.timezone,
  });

  /// Legacy RTDB shape (kept for reference); the app now upserts to Supabase
  /// via SupabaseService.upsertSubscription.
  Map<String, dynamic> toMap() => {
        'homeLat': homeLat,
        'homeLng': homeLng,
        'thresholdMeters': thresholdMeters,
        'enabled': enabled,
        'fcmToken': fcmToken,
        'timezone': timezone,
        // lastFiredDate is managed by the Worker, not the client.
      };
}

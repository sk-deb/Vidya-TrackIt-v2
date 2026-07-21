import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_animations/flutter_map_animations.dart';
import 'package:latlong2/latlong.dart';

import '../config.dart';
import '../models/bus_location.dart';
import '../models/bus_stop.dart';
import '../models/proximity_alert.dart';
import '../services/auth_service.dart';
import '../services/rtdb_service.dart';
import '../services/supabase_service.dart';
import '../theme.dart';

/// Live map for students: OpenStreetMap tiles, an animated bus marker (live GPS
/// from Firebase RTDB), the route stops (from Supabase), the home/stop pin, a
/// live speed/updated badge, a signal-lost banner, and a bottom sheet for ETA +
/// proximity-alert thresholds (saved to Supabase).
class LiveMapScreen extends StatefulWidget {
  final String busId;
  const LiveMapScreen({super.key, required this.busId});
  @override
  State<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends State<LiveMapScreen>
    with TickerProviderStateMixin {
  late final AnimatedMapController _map = AnimatedMapController(
      vsync: this, duration: const Duration(milliseconds: 900));
  StreamSubscription<BusLocation?>? _sub;

  BusLocation? _bus;
  List<BusStop> _stops = [];
  bool _follow = true;
  int _threshold = 500; // metres
  bool _alertSaving = false;

  static const _thresholds = <(String, int)>[
    ('1 km away', 1000),
    ('500 m away', 500),
    ('250 m away', 250),
    ('At the stop', 100),
  ];

  LatLng get _home {
    final s = AuthService.instance.student;
    return LatLng(
        s?.homeLat ?? kFallbackHomeLat, s?.homeLng ?? kFallbackHomeLng);
  }

  @override
  void initState() {
    super.initState();
    _loadStops();
    RtdbService.instance.fetchBus(widget.busId).then((b) {
      if (b != null && mounted) {
        setState(() => _bus = b);
        _map.animateTo(dest: LatLng(b.lat, b.lng), zoom: 15);
      }
    });
    _sub = RtdbService.instance.watchBus(widget.busId).listen((b) {
      if (b == null || !mounted) return;
      setState(() => _bus = b);
      if (_follow) _map.animateTo(dest: LatLng(b.lat, b.lng));
    });
  }

  Future<void> _loadStops() async {
    try {
      final routeId = await SupabaseService.instance.routeIdForBus(widget.busId);
      if (routeId == null) return;
      final stops = await SupabaseService.instance.fetchRouteStops(routeId);
      if (mounted) setState(() => _stops = stops);
    } catch (_) {/* demo mode: no stops */}
  }

  @override
  void dispose() {
    _sub?.cancel();
    _map.dispose();
    super.dispose();
  }

  double _metersToHome(BusLocation b) {
    const r = 6371000.0;
    final h = _home;
    final dLat = _rad(h.latitude - b.lat);
    final dLng = _rad(h.longitude - b.lng);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_rad(b.lat)) *
            math.cos(_rad(h.latitude)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  double _rad(double d) => d * math.pi / 180.0;

  String _eta(BusLocation b) {
    final meters = _metersToHome(b);
    final speed = b.speed < 5 ? 18.0 : b.speed;
    final mins = (meters / 1000) / speed * 60;
    if (meters < 120) return 'Arriving now';
    if (mins < 1) return '< 1 min away';
    return '${mins.ceil()} min away';
  }

  Future<void> _setAlert() async {
    final s = AuthService.instance.student;
    setState(() => _alertSaving = true);
    try {
      await SupabaseService.instance.upsertSubscription(
        ProximityAlert(
          busId: widget.busId,
          userId: s?.id ?? 'demo_user',
          homeLat: _home.latitude,
          homeLng: _home.longitude,
          thresholdMeters: _threshold,
          enabled: true,
          fcmToken: gFcmToken ?? '',
          timezone: 'Asia/Kolkata',
        ),
      );
    } catch (_) {/* demo mode */}
    if (!mounted) return;
    setState(() => _alertSaving = false);
    final live = gSupabaseReady;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: live ? kGreen : kAmber,
        content: Text(live
            ? 'Alert set - we will ring when the bus is $_threshold m away.'
            : 'Demo mode: connect Supabase + Firebase to receive live alerts.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bus = _bus;
    final stale = bus?.isStale ?? true;
    final stopPoints = _stops.map((s) => LatLng(s.lat, s.lng)).toList();
    return Scaffold(
      backgroundColor: kAppBg,
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map.mapController,
            options: MapOptions(
              initialCenter: bus != null ? LatLng(bus.lat, bus.lng) : _home,
              initialZoom: 13.5,
              onPointerDown: (_, __) {
                if (_follow) setState(() => _follow = false);
              },
            ),
            children: [
              TileLayer(
                urlTemplate: osmTileUrl(),
                userAgentPackageName: kAppPackageId,
                maxZoom: 19,
              ),
              // Route line through the stops (from Supabase).
              if (stopPoints.length > 1)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: stopPoints,
                      color: kPurple.withOpacity(0.55),
                      strokeWidth: 5,
                    ),
                  ],
                ),
              // Bus -> home direct line.
              if (bus != null)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: [LatLng(bus.lat, bus.lng), _home],
                      color: kGreen.withOpacity(0.5),
                      strokeWidth: 3,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  for (final s in _stops)
                    Marker(
                      point: LatLng(s.lat, s.lng),
                      width: 16,
                      height: 16,
                      child: const _StopDot(),
                    ),
                  Marker(
                    point: _home,
                    width: 44,
                    height: 44,
                    child: const _HomePin(),
                  ),
                  if (bus != null)
                    Marker(
                      point: LatLng(bus.lat, bus.lng),
                      width: 64,
                      height: 64,
                      child: _BusMarker(heading: bus.heading, stale: stale),
                    ),
                ],
              ),
            ],
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  _RoundBtn(
                    icon: Icons.arrow_back_rounded,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  if (bus != null) _SpeedBadge(bus: bus),
                ],
              ),
            ),
          ),
          if (bus == null || stale)
            Positioned(
              top: MediaQuery.of(context).padding.top + 64,
              left: 12,
              right: 12,
              child: _SignalBanner(
                text: bus == null
                    ? 'Waiting for the driver to start the trip...'
                    : 'Signal lost - last seen ${bus.age.inSeconds}s ago',
              ),
            ),
          Positioned(
            right: 14,
            bottom: MediaQuery.of(context).size.height * 0.34 + 14,
            child: FloatingActionButton(
              heroTag: 'recenter',
              backgroundColor: Colors.white,
              foregroundColor: _follow ? kPurple : kSub,
              onPressed: () {
                setState(() => _follow = true);
                if (bus != null) {
                  _map.animateTo(dest: LatLng(bus.lat, bus.lng), zoom: 15.5);
                }
              },
              child: const Icon(Icons.my_location_rounded),
            ),
          ),
          _bottomSheet(bus),
        ],
      ),
    );
  }

  Widget _bottomSheet(BusLocation? bus) {
    return DraggableScrollableSheet(
      initialChildSize: 0.32,
      minChildSize: 0.16,
      maxChildSize: 0.72,
      builder: (context, controller) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 24)],
          ),
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                      color: kBorder, borderRadius: BorderRadius.circular(3)),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    height: 46,
                    width: 46,
                    decoration: BoxDecoration(
                        color: kPurple.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(13)),
                    child: const Icon(Icons.directions_bus_rounded,
                        color: kPurple),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          bus == null ? 'Estimating...' : _eta(bus),
                          style: const TextStyle(
                              color: kHeading,
                              fontSize: 20,
                              fontWeight: FontWeight.w800),
                        ),
                        Text(
                          bus == null
                              ? 'Bus not sharing location yet'
                              : '${(_metersToHome(bus) / 1000).toStringAsFixed(2)} km from your stop',
                          style: TextStyle(color: kSub, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const Text('Alert me when the bus is',
                  style: TextStyle(
                      color: kHeading,
                      fontSize: 15,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: _thresholds.map((t) {
                  final sel = t.$2 == _threshold;
                  return GestureDetector(
                    onTap: () => setState(() => _threshold = t.$2),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: sel ? kPurple : kAppBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: sel ? kPurple : kBorder),
                      ),
                      child: Text(t.$1,
                          style: TextStyle(
                              color: sel ? Colors.white : kHeading,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600)),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kPurple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _alertSaving ? null : _setAlert,
                  icon: _alertSaving
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.2, color: Colors.white))
                      : const Icon(Icons.notifications_active_rounded),
                  label: const Text('Set Proximity Alert',
                      style: TextStyle(
                          fontSize: 15.5, fontWeight: FontWeight.w700)),
                ),
              ),
              if (_stops.isNotEmpty) ...[
                const SizedBox(height: 24),
                const Text('Route stops',
                    style: TextStyle(
                        color: kHeading,
                        fontSize: 15,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                ..._stops.map((s) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                                color: kPurple.withOpacity(0.12),
                                shape: BoxShape.circle),
                            child: Text('${s.seq}',
                                style: const TextStyle(
                                    color: kPurple,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(s.name,
                                style: const TextStyle(
                                    color: kHeading, fontSize: 14)),
                          ),
                        ],
                      ),
                    )),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _BusMarker extends StatefulWidget {
  final double heading;
  final bool stale;
  const _BusMarker({required this.heading, required this.stale});
  @override
  State<_BusMarker> createState() => _BusMarkerState();
}

class _BusMarkerState extends State<_BusMarker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.stale ? kSub : kPurple;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final t = _pulse.value;
        return Stack(
          alignment: Alignment.center,
          children: [
            if (!widget.stale)
              Container(
                width: 60 * t,
                height: 60 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: kPurple.withOpacity((1 - t) * 0.35),
                ),
              ),
            Transform.rotate(
              angle: widget.heading * math.pi / 180.0,
              child: Container(
                height: 38,
                width: 38,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: [
                    BoxShadow(color: color.withOpacity(0.5), blurRadius: 10),
                  ],
                ),
                child: const Icon(Icons.navigation_rounded,
                    color: Colors.white, size: 20),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StopDot extends StatelessWidget {
  const _StopDot();
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: kPurple, width: 3),
      ),
    );
  }
}

class _HomePin extends StatelessWidget {
  const _HomePin();
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: kGreen, width: 3),
        boxShadow: [BoxShadow(color: kGreen.withOpacity(0.4), blurRadius: 8)],
      ),
      child: const Icon(Icons.home_rounded, color: kGreen, size: 22),
    );
  }
}

class _SpeedBadge extends StatelessWidget {
  final BusLocation bus;
  const _SpeedBadge({required this.bus});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.speed_rounded, color: kPurple, size: 18),
          const SizedBox(width: 6),
          Text('${bus.speed.toStringAsFixed(0)} km/h',
              style: const TextStyle(
                  color: kHeading,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _SignalBanner extends StatelessWidget {
  final String text;
  const _SignalBanner({required this.text});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: kAmber.withOpacity(0.95),
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10)],
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _RoundBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _RoundBtn({required this.icon, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 3,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, color: kHeading),
        ),
      ),
    );
  }
}

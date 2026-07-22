import 'dart:async';

import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'role_select_screen.dart';

/// Driver home: assigned bus/route, the single Start/End Trip control, and a
/// live status card for verifying the background service is pushing data.
class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({super.key});
  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  bool _tracking = false;
  bool _busy = false;
  Map<String, dynamic>? _last;
  String? _lastError;
  StreamSubscription<Map<String, dynamic>?>? _sub;
  StreamSubscription<Map<String, dynamic>?>? _statusSub;

  @override
  void initState() {
    super.initState();
    _sub = TripController.instance.updates().listen((event) {
      if (event == null || !mounted) return;
      setState(() {
        _last = event;
        final e = event['error'];
        if (e is String && e.isNotEmpty) _lastError = e;
      });
    });
    _statusSub = TripController.instance.status().listen((event) {
      if (event == null || !mounted) return;
      final e = event['error'];
      if (e is String && e.isNotEmpty) {
        setState(() => _lastError = e);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e), backgroundColor: kRed),
        );
      }
    });
    TripController.instance.isRunning().then((r) {
      if (mounted) setState(() => _tracking = r);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }

  Future<void> _toggle(String busId) async {
    setState(() {
      _busy = true;
      _lastError = null;
    });
    if (_tracking) {
      await TripController.instance.endTrip();
      if (mounted) setState(() => _tracking = false);
    } else {
      final err = await TripController.instance.startTrip(busId);
      if (!mounted) return;
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: kRed),
        );
      } else {
        setState(() => _tracking = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Trip started — sharing live GPS…'),
            backgroundColor: kGreen,
          ),
        );
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _logout() async {
    // Logout force-stops any active trip so a driver is never tracked off-shift.
    await TripController.instance.endTrip();
    AuthService.instance.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const RoleSelectScreen()),
      (r) => false,
    );
  }

  String _fmtTime(int? ms) {
    if (ms == null) return '--';
    final t = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  @override
  Widget build(BuildContext context) {
    final staff = AuthService.instance.staff;
    final busId = staff?.busId ?? 'bus_12';
    final lat = (_last?['lat'] as num?)?.toStringAsFixed(5) ?? '--';
    final lng = (_last?['lng'] as num?)?.toStringAsFixed(5) ?? '--';
    final spd = (_last?['speed'] as num?)?.toStringAsFixed(1) ?? '--';

    return Scaffold(
      backgroundColor: kAppBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: const Text('Driver Home',
            style: TextStyle(color: kHeading, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'Logout',
            onPressed: _logout,
            icon: const Icon(Icons.logout_rounded, color: kSub),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Assigned bus / route
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: kBorder),
              ),
              child: Row(
                children: [
                  Container(
                    height: 46,
                    width: 46,
                    decoration: BoxDecoration(
                        color: kPurple.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(13)),
                    child:
                        const Icon(Icons.directions_bus_rounded, color: kPurple),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(staff?.busNumber ?? 'KL-08 AV 4412',
                            style: const TextStyle(
                                color: kHeading,
                                fontSize: 17,
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 3),
                        Text(staff?.routeName ?? 'Route 12',
                            style: TextStyle(color: kSub, fontSize: 12.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            // The single Start/End Trip control.
            GestureDetector(
              onTap: _busy ? null : () => _toggle(busId),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                height: 190,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: _tracking
                        ? [kRed, const Color(0xFFB91C1C)]
                        : [kPurpleLight, kPurpleDark],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                        color: (_tracking ? kRed : kPurple).withOpacity(0.4),
                        blurRadius: 26,
                        offset: const Offset(0, 12)),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                        _tracking
                            ? Icons.stop_circle_rounded
                            : Icons.play_circle_fill_rounded,
                        color: Colors.white,
                        size: 62),
                    const SizedBox(height: 12),
                    Text(_tracking ? 'END TRIP' : 'START TRIP',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.5)),
                    const SizedBox(height: 4),
                    Text(
                        _tracking
                            ? 'Sharing your live location'
                            : 'Tap to start sharing location',
                        style: TextStyle(
                            color: Colors.white.withOpacity(0.85),
                            fontSize: 13)),
                  ],
                ),
              ),
            ),
            if (_lastError != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: kRed.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kRed.withOpacity(0.35)),
                ),
                child: Text(_lastError!,
                    style: const TextStyle(
                        color: kRed, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ],
            const SizedBox(height: 26),
            // Debug/status card.
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: kBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('Live Status',
                          style: TextStyle(
                              color: kHeading,
                              fontSize: 15,
                              fontWeight: FontWeight.w700)),
                      const Spacer(),
                      StatusPill(
                        text: _tracking ? 'Broadcasting' : 'Idle',
                        color: _tracking ? kGreen : kSub,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _statRow('Latitude', lat),
                  _statRow('Longitude', lng),
                  _statRow('Speed', '$spd km/h'),
                  _statRow('Last updated',
                      _fmtTime((_last?['timestamp'] as num?)?.toInt())),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statRow(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Row(
          children: [
            SizedBox(
                width: 120,
                child: Text(k, style: TextStyle(color: kSub, fontSize: 13.5))),
            Text(v,
                style: const TextStyle(
                    color: kHeading,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

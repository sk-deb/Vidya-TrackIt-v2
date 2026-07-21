import '../config.dart';
import '../models/staff.dart';
import '../models/student.dart';
import 'supabase_service.dart';

/// Demo authentication for the MVP. Credentials are still demo-mode, but the
/// signed-in *profile* is loaded from Supabase when available (falling back to
/// built-in demo data so the app runs offline / before setup).
///
/// Replace with Supabase Auth before production - see SECURITY.md.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  Student? student;
  Staff? staff;

  // ----- STUDENT (passenger) demo login -----
  // Accepts any credentials; loads a real student profile from Supabase if set.
  Future<Student> loginStudentDemo() async {
    try {
      final fromDb = await SupabaseService.instance.fetchStudent('TL2024CS118') ??
          await SupabaseService.instance.fetchAnyStudent();
      student = fromDb ?? _fallbackStudent;
    } catch (_) {
      student = _fallbackStudent;
    }
    return student!;
  }

  // ----- STAFF (driver) login -----
  // DEMO ONLY credential - must be replaced with real auth before deployment.
  static const String _demoStaffId = 'driver01';
  static const String _demoStaffPass = 'pass123';

  Future<Staff?> loginStaff(String id, String password) async {
    if (id.trim() != _demoStaffId || password != _demoStaffPass) return null;
    try {
      staff = await SupabaseService.instance.fetchStaff(id.trim()) ??
          _fallbackStaff;
    } catch (_) {
      staff = _fallbackStaff;
    }
    return staff;
  }

  /// Synchronous accessor for screens that render immediately after login.
  Student get studentOrDemo => student ?? _fallbackStudent;

  void logout() {
    student = null;
    staff = null;
  }

  // ---- Built-in demo fallbacks (used when Supabase isn't configured) ----
  static const Student _fallbackStudent = Student(
    id: 'TL2024CS118',
    name: 'Rahul Menon',
    rollNo: 'VEC-CS-118',
    department: 'Computer Science',
    boardingStop: 'Punkunnam',
    homeLat: kFallbackHomeLat,
    homeLng: kFallbackHomeLng,
    busId: kDemoBusId,
    busNumber: 'KL-08 AV 4412',
    routeName: 'Route 12 - Thrissur Town to Vidya Engineering College',
    guardianMasked: '+91 98****43',
  );

  static const Staff _fallbackStaff = Staff(
    staffId: _demoStaffId,
    name: 'Suresh K',
    busId: kDemoBusId,
    busNumber: 'KL-08 AV 4412',
    routeName: 'Route 12 - Thrissur Town to Vidya Engineering College',
  );
}

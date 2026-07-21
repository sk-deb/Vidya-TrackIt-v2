// ---------------------------------------------------------------------------
// App configuration.
//
// Hybrid backend:
//   * Supabase (Postgres)  -> buses/routes/stops/students/staff + proximity subs
//   * Firebase RTDB        -> live GPS stream
//   * Firebase Cloud Msg   -> push notifications
//
// The two values below (Supabase URL + anon key) are SAFE to embed in the app -
// the anon key is a public client key. Real secrets (Firebase service account,
// Supabase service_role key) never live in the app; see SETUP.md.
// ---------------------------------------------------------------------------

/// Supabase project URL, e.g. https://abcdefgh.supabase.co
/// Fill these in after creating your project (Settings -> API).
const String kSupabaseUrl = 'https://fbuulqztoxlpcatqcbzo.supabase.co';
const String kSupabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImZidXVscXp0b3hscGNhdHFjYnpvIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODQ2MDg3NzEsImV4cCI6MjEwMDE4NDc3MX0.Gj5mpEASnEjg3i62Y_sB1U5kZmCCbzQtCNQhyP-EsVE';

/// True once Supabase.initialize succeeds with real (non-placeholder) values.
bool gSupabaseReady = false;

/// Whether config.dart has real Supabase values (vs. the placeholders above).
bool get isSupabaseConfigured =>
    kSupabaseUrl.startsWith('http') && !kSupabaseAnonKey.startsWith('YOUR_');

/// The bus this demo build focuses on. Real profiles override this per user.
const String kDemoBusId = 'bus_12';

/// Fallback home/stop location (Thrissur) used before a profile provides one.
const double kFallbackHomeLat = 10.5276;
const double kFallbackHomeLng = 76.2144;

/// Set to true by main() once Firebase.initializeApp succeeds. Services check
/// this so the demo UI still runs (OSM map, screens) even before Firebase is
/// configured, instead of crashing on a missing backend.
bool gFirebaseReady = false;

/// This device's FCM registration token, captured at startup and written into
/// the proximity subscription so the Cloudflare Worker can push to it.
String? gFcmToken;

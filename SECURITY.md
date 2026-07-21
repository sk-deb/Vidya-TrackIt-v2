# Security notes

This is a **prototype / MVP** build. Before any real deployment, address the
following.

## Authentication (must fix)
- Student login accepts any credentials; staff login uses a hard-coded demo
  credential (`driver01` / `pass123`) in `lib/services/auth_service.dart`.
- Replace both with **Supabase Auth** (email/OTP or your college SSO) and derive
  the signed-in user's bus/route/home from their secured row, not from the
  client.

## Supabase
- The app uses the **anon public key** (safe to embed). The **service_role key**
  is server-only - it lives solely as a Cloudflare Worker secret and bypasses
  RLS. Never ship it in the app or commit it.
- MVP RLS (`supabase/policies.sql`) is intentionally permissive so the anon key
  works with demo logins. Tighten it when real Auth lands: scope
  `proximity_subscriptions` writes to `auth.uid() = user_id`, and restrict
  `students`/`staff` reads to the owner. See the TODO block in that file.

## Firebase
- Never commit `lib/firebase_options.dart`, `android/app/google-services.json`,
  or `ios/Runner/GoogleService-Info.plist` (all in `.gitignore`).
- Ship the RTDB rules in `database.rules.json` (or stricter). Only authenticated
  drivers should write `/liveLocations/{busId}`; do not run open test rules in
  production.

## Worker secrets - never commit
- `FIREBASE_PRIVATE_KEY`, `FIREBASE_CLIENT_EMAIL`, `FIREBASE_PROJECT_ID`,
  `RTDB_URL`, `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` - all set via
  `wrangler secret put`.

## Privacy
- Location sharing is bound to the trip lifecycle: it starts on **Start Trip**
  and is force-stopped on **End Trip** and on driver logout, so a driver is
  never tracked off-shift. A 12h safety auto-stop is also in place.

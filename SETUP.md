# Vidya TrackIt - setup runbook (hybrid backend)

This gets the MVP fully working: **live tracking** (driver -> student map) plus
**proximity alarm** pushes. Stack = **Supabase** (relational data) + **Firebase**
(live GPS + push) + **Cloudflare Worker** (proximity cron). All free tier.

Estimated time: ~20 minutes. You'll need your own Supabase, Firebase, and
Cloudflare logins - do these steps yourself; no secrets need to be shared.

---

## 0. Prerequisites

```bash
flutter --version   # Flutter 3.x
dart --version
# Generate the standard android/ios folders + reapply our native overlay:
flutter create . --platforms=android,ios --org com.vidya --project-name vidya_trackit
cp -rf native_config/android/* android/
flutter pub get
```

---

## 1. Supabase (relational data)

1. Create a free project at https://supabase.com.
2. Open **SQL Editor** and run, in order: `supabase/schema.sql`,
   `supabase/seed.sql`, `supabase/policies.sql`.
3. **Settings -> API** and copy:
   - **Project URL** and **anon public** key -> paste into `lib/config.dart`
     (`kSupabaseUrl`, `kSupabaseAnonKey`). Both are safe to embed.
   - **service_role** key -> keep it for the Worker step (server secret only).

---

## 2. Firebase (live GPS + push)

1. Create a project at https://console.firebase.google.com (free Spark plan).
2. Enable **Realtime Database** (start in locked mode; rules below) and
   **Cloud Messaging**.
3. Wire the app config:
   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure        # generates lib/firebase_options.dart
   ```
   This replaces the placeholder `lib/firebase_options.dart` and writes
   `android/app/google-services.json`.
   Already have `google-services.json`? Instead of flutterfire, run
   `bash tool/gen_firebase_options.sh <path-to-google-services.json>` to
   generate `lib/firebase_options.dart` directly (and drop the json into
   `android/app/`).
4. Publish RTDB rules from `database.rules.json`:
   ```bash
   npm install -g firebase-tools
   firebase login
   firebase deploy --only database
   ```
5. Create a **service account** (Project Settings -> Service accounts ->
   Generate new private key). You'll paste `project_id`, `client_email`, and
   `private_key` into the Worker in the next step.

---

## 3. Cloudflare Worker (proximity cron)

See `cloudflare-worker/README.md`. In short:

```bash
cd cloudflare-worker
wrangler login
wrangler secret put FIREBASE_PROJECT_ID
wrangler secret put FIREBASE_CLIENT_EMAIL
wrangler secret put FIREBASE_PRIVATE_KEY
wrangler secret put RTDB_URL                  # https://<db>.firebaseio.com
wrangler secret put SUPABASE_URL              # https://<ref>.supabase.co
wrangler secret put SUPABASE_SERVICE_ROLE_KEY
wrangler deploy
```

---

## 4. Run it

```bash
flutter run
```

**Try the full loop:**
1. Launch on **two devices** (or one device + one emulator).
2. Device A: **Driver** -> `driver01` / `pass123` -> **Start Trip**. Grant
   location "Allow all the time".
3. Device B: **Student** -> any login -> **Live Map**. The bus marker moves in
   real time as device A moves. Set a proximity alert; when device A gets within
   the threshold, device B gets the alarm push.

### Optional: custom alarm sound
Drop `alarm.mp3` into `android/app/src/main/res/main/res/raw/alarm.mp3`
(create the `raw` folder). Falls back to the default alarm tone if absent.

---

## Demo logins

| Role | Credentials |
|---|---|
| Student | any username / any password |
| Driver  | `driver01` / `pass123` |

These are demo-mode only - see `SECURITY.md` before any real deployment.

## Troubleshooting

- **App runs but map has no bus** - the driver hasn't started a trip, or
  Firebase isn't configured (you'll see "Waiting for the driver..."). Re-check
  step 2.
- **No push alerts** - GET the Worker URL to run one pass and read how many
  alerts it sent; check the Worker logs (`wrangler tail`).
- **Screens work but no student/bus data** - Supabase URL/anon key missing in
  `lib/config.dart`, or SQL not applied (step 1).

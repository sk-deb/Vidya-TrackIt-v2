# Vidya TrackIt

Live school-bus tracking for **Vidya Engineering College** - a clean, fully
free-tier Flutter MVP on a **hybrid backend**.

Students/parents watch their bus move on a live map and get an alarm-style push
when it nears their stop. Drivers share their location with a single Start/End
Trip button.

## Backend (all free tier)

| tool | role |
|---|---|
| **Supabase** (Postgres) | canonical data: buses, routes, stops, students, staff + proximity subscriptions (auth-ready) |
| **Firebase RTDB** | live GPS stream `/liveLocations/{busId}` (high-frequency writes) |
| **Firebase Cloud Messaging** | push notifications |
| **Cloudflare Worker** | 1-min cron: reads Supabase subs + Firebase locations, fires FCM alerts |
| **OpenStreetMap** | map tiles (no API key, no billing) |

## Highlights

- **Live map** on OpenStreetMap with an animated bearing-rotated bus marker,
  route stops + route line (from Supabase), home pin, live speed badge, and a
  "signal lost" banner.
- **Driver mode** - one Start/End Trip control backed by an Android foreground
  service that streams GPS to Firebase RTDB (throttled ~7s, 12h safety auto-stop).
- **Proximity alarm** - pick 1 km / 500 m / 250 m / at-stop; the Cloudflare
  Worker pushes an FCM data message that fires a full-screen alarm, at most once
  per day per subscriber.
- **DB-driven** - buses/routes/stops/profiles come from Supabase, so it's a real
  MVP rather than hard-coded demo data (with graceful demo fallback).

## Architecture

```
Driver app  --GPS-->  Firebase RTDB /liveLocations/{busId}
                              |
                              v
Student app  <--stream--  Firebase RTDB
     |                        ^
     | Set alert              | read locations
     v                        |
Supabase proximity_subscriptions  <--read--  Cloudflare Worker (1-min cron)
     ^                                              |
     |------------------ FCM data push  <----------- (bus within threshold)
```

- `lib/` - Flutter app (screens, services, models, widgets).
- `supabase/` - Postgres schema, seed data, RLS policies (+ README).
- `cloudflare-worker/` - proximity-alert cron Worker.
- `native_config/` - Android manifest/gradle overlays applied on top of
  `flutter create`.
- `.github/workflows/build-apk.yml` - CI that builds a release APK.
- `database.rules.json`, `firebase.json` - RTDB config + rules.

## Quick start

See **SETUP.md** for the full ~20-min runbook. In short:

```bash
flutter create . --platforms=android,ios --org com.vidya --project-name vidya_trackit
cp -rf native_config/android/* android/
# 1) Supabase: run supabase/{schema,seed,policies}.sql; put URL + anon key in lib/config.dart
# 2) Firebase: flutterfire configure; firebase deploy --only database
# 3) Worker:  set secrets + wrangler deploy (see cloudflare-worker/README.md)
flutter pub get && flutter run
```

With nothing configured the app still runs in **demo mode** (screens + map).

## Demo logins

- **Student:** any username / password.
- **Driver:** `driver01` / `pass123`.

> Demo-only. See **SECURITY.md** before deploying.

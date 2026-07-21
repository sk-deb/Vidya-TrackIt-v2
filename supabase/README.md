# Supabase backend

Supabase (Postgres) is the **canonical relational store** for Vidya TrackIt:
routes, stops, buses, students, staff, and proximity-alert subscriptions.
High-frequency live GPS lives in Firebase RTDB, not here.

## Apply the schema

Easiest (dashboard):
1. Create a free project at supabase.com.
2. Open **SQL Editor** and run, in order:
   - `schema.sql`
   - `seed.sql`
   - `policies.sql`

Or with the CLI:
```bash
supabase link --project-ref <your-ref>
psql "$SUPABASE_DB_URL" -f schema.sql -f seed.sql -f policies.sql
```

## Get your keys

Project Settings -> API:
- **Project URL** and **anon public key** -> put in `lib/config.dart`
  (both are safe to embed in the app).
- **service_role key** -> Cloudflare Worker secret only. **Never** ship this in
  the app or commit it.

## Tables

| table | purpose |
|---|---|
| `routes` | route id + name + color |
| `stops` | ordered stops per route (drawn on the live map) |
| `buses` | bus id (matches RTDB key) + number + route |
| `students` | passenger profile + home location |
| `staff` | driver profile |
| `proximity_subscriptions` | who wants alerts, home, threshold, fcm token |

## Security note

MVP policies (`policies.sql`) are permissive so the anon key works with demo
logins. Tighten them when real Supabase Auth is added - see the TODO block in
that file and `SECURITY.md`.

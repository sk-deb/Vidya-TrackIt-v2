# Proximity alert Worker

A Cloudflare Worker (free tier) that fires the bus-proximity push alerts. It
replaces a paid Firebase Cloud Function and ties the hybrid backend together:

- reads **proximity subscriptions from Supabase** (`proximity_subscriptions`),
- reads each **bus's live position from Firebase RTDB** (`/liveLocations/{busId}`),
- sends an **FCM v1 data push** when a bus is within a subscriber's threshold,
  at most once per day per subscriber (in their timezone).

## Deploy

```bash
npm install -g wrangler
cd cloudflare-worker
wrangler login

# Firebase (for FCM + reading RTDB)
wrangler secret put FIREBASE_PROJECT_ID       # e.g. vidya-trackit
wrangler secret put FIREBASE_CLIENT_EMAIL     # from the service-account JSON
wrangler secret put FIREBASE_PRIVATE_KEY      # paste the full private_key
wrangler secret put RTDB_URL                  # https://<db>.firebaseio.com

# Supabase (for reading subscriptions + stamping last_fired_date)
wrangler secret put SUPABASE_URL              # https://<ref>.supabase.co
wrangler secret put SUPABASE_SERVICE_ROLE_KEY # Settings -> API (server secret!)

wrangler deploy
```

## Test without waiting for the cron

Just GET the deployed Worker URL - the `fetch` handler runs one pass and reports
how many alerts were sent:

```bash
curl https://vidya-trackit-proximity.<your-subdomain>.workers.dev
```

## Notes

- The `service_role` key bypasses Supabase RLS - keep it as a Worker secret
  only, never in the app.
- The Firebase `private_key` may contain literal `\n`; the Worker's `pemToDer`
  handles both escaped and real newlines.

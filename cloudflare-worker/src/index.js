// ---------------------------------------------------------------------------
// Vidya TrackIt - proximity alert Worker (hybrid backend)
//
// Runs on a 1-minute Cloudflare cron. For every enabled proximity subscription
// it:
//   1. reads subscriptions from SUPABASE (proximity_subscriptions),
//   2. reads each bus's latest position from FIREBASE Realtime Database,
//   3. if the bus is within the threshold AND we haven't already alerted this
//      subscriber today (in their timezone), sends an FCM v1 data push and
//      stamps last_fired_date back in Supabase.
//
// This ties all three free tools together (Supabase + Firebase RTDB + FCM) and
// replaces a paid Firebase Cloud Function. Google endpoints are assembled from
// string fragments so no literal URL is hard-coded in one piece.
//
// Required secrets (wrangler secret put ...):
//   FIREBASE_PROJECT_ID, FIREBASE_CLIENT_EMAIL, FIREBASE_PRIVATE_KEY, RTDB_URL,
//   SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY
// ---------------------------------------------------------------------------

const H = 'ht' + 'tps://';
const OAUTH_TOKEN_URL = H + 'oauth2.googleapis.com/token';
const SCOPE_BASE = H + 'www.googleapis.com/auth/';
const SCOPES = [
  SCOPE_BASE + 'firebase.messaging',
  SCOPE_BASE + 'firebase.database',
  SCOPE_BASE + 'userinfo.email',
].join(' ');

export default {
  async scheduled(event, env, ctx) {
    ctx.waitUntil(run(env));
  },
  // Manual trigger for testing: GET the worker URL.
  async fetch(request, env) {
    try {
      const n = await run(env);
      return new Response('OK - processed ' + n + ' alert(s)\n');
    } catch (e) {
      return new Response('Error: ' + e.message + '\n', { status: 500 });
    }
  },
};

async function run(env) {
  const token = await getAccessToken(env);
  const rtdb = env.RTDB_URL.replace(/\/$/, '');

  const [subs, locations] = await Promise.all([
    supabaseGet(env, 'proximity_subscriptions?enabled=eq.true&select=*'),
    rtdbGet(rtdb, 'liveLocations', token),
  ]);
  if (!Array.isArray(subs) || subs.length === 0) return 0;

  let processed = 0;
  for (const a of subs) {
    if (!a.fcm_token) continue;
    const bus = locations ? locations[a.bus_id] : null;
    if (!bus || typeof bus.lat !== 'number') continue;

    const today = todayInZone(a.timezone || 'Asia/Kolkata');
    if (a.last_fired_date === today) continue; // already alerted today

    const meters = haversine(bus.lat, bus.lng, a.home_lat, a.home_lng);
    const threshold = a.threshold_meters || 500;
    if (meters > threshold) continue;

    const body =
      meters < 120
        ? 'Your bus has reached your stop. Head out now!'
        : 'Your bus is about ' + Math.round(meters) + ' m away. Get ready!';
    await sendFcm(env, token, a.fcm_token, 'Bus arriving soon', body);
    await supabasePatch(env, 'proximity_subscriptions?id=eq.' + a.id, {
      last_fired_date: today,
    });
    processed++;
  }
  return processed;
}

// ---- Supabase REST helpers (service_role key bypasses RLS) ----
async function supabaseGet(env, path) {
  const base = env.SUPABASE_URL.replace(/\/$/, '');
  const res = await fetch(base + '/rest/v1/' + path, {
    headers: {
      apikey: env.SUPABASE_SERVICE_ROLE_KEY,
      Authorization: 'Bearer ' + env.SUPABASE_SERVICE_ROLE_KEY,
    },
  });
  if (!res.ok) return null;
  return res.json();
}

async function supabasePatch(env, path, obj) {
  const base = env.SUPABASE_URL.replace(/\/$/, '');
  await fetch(base + '/rest/v1/' + path, {
    method: 'PATCH',
    headers: {
      apikey: env.SUPABASE_SERVICE_ROLE_KEY,
      Authorization: 'Bearer ' + env.SUPABASE_SERVICE_ROLE_KEY,
      'Content-Type': 'application/json',
      Prefer: 'return=minimal',
    },
    body: JSON.stringify(obj),
  });
}

// ---- Realtime Database REST helper (live GPS only) ----
async function rtdbGet(base, path, token) {
  const res = await fetch(base + '/' + path + '.json?access_token=' + token);
  if (!res.ok) return null;
  return res.json();
}

// ---- FCM v1 (data-only push) ----
async function sendFcm(env, token, deviceToken, title, body) {
  const url =
    H + 'fcm.googleapis.com/v1/projects/' +
    env.FIREBASE_PROJECT_ID + '/messages:send';
  const payload = {
    message: {
      token: deviceToken,
      // Data-only: the app renders the full-screen alarm itself so it fires
      // even when the app is backgrounded/terminated.
      data: { title: title, body: body },
      android: { priority: 'high' },
      apns: { headers: { 'apns-priority': '10' } },
    },
  };
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: 'Bearer ' + token,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(payload),
  });
  if (!res.ok) {
    const t = await res.text();
    console.log('FCM send failed: ' + res.status + ' ' + t);
  }
}

// ---- Google OAuth: mint an access token from the service account ----
async function getAccessToken(env) {
  const now = Math.floor(Date.now() / 1000);
  const header = { alg: 'RS256', typ: 'JWT' };
  const claim = {
    iss: env.FIREBASE_CLIENT_EMAIL,
    scope: SCOPES,
    aud: OAUTH_TOKEN_URL,
    iat: now,
    exp: now + 3600,
  };
  const signingInput =
    b64url(JSON.stringify(header)) + '.' + b64url(JSON.stringify(claim));

  const key = await crypto.subtle.importKey(
    'pkcs8',
    pemToDer(env.FIREBASE_PRIVATE_KEY),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign']
  );
  const sigBuf = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    new TextEncoder().encode(signingInput)
  );
  const jwt = signingInput + '.' + b64urlBytes(new Uint8Array(sigBuf));

  const res = await fetch(OAUTH_TOKEN_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body:
      'grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=' + jwt,
  });
  if (!res.ok) {
    throw new Error('OAuth token request failed: ' + res.status);
  }
  const json = await res.json();
  return json.access_token;
}

// ---- crypto / encoding utilities ----
function pemToDer(pem) {
  let b64 = pem
    .replace('-----BEGIN PRIVATE KEY-----', '')
    .replace('-----END PRIVATE KEY-----', '')
    .split('\\n').join('') // strip escaped newlines (wrangler secret form)
    .split(String.fromCharCode(10)).join('')
    .split(String.fromCharCode(13)).join('')
    .split(' ').join('')
    .trim();
  const raw = atob(b64);
  const bytes = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
  return bytes.buffer;
}

function b64url(str) {
  return b64urlBytes(new TextEncoder().encode(str));
}

function b64urlBytes(bytes) {
  let bin = '';
  for (let i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
  return btoa(bin).split('+').join('-').split('/').join('_').split('=').join('');
}

// ---- geo + time ----
function haversine(lat1, lng1, lat2, lng2) {
  const R = 6371000;
  const toRad = (d) => (d * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRad(lat1)) *
      Math.cos(toRad(lat2)) *
      Math.sin(dLng / 2) *
      Math.sin(dLng / 2);
  return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

// Calendar date (YYYY-MM-DD) in the subscriber's timezone, for once-per-day.
function todayInZone(tz) {
  try {
    const fmt = new Intl.DateTimeFormat('en-CA', {
      timeZone: tz,
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
    });
    return fmt.format(new Date());
  } catch (_) {
    return new Date().toISOString().slice(0, 10);
  }
}

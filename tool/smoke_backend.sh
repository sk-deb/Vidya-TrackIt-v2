#!/usr/bin/env bash
# Vidya TrackIt - free backend smoke test (no phone/emulator).
# Env overrides: SUPABASE_URL, SUPABASE_ANON_KEY, RTDB_URL, WORKER_URL
set -euo pipefail

SUPABASE_URL="${SUPABASE_URL:-https://fbuulqztoxlpcatqcbzo.supabase.co}"
SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY:-eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImZidXVscXp0b3hscGNhdHFjYnpvIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODQ2MDg3NzEsImV4cCI6MjEwMDE4NDc3MX0.Gj5mpEASnEjg3i62Y_sB1U5kZmCCbzQtCNQhyP-EsVE}"
RTDB_URL="${RTDB_URL:-https://studio-4139704543-7c1ad-default-rtdb.firebaseio.com}"
RTDB_URL="${RTDB_URL%/}"
WORKER_URL="${WORKER_URL:-https://vidya-trackit-proximity.sriharikaleshk.workers.dev/}"

pass=0
fail=0
ok() { pass=$((pass + 1)); echo "PASS  $1"; }
bad() { fail=$((fail + 1)); echo "FAIL  $1"; }

auth=(-H "apikey: ${SUPABASE_ANON_KEY}" -H "Authorization: Bearer ${SUPABASE_ANON_KEY}" -H "Accept: application/json")

echo "=== Supabase ==="
for path_label in \
  "students?select=id,name&limit=1|students" \
  "staff?select=id,name&limit=1|staff" \
  "buses?select=id,bus_number&limit=1|buses" \
  "routes?select=id,name&limit=1|routes" \
  "stops?select=name&limit=1|stops"
do
  path="${path_label%%|*}"
  label="${path_label##*|}"
  code=$(curl -sS -o /tmp/supa_out.json -w "%{http_code}" \
    "${auth[@]}" "${SUPABASE_URL}/rest/v1/${path}" || true)
  if [[ "$code" == "200" ]]; then ok "$label (HTTP $code)"; else bad "$label (HTTP $code)"; fi
done

echo "=== Firebase RTDB ==="
ts=$(date +%s%3N 2>/dev/null || python3 -c 'import time; print(int(time.time()*1000))')
body=$(printf '{"lat":10.536,"lng":76.2,"speed":20,"heading":0,"timestamp":%s}' "$ts")
code=$(curl -sS -o /tmp/rtdb_w.json -w "%{http_code}" -X PUT \
  -H "Content-Type: application/json" \
  -d "$body" \
  "${RTDB_URL}/liveLocations/bus_12.json" || true)
if [[ "$code" == "200" ]]; then
  read_code=$(curl -sS -o /tmp/rtdb_r.json -w "%{http_code}" \
    "${RTDB_URL}/liveLocations/bus_12.json" || true)
  if [[ "$read_code" == "200" ]] && grep -q '"lat"' /tmp/rtdb_r.json; then
    ok "liveLocations/bus_12 write+read"
  else
    bad "RTDB read HTTP $read_code"
  fi
else
  bad "RTDB write HTTP $code"
fi

echo "=== Cloudflare Worker ==="
wcode=$(curl -sS -o /tmp/worker_out.txt -w "%{http_code}" -m 45 "$WORKER_URL" || true)
if [[ "$wcode" == "200" ]]; then
  ok "worker HTTP 200 ($(tr -d '\n' </tmp/worker_out.txt | head -c 80))"
else
  bad "worker HTTP $wcode"
fi

echo ""
echo "Result: ${pass} passed, ${fail} failed"
if [[ "$fail" -gt 0 ]]; then exit 1; fi
exit 0

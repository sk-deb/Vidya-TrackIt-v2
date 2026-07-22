# Vidya TrackIt - free backend smoke test (no phone/emulator needed).
# Usage (from repo root):
#   powershell -ExecutionPolicy Bypass -File tool/smoke_backend.ps1
# Optional env:
#   $env:SUPABASE_URL, $env:SUPABASE_ANON_KEY, $env:RTDB_URL, $env:WORKER_URL

$ErrorActionPreference = "Continue"

$supaUrl = if ($env:SUPABASE_URL) { $env:SUPABASE_URL } else { "https://fbuulqztoxlpcatqcbzo.supabase.co" }
$anon = if ($env:SUPABASE_ANON_KEY) { $env:SUPABASE_ANON_KEY } else {
  "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImZidXVscXp0b3hscGNhdHFjYnpvIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODQ2MDg3NzEsImV4cCI6MjEwMDE4NDc3MX0.Gj5mpEASnEjg3i62Y_sB1U5kZmCCbzQtCNQhyP-EsVE"
}
$rtdb = if ($env:RTDB_URL) { $env:RTDB_URL.TrimEnd("/") } else { "https://studio-4139704543-7c1ad-default-rtdb.firebaseio.com" }
$worker = if ($env:WORKER_URL) { $env:WORKER_URL } else { "https://vidya-trackit-proximity.sriharikaleshk.workers.dev/" }

$h = @{ apikey = $anon; Authorization = "Bearer $anon"; Accept = "application/json" }
$pass = 0; $fail = 0

function Ok($msg) { $script:pass++; Write-Host "PASS  $msg" }
function Bad($msg) { $script:fail++; Write-Host "FAIL  $msg" }

Write-Host "=== Supabase ==="
foreach ($q in @(
  @{ p = "students?select=id,name&limit=1"; n = "students" },
  @{ p = "staff?select=id,name&limit=1"; n = "staff" },
  @{ p = "buses?select=id,bus_number&limit=1"; n = "buses" },
  @{ p = "routes?select=id,name&limit=1"; n = "routes" },
  @{ p = "stops?select=name&limit=1"; n = "stops" }
)) {
  try {
    $null = Invoke-RestMethod -Uri "$supaUrl/rest/v1/$($q.p)" -Headers $h
    Ok $q.n
  } catch { Bad "$($q.n): $($_.Exception.Message)" }
}

Write-Host "=== Firebase RTDB ==="
try {
  $ts = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
  $body = (@{ lat = 10.536; lng = 76.2; speed = 20; heading = 0; timestamp = $ts } | ConvertTo-Json -Compress)
  $null = Invoke-RestMethod -Uri "$rtdb/liveLocations/bus_12.json" -Method Put -Body $body -ContentType "application/json"
  $r = Invoke-RestMethod -Uri "$rtdb/liveLocations/bus_12.json"
  if ($r.lat -and $r.timestamp) { Ok "liveLocations/bus_12 write+read" } else { Bad "RTDB incomplete payload" }
} catch { Bad "RTDB: $($_.Exception.Message)" }

Write-Host "=== Cloudflare Worker ==="
try {
  $out = cmd /c "curl -sS -m 45 -w `" %{http_code}`" `"$worker`""
  if ($out -match " 200$") { Ok "worker HTTP 200 ($out)" } else { Bad "worker: $out" }
} catch { Bad "worker: $($_.Exception.Message)" }

Write-Host ""
Write-Host "Result: $pass passed, $fail failed"
if ($fail -gt 0) { exit 1 }
exit 0

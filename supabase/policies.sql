-- ===========================================================================
-- Row Level Security policies for the MVP.
--
-- NOTE (MVP): logins are still demo-mode, so the app talks to Supabase with
-- the public anon key and we allow anon to read reference data and manage
-- proximity subscriptions. This is intentionally permissive for the prototype.
--
-- TODO before production (once real Supabase Auth is added):
--   * restrict students/staff reads to the owning auth.uid()
--   * restrict proximity_subscriptions writes to auth.uid() = user_id
--   * remove the broad anon policies below
-- The Cloudflare Worker uses the service_role key, which bypasses RLS.
-- ===========================================================================

alter table public.routes                  enable row level security;
alter table public.stops                   enable row level security;
alter table public.buses                   enable row level security;
alter table public.students                enable row level security;
alter table public.staff                   enable row level security;
alter table public.proximity_subscriptions enable row level security;

-- Reference data: readable by anon (needed to render buses/routes/stops).
create policy "read routes"   on public.routes   for select using (true);
create policy "read stops"    on public.stops    for select using (true);
create policy "read buses"    on public.buses    for select using (true);
create policy "read students" on public.students for select using (true);
create policy "read staff"    on public.staff    for select using (true);

-- Proximity subscriptions: anon may read + upsert during the MVP.
create policy "read subs"   on public.proximity_subscriptions
  for select using (true);
create policy "insert subs" on public.proximity_subscriptions
  for insert with check (true);
create policy "update subs" on public.proximity_subscriptions
  for update using (true) with check (true);

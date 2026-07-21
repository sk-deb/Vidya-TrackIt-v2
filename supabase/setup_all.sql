-- ===========================================================================
-- Vidya TrackIt - ONE-SHOT setup (schema + seed + MVP RLS policies)
-- Paste into Supabase Dashboard → SQL Editor → Run (once is enough).
-- Safe-ish to re-run: tables use IF NOT EXISTS; policies are dropped first.
-- ===========================================================================

-- ---------- schema ----------
create table if not exists public.routes (
  id          text primary key,
  name        text not null,
  color       text default '#7C3AED',
  created_at  timestamptz default now()
);

create table if not exists public.stops (
  id          uuid primary key default gen_random_uuid(),
  route_id    text references public.routes(id) on delete cascade,
  name        text not null,
  lat         double precision not null,
  lng         double precision not null,
  seq         int not null,
  created_at  timestamptz default now()
);
create index if not exists stops_route_seq_idx on public.stops(route_id, seq);

create table if not exists public.buses (
  id          text primary key,
  bus_number  text not null,
  route_id    text references public.routes(id),
  capacity    int default 40,
  created_at  timestamptz default now()
);

create table if not exists public.students (
  id              text primary key,
  name            text not null,
  roll_no         text,
  department      text,
  boarding_stop   text,
  home_lat        double precision,
  home_lng        double precision,
  bus_id          text references public.buses(id),
  guardian_masked text,
  created_at      timestamptz default now()
);

create table if not exists public.staff (
  id          text primary key,
  name        text not null,
  bus_id      text references public.buses(id),
  created_at  timestamptz default now()
);

create table if not exists public.proximity_subscriptions (
  id                uuid primary key default gen_random_uuid(),
  user_id           text not null,
  bus_id            text references public.buses(id),
  home_lat          double precision not null,
  home_lng          double precision not null,
  threshold_meters  int not null default 500,
  fcm_token         text,
  timezone          text default 'Asia/Kolkata',
  enabled           boolean default true,
  last_fired_date   date,
  updated_at        timestamptz default now(),
  unique (user_id, bus_id)
);
create index if not exists subs_enabled_idx on public.proximity_subscriptions(enabled);

-- ---------- seed ----------
insert into public.routes (id, name, color) values
  ('12', 'Route 12 - Thrissur Town to Vidya Engineering College', '#7C3AED')
on conflict (id) do update set name = excluded.name, color = excluded.color;

insert into public.buses (id, bus_number, route_id, capacity) values
  ('bus_12', 'KL-08 AV 4412', '12', 45)
on conflict (id) do update set bus_number = excluded.bus_number, route_id = excluded.route_id;

-- Only seed stops if this route has none yet (avoids duplicates on re-run).
insert into public.stops (route_id, name, lat, lng, seq)
select v.route_id, v.name, v.lat, v.lng, v.seq
from (values
  ('12', 'Thrissur Round',            10.5276, 76.2144, 1),
  ('12', 'Punkunnam',                 10.5360, 76.2000, 2),
  ('12', 'Mannuthy',                  10.5180, 76.2760, 3),
  ('12', 'Amala Nagar',               10.5540, 76.2905, 4),
  ('12', 'Thalakkottukara',          10.6010, 76.3230, 5),
  ('12', 'Vidya Engineering College', 10.6154, 76.3350, 6)
) as v(route_id, name, lat, lng, seq)
where not exists (select 1 from public.stops s where s.route_id = '12');

insert into public.students
  (id, name, roll_no, department, boarding_stop, home_lat, home_lng, bus_id, guardian_masked)
values
  ('TL2024CS118', 'Rahul Menon', 'VEC-CS-118', 'Computer Science',
   'Punkunnam', 10.5276, 76.2144, 'bus_12', '+91 98****43')
on conflict (id) do update set
  name = excluded.name, roll_no = excluded.roll_no, department = excluded.department,
  boarding_stop = excluded.boarding_stop, home_lat = excluded.home_lat,
  home_lng = excluded.home_lng, bus_id = excluded.bus_id,
  guardian_masked = excluded.guardian_masked;

insert into public.staff (id, name, bus_id) values
  ('driver01', 'Suresh K', 'bus_12')
on conflict (id) do update set name = excluded.name, bus_id = excluded.bus_id;

-- ---------- RLS (MVP: permissive anon - see SECURITY.md) ----------
alter table public.routes                  enable row level security;
alter table public.stops                   enable row level security;
alter table public.buses                   enable row level security;
alter table public.students                enable row level security;
alter table public.staff                   enable row level security;
alter table public.proximity_subscriptions enable row level security;

drop policy if exists "read routes"   on public.routes;
drop policy if exists "read stops"    on public.stops;
drop policy if exists "read buses"    on public.buses;
drop policy if exists "read students" on public.students;
drop policy if exists "read staff"    on public.staff;
drop policy if exists "read subs"     on public.proximity_subscriptions;
drop policy if exists "insert subs"   on public.proximity_subscriptions;
drop policy if exists "update subs"   on public.proximity_subscriptions;

create policy "read routes"   on public.routes   for select using (true);
create policy "read stops"    on public.stops    for select using (true);
create policy "read buses"    on public.buses    for select using (true);
create policy "read students" on public.students for select using (true);
create policy "read staff"    on public.staff    for select using (true);

create policy "read subs"   on public.proximity_subscriptions
  for select using (true);
create policy "insert subs" on public.proximity_subscriptions
  for insert with check (true);
create policy "update subs" on public.proximity_subscriptions
  for update using (true) with check (true);

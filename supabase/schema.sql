-- ===========================================================================
-- Vidya TrackIt - Supabase (Postgres) schema
-- Holds the canonical relational data: routes, stops, buses, students, staff,
-- and proximity-alert subscriptions. Live GPS lives in Firebase RTDB, not here.
-- Apply in the Supabase SQL editor (or `supabase db push`). Then run seed.sql
-- and policies.sql.
-- ===========================================================================

-- Routes (e.g. "Route 12")
create table if not exists public.routes (
  id          text primary key,               -- e.g. '12'
  name        text not null,
  color       text default '#7C3AED',
  created_at  timestamptz default now()
);

-- Ordered stops along a route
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

-- Buses
create table if not exists public.buses (
  id          text primary key,               -- e.g. 'bus_12' (matches RTDB key)
  bus_number  text not null,                  -- e.g. 'KL-08 AV 4412'
  route_id    text references public.routes(id),
  capacity    int default 40,
  created_at  timestamptz default now()
);

-- Students (passengers)
create table if not exists public.students (
  id              text primary key,           -- college id, e.g. 'TL2024CS118'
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

-- Staff (drivers)
create table if not exists public.staff (
  id          text primary key,               -- e.g. 'driver01'
  name        text not null,
  bus_id      text references public.buses(id),
  created_at  timestamptz default now()
);

-- Proximity-alert subscriptions (the Cloudflare Worker reads these)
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
  last_fired_date   date,                     -- Worker-managed (once/day de-dupe)
  updated_at        timestamptz default now(),
  unique (user_id, bus_id)
);
create index if not exists subs_enabled_idx on public.proximity_subscriptions(enabled);

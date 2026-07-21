-- ===========================================================================
-- Demo seed data for Vidya TrackIt (Vidya Engineering College, Thrissur).
-- Run after schema.sql. Safe to re-run (upserts on conflict).
-- ===========================================================================

insert into public.routes (id, name, color) values
  ('12', 'Route 12 - Thrissur Town to Vidya Engineering College', '#7C3AED')
on conflict (id) do update set name = excluded.name, color = excluded.color;

insert into public.buses (id, bus_number, route_id, capacity) values
  ('bus_12', 'KL-08 AV 4412', '12', 45)
on conflict (id) do update set bus_number = excluded.bus_number, route_id = excluded.route_id;

-- Stops along Route 12 (Thrissur -> college), in travel order.
insert into public.stops (route_id, name, lat, lng, seq) values
  ('12', 'Thrissur Round',            10.5276, 76.2144, 1),
  ('12', 'Punkunnam',                 10.5360, 76.2000, 2),
  ('12', 'Mannuthy',                  10.5180, 76.2760, 3),
  ('12', 'Amala Nagar',               10.5540, 76.2905, 4),
  ('12', 'Thalakkottukara',          10.6010, 76.3230, 5),
  ('12', 'Vidya Engineering College', 10.6154, 76.3350, 6)
on conflict do nothing;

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

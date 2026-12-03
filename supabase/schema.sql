-- Gym Data Recorrido · esquema de Supabase
-- Pegar en Supabase → SQL Editor → Run.

create table if not exists public.gd_config (
  key        text primary key,
  data       jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create table if not exists public.gd_rondas (
  id         text primary key,
  data       jsonb not null,
  created    bigint not null default (extract(epoch from now()) * 1000)::bigint,
  updated_at timestamptz not null default now()
);

alter table public.gd_config enable row level security;
alter table public.gd_rondas enable row level security;

-- Solo usuarios con sesión iniciada pueden leer y escribir.
drop policy if exists "gd_config staff" on public.gd_config;
create policy "gd_config staff" on public.gd_config
  for all to authenticated using (true) with check (true);

drop policy if exists "gd_rondas staff" on public.gd_rondas;
create policy "gd_rondas staff" on public.gd_rondas
  for all to authenticated using (true) with check (true);

-- Fotos: bucket público (las URLs son al azar); solo usuarios con sesión pueden subir.
insert into storage.buckets (id, name, public)
values ('recorrido-fotos', 'recorrido-fotos', true)
on conflict (id) do nothing;

drop policy if exists "fotos subir" on storage.objects;
create policy "fotos subir" on storage.objects
  for insert to authenticated with check (bucket_id = 'recorrido-fotos');

-- Permisos de la Data API (necesarios si el proyecto no los otorga automáticamente).
-- La seguridad real la dan las reglas RLS de arriba: sin sesión iniciada no se lee ni se escribe nada.
grant usage on schema public to authenticated;
grant select, insert, update, delete on public.gd_config, public.gd_rondas to authenticated;

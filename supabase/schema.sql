-- Gym Data Recorrido · esquema completo (se puede volver a correr sin problema).
-- Pegar en Supabase → SQL Editor → Run.

-- ============ Tablas ============
create table if not exists public.gd_config (
  key        text primary key,
  data       jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create table if not exists public.gd_rondas (
  id         text primary key,
  data       jsonb not null default '{}'::jsonb,
  created    bigint not null default (extract(epoch from now()) * 1000)::bigint,
  updated_at timestamptz not null default now()
);

-- Un documento por sector y recorrido: permite que cada perfil solo vea lo suyo.
create table if not exists public.gd_items (
  id         text primary key,
  round_id   text not null references public.gd_rondas(id) on delete cascade,
  sector_id  text not null,
  data       jsonb not null default '{"items":{}}'::jsonb,
  updated_by uuid,
  updated_at timestamptz not null default now()
);
create index if not exists gd_items_round on public.gd_items(round_id);

create table if not exists public.gd_perfiles (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  email      text,
  nombre     text not null default '',
  cargo      text not null default '',
  rol        text not null default 'pendiente' check (rol in ('admin','coord','pendiente')),
  sectores   text[] not null default '{}',
  created_at timestamptz not null default now()
);

create table if not exists public.gd_log (
  id       uuid primary key default gen_random_uuid(),
  at       timestamptz not null default now(),
  user_id  uuid not null,
  email    text,
  nombre   text,
  cargo    text,
  rol      text,
  action   text not null,
  detail   text,
  sector   text,
  round_id text
);
create index if not exists gd_log_at   on public.gd_log(at desc);
create index if not exists gd_log_user on public.gd_log(user_id, at desc);

-- ============ Funciones de permisos ============
create or replace function public.gd_rol() returns text
language sql stable security definer set search_path = public as $$
  select rol from public.gd_perfiles where user_id = auth.uid()
$$;

create or replace function public.gd_puede(sec text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.gd_perfiles p
    where p.user_id = auth.uid()
      and (p.rol = 'admin' or (p.rol = 'coord' and sec = any (p.sectores)))
  )
$$;

grant execute on function public.gd_rol(), public.gd_puede(text) to authenticated;

-- ============ Perfil automático al crear una cuenta ============
-- La primera cuenta del sistema queda como dirección (admin). Las demás quedan
-- "pendiente" (sin acceso a nada) hasta que la dirección les asigne un rol.
create or replace function public.gd_nuevo_usuario() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.gd_perfiles (user_id, email, rol)
  values (new.id, new.email,
          case when exists (select 1 from public.gd_perfiles where rol = 'admin') then 'pendiente' else 'admin' end)
  on conflict (user_id) do nothing;
  return new;
end $$;

drop trigger if exists gd_on_auth_user on auth.users;
create trigger gd_on_auth_user after insert on auth.users
  for each row execute function public.gd_nuevo_usuario();

-- Cuentas que ya existían: perfil pendiente, y la más antigua queda como dirección.
insert into public.gd_perfiles (user_id, email, rol)
  select id, email, 'pendiente' from auth.users
  on conflict (user_id) do nothing;

update public.gd_perfiles set rol = 'admin'
  where user_id = (select id from auth.users order by created_at limit 1)
    and not exists (select 1 from public.gd_perfiles where rol = 'admin');

-- ============ Migración de recorridos anteriores (items dentro del recorrido -> gd_items) ============
insert into public.gd_items (id, round_id, sector_id, data)
  select r.id || '|' || split_part(e.key, '|', 1), r.id, split_part(e.key, '|', 1),
         jsonb_build_object('items', jsonb_object_agg(e.key, e.value))
  from public.gd_rondas r
  cross join lateral jsonb_each(coalesce(r.data -> 'items', '{}'::jsonb)) e
  where e.key like '%|%'
  group by r.id, split_part(e.key, '|', 1)
  on conflict (id) do nothing;

update public.gd_rondas set data = data - 'items' where data ? 'items';

-- ============ Seguridad (RLS) ============
alter table public.gd_config   enable row level security;
alter table public.gd_rondas   enable row level security;
alter table public.gd_items    enable row level security;
alter table public.gd_perfiles enable row level security;
alter table public.gd_log      enable row level security;

drop policy if exists "gd_config staff"   on public.gd_config;
drop policy if exists "gd_rondas staff"   on public.gd_rondas;
drop policy if exists "gd_config leer"    on public.gd_config;
drop policy if exists "gd_config admin"   on public.gd_config;
drop policy if exists "gd_rondas leer"    on public.gd_rondas;
drop policy if exists "gd_rondas admin"   on public.gd_rondas;
drop policy if exists "gd_items sector"   on public.gd_items;
drop policy if exists "gd_perfiles ver"   on public.gd_perfiles;
drop policy if exists "gd_perfiles admin" on public.gd_perfiles;
drop policy if exists "gd_log insertar"   on public.gd_log;
drop policy if exists "gd_log ver"        on public.gd_log;

-- Configuración (áreas y sectores): la ven dirección y coordinación; solo la dirección la cambia.
create policy "gd_config leer"  on public.gd_config for select to authenticated using (public.gd_rol() in ('admin','coord'));
create policy "gd_config admin" on public.gd_config for all    to authenticated using (public.gd_rol() = 'admin') with check (public.gd_rol() = 'admin');

-- Recorridos (fecha y estado): los ven ambos; solo la dirección los crea y cierra.
create policy "gd_rondas leer"  on public.gd_rondas for select to authenticated using (public.gd_rol() in ('admin','coord'));
create policy "gd_rondas admin" on public.gd_rondas for all    to authenticated using (public.gd_rol() = 'admin') with check (public.gd_rol() = 'admin');

-- Datos del recorrido: cada perfil solo lee y escribe sus sectores; la dirección, todos.
create policy "gd_items sector" on public.gd_items for all to authenticated
  using (public.gd_puede(sector_id)) with check (public.gd_puede(sector_id));

-- Perfiles: cada uno ve el suyo; la dirección ve y cambia todos.
create policy "gd_perfiles ver"   on public.gd_perfiles for select to authenticated using (user_id = auth.uid() or public.gd_rol() = 'admin');
create policy "gd_perfiles admin" on public.gd_perfiles for all    to authenticated using (public.gd_rol() = 'admin') with check (public.gd_rol() = 'admin');

-- Registro de actividad: cada uno escribe el suyo; la dirección ve el de todos.
create policy "gd_log insertar" on public.gd_log for insert to authenticated
  with check (user_id = auth.uid() and public.gd_rol() in ('admin','coord'));
create policy "gd_log ver" on public.gd_log for select to authenticated
  using (public.gd_rol() = 'admin' or user_id = auth.uid());

-- ============ Permisos de la Data API ============
grant usage on schema public to authenticated;
grant select, insert, update, delete on public.gd_config, public.gd_rondas, public.gd_items, public.gd_perfiles to authenticated;
grant select, insert on public.gd_log to authenticated;

-- ============ Fotos ============
-- Bucket público (las direcciones son al azar); solo perfiles con acceso pueden subir.
insert into storage.buckets (id, name, public)
values ('recorrido-fotos', 'recorrido-fotos', true)
on conflict (id) do nothing;

drop policy if exists "fotos subir" on storage.objects;
create policy "fotos subir" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'recorrido-fotos' and public.gd_rol() in ('admin','coord'));

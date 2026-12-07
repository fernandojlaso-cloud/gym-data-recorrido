-- Gym Data Recorrido · esquema completo MULTI-GIMNASIO (se puede volver a correr sin problema).
-- Pegar en Supabase → SQL Editor → Run.
-- Cada gimnasio tiene sus propios sectores, áreas, perfiles, recorridos y registro.
-- Las cuentas ya existentes quedan dentro del gimnasio "Megatlon Núñez".

-- ============ Tablas base ============
create table if not exists public.gd_config (
  key        text not null,
  data       jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create table if not exists public.gd_rondas (
  id         text primary key,
  data       jsonb not null default '{}'::jsonb,
  created    bigint not null default (extract(epoch from now()) * 1000)::bigint,
  updated_at timestamptz not null default now()
);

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

-- ============ Gimnasios ============
create table if not exists public.gd_gimnasios (
  id          text primary key,            -- código: el nombre sin tildes ni espacios (ej: megatlon-nunez)
  nombre      text not null,
  configurado boolean not null default false,  -- false hasta que se cargan sectores y espacios
  created_at  timestamptz not null default now()
);

-- El gimnasio de las cuentas que ya existían.
insert into public.gd_gimnasios (id, nombre, configurado)
values ('megatlon-nunez', 'Megatlon Núñez', true)
on conflict (id) do nothing;

-- ============ gym_id en todas las tablas ============
alter table public.gd_perfiles add column if not exists gym_id text references public.gd_gimnasios(id);
update public.gd_perfiles set gym_id = 'megatlon-nunez' where gym_id is null;

-- Funciones de permisos (dependen de gd_perfiles.gym_id)
create or replace function public.gd_gym() returns text
language sql stable security definer set search_path = public as $$
  select gym_id from public.gd_perfiles where user_id = auth.uid()
$$;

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

grant execute on function public.gd_gym(), public.gd_rol(), public.gd_puede(text) to authenticated;

alter table public.gd_config  add column if not exists gym_id text references public.gd_gimnasios(id);
alter table public.gd_rondas  add column if not exists gym_id text references public.gd_gimnasios(id);
alter table public.gd_items   add column if not exists gym_id text references public.gd_gimnasios(id);
alter table public.gd_log     add column if not exists gym_id text references public.gd_gimnasios(id);

update public.gd_config set gym_id = 'megatlon-nunez' where gym_id is null;
update public.gd_rondas set gym_id = 'megatlon-nunez' where gym_id is null;
update public.gd_items  set gym_id = 'megatlon-nunez' where gym_id is null;
update public.gd_log    set gym_id = 'megatlon-nunez' where gym_id is null;

alter table public.gd_config alter column gym_id set not null;
alter table public.gd_rondas alter column gym_id set default public.gd_gym();
alter table public.gd_rondas alter column gym_id set not null;
alter table public.gd_items  alter column gym_id set default public.gd_gym();
alter table public.gd_items  alter column gym_id set not null;
alter table public.gd_log    alter column gym_id set default public.gd_gym();
alter table public.gd_log    alter column gym_id set not null;

-- gd_config: la clave pasa a ser (gimnasio, clave)
do $$
begin
  if not exists (
    select 1 from pg_constraint c
    join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any (c.conkey)
    where c.conrelid = 'public.gd_config'::regclass and c.contype = 'p' and a.attname = 'gym_id'
  ) then
    alter table public.gd_config drop constraint if exists gd_config_pkey;
    alter table public.gd_config add primary key (gym_id, key);
  end if;
end $$;

create index if not exists gd_rondas_gym on public.gd_rondas(gym_id, created desc);
create index if not exists gd_items_gym  on public.gd_items(gym_id);
create index if not exists gd_log_gym_at on public.gd_log(gym_id, at desc);
create index if not exists gd_log_user   on public.gd_log(user_id, at desc);

-- ============ Director (puede crear gimnasios y entrar a cualquiera) ============
create table if not exists public.gd_superadmins (email text primary key);
alter table public.gd_superadmins enable row level security;   -- sin políticas: nadie la lee desde la app
insert into public.gd_superadmins (email) values ('director.gymdata@gmail.com') on conflict do nothing;

create or replace function public.gd_es_super() returns boolean
language sql stable security definer set search_path = public, auth as $$
  select exists (select 1 from auth.users u join public.gd_superadmins s on lower(s.email) = lower(u.email) where u.id = auth.uid())
$$;

create or replace function public.gd_gimnasios_todos() returns setof public.gd_gimnasios
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.gd_es_super() then raise exception 'solo el director' using errcode = '42501'; end if;
  return query select * from public.gd_gimnasios order by created_at;
end $$;

create or replace function public.gd_crear_gimnasio(nombre text) returns text
language plpgsql security definer set search_path = public as $$
declare base text; gid text; n int := 0;
begin
  if not public.gd_es_super() then raise exception 'solo el director puede crear gimnasios' using errcode = '42501'; end if;
  if nullif(trim(coalesce(nombre, '')), '') is null then raise exception 'falta el nombre'; end if;
  base := public.gd_slug(nombre); gid := base;
  while exists (select 1 from public.gd_gimnasios where id = gid) loop n := n + 1; gid := base || '-' || n; end loop;
  insert into public.gd_gimnasios (id, nombre) values (gid, trim(nombre));
  update public.gd_perfiles set gym_id = gid, rol = 'admin' where user_id = auth.uid();
  return gid;
end $$;

create or replace function public.gd_cambiar_gimnasio(codigo text) returns text
language plpgsql security definer set search_path = public as $$
declare gid text;
begin
  if not public.gd_es_super() then raise exception 'solo el director' using errcode = '42501'; end if;
  if nullif(trim(coalesce(codigo, '')), '') is null then      -- vacío: volver a "sin gimnasio"
    update public.gd_perfiles set gym_id = null where user_id = auth.uid();
    return null;
  end if;
  select id into gid from public.gd_gimnasios where id = public.gd_slug(coalesce(codigo, ''));
  if gid is null then raise exception 'no existe ese gimnasio'; end if;
  update public.gd_perfiles set gym_id = gid, rol = 'admin' where user_id = auth.uid();
  return gid;
end $$;

revoke all on function public.gd_es_super(), public.gd_gimnasios_todos(), public.gd_crear_gimnasio(text), public.gd_cambiar_gimnasio(text) from public, anon;
grant execute on function public.gd_es_super(), public.gd_gimnasios_todos(), public.gd_crear_gimnasio(text), public.gd_cambiar_gimnasio(text) to authenticated;

-- Si la cuenta del director ya existía, queda como dirección.
update public.gd_perfiles set rol = 'admin'
  where lower(email) in (select lower(email) from public.gd_superadmins);

-- ============ Alta de cuentas ============
-- Código de gimnasio a partir del nombre (igual que en la app).
create or replace function public.gd_slug(t text) returns text
language sql immutable as $$
  select coalesce(nullif(trim(both '-' from regexp_replace(
    translate(lower(coalesce(t, '')), 'áéíóúüñàèìòùâêîôûãõç', 'aeiouunaeiouaeiouaoc'),
    '[^a-z0-9]+', '-', 'g')), ''), 'gimnasio')
$$;

-- Nombre de un gimnasio a partir de su código (para avisar si no existe al crear la cuenta).
create or replace function public.gd_gym_nombre(codigo text) returns text
language sql stable security definer set search_path = public as $$
  select nombre from public.gd_gimnasios where id = public.gd_slug(codigo)
$$;
grant execute on function public.gd_gym_nombre(text) to anon, authenticated;

-- Cuenta con "gym": queda pendiente en ese gimnasio hasta que la dirección la apruebe.
-- Los gimnasios NO se crean desde el alta pública: solo el director (ver gd_superadmins).
-- La cuenta del director queda como dirección y sin gimnasio, hasta que cree o elija uno.
create or replace function public.gd_nuevo_usuario() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  cod text := nullif(trim(coalesce(new.raw_user_meta_data ->> 'gym', '')), '');
  gid text;
begin
  if exists (select 1 from public.gd_superadmins where lower(email) = lower(new.email)) then
    insert into public.gd_perfiles (user_id, email, rol, gym_id) values (new.id, new.email, 'admin', null)
      on conflict (user_id) do nothing;
  else
    select id into gid from public.gd_gimnasios where id = public.gd_slug(coalesce(cod, ''));
    insert into public.gd_perfiles (user_id, email, rol, gym_id) values (new.id, new.email, 'pendiente', gid)
      on conflict (user_id) do nothing;
  end if;
  return new;
end $$;

drop trigger if exists gd_on_auth_user on auth.users;
create trigger gd_on_auth_user after insert on auth.users
  for each row execute function public.gd_nuevo_usuario();

-- Cuentas que ya existían sin perfil: pendientes en Megatlon Núñez.
insert into public.gd_perfiles (user_id, email, rol, gym_id)
  select id, email, 'pendiente', 'megatlon-nunez' from auth.users
  on conflict (user_id) do nothing;

-- Si no hay ninguna dirección en Megatlon Núñez, queda la cuenta más antigua.
update public.gd_perfiles set rol = 'admin'
  where user_id = (select id from auth.users order by created_at limit 1)
    and gym_id = 'megatlon-nunez'
    and not exists (select 1 from public.gd_perfiles where rol = 'admin' and gym_id = 'megatlon-nunez');

-- ============ Migración de recorridos viejos (items dentro del recorrido -> gd_items) ============
insert into public.gd_items (id, round_id, sector_id, gym_id, data)
  select r.id || '|' || split_part(e.key, '|', 1), r.id, split_part(e.key, '|', 1), r.gym_id,
         jsonb_build_object('items', jsonb_object_agg(e.key, e.value))
  from public.gd_rondas r
  cross join lateral jsonb_each(coalesce(r.data -> 'items', '{}'::jsonb)) e
  where e.key like '%|%'
  group by r.id, r.gym_id, split_part(e.key, '|', 1)
  on conflict (id) do nothing;

update public.gd_rondas set data = data - 'items' where data ? 'items';

-- ============ Seguridad (RLS): cada gimnasio solo ve lo suyo ============
alter table public.gd_gimnasios enable row level security;
alter table public.gd_config    enable row level security;
alter table public.gd_rondas    enable row level security;
alter table public.gd_items     enable row level security;
alter table public.gd_perfiles  enable row level security;
alter table public.gd_log       enable row level security;

drop policy if exists "gd_gimnasios ver"     on public.gd_gimnasios;
drop policy if exists "gd_gimnasios admin"   on public.gd_gimnasios;
drop policy if exists "gd_config staff"      on public.gd_config;
drop policy if exists "gd_config leer"       on public.gd_config;
drop policy if exists "gd_config admin"      on public.gd_config;
drop policy if exists "gd_rondas staff"      on public.gd_rondas;
drop policy if exists "gd_rondas leer"       on public.gd_rondas;
drop policy if exists "gd_rondas admin"      on public.gd_rondas;
drop policy if exists "gd_items sector"      on public.gd_items;
drop policy if exists "gd_perfiles ver"      on public.gd_perfiles;
drop policy if exists "gd_perfiles admin"    on public.gd_perfiles;
drop policy if exists "gd_log insertar"      on public.gd_log;
drop policy if exists "gd_log ver"           on public.gd_log;

-- Gimnasio: lo ven los de ese gimnasio; solo su dirección lo modifica.
create policy "gd_gimnasios ver" on public.gd_gimnasios for select to authenticated
  using (id = public.gd_gym());
create policy "gd_gimnasios admin" on public.gd_gimnasios for update to authenticated
  using (id = public.gd_gym() and public.gd_rol() = 'admin')
  with check (id = public.gd_gym() and public.gd_rol() = 'admin');

-- Configuración (áreas y sectores): la ven dirección y coordinación; solo la dirección la cambia.
create policy "gd_config leer" on public.gd_config for select to authenticated
  using (gym_id = public.gd_gym() and public.gd_rol() in ('admin','coord'));
create policy "gd_config admin" on public.gd_config for all to authenticated
  using (gym_id = public.gd_gym() and public.gd_rol() = 'admin')
  with check (gym_id = public.gd_gym() and public.gd_rol() = 'admin');

-- Recorridos: los ven ambos roles; solo la dirección los crea y cierra.
create policy "gd_rondas leer" on public.gd_rondas for select to authenticated
  using (gym_id = public.gd_gym() and public.gd_rol() in ('admin','coord'));
create policy "gd_rondas admin" on public.gd_rondas for all to authenticated
  using (gym_id = public.gd_gym() and public.gd_rol() = 'admin')
  with check (gym_id = public.gd_gym() and public.gd_rol() = 'admin');

-- Datos del recorrido: cada perfil solo lee y escribe sus sectores; la dirección, todos.
create policy "gd_items sector" on public.gd_items for all to authenticated
  using (gym_id = public.gd_gym() and public.gd_puede(sector_id))
  with check (gym_id = public.gd_gym() and public.gd_puede(sector_id));

-- Perfiles: cada uno ve el suyo; la dirección ve y cambia los de su gimnasio.
create policy "gd_perfiles ver" on public.gd_perfiles for select to authenticated
  using (user_id = auth.uid() or (gym_id = public.gd_gym() and public.gd_rol() = 'admin'));
create policy "gd_perfiles admin" on public.gd_perfiles for all to authenticated
  using (gym_id = public.gd_gym() and public.gd_rol() = 'admin')
  with check (gym_id = public.gd_gym() and public.gd_rol() = 'admin');

-- Registro de actividad: cada uno escribe el suyo; la dirección ve el de su gimnasio.
create policy "gd_log insertar" on public.gd_log for insert to authenticated
  with check (user_id = auth.uid() and gym_id = public.gd_gym() and public.gd_rol() in ('admin','coord'));
create policy "gd_log ver" on public.gd_log for select to authenticated
  using (gym_id = public.gd_gym() and (public.gd_rol() = 'admin' or user_id = auth.uid()));

-- ============ Permisos de la Data API ============
grant usage on schema public to authenticated, anon;
grant select, update on public.gd_gimnasios to authenticated;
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

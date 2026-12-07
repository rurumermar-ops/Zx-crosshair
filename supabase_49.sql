-- ============================================================================
--  Zx_Crosshair 💎 · versión 4.9: miras de la comunidad (con votos) e invitaciones (7 días Premium)
--  Pégalo entero en Supabase › SQL Editor › New query › Run. Se puede ejecutar más de una vez.
--  (Necesita que antes hayas ejecutado supabase_setup.sql y supabase_premium.sql.)
-- ============================================================================

-- IP de quien llama (Supabase la pasa en las cabeceras)
create or replace function public._ip() returns text
language sql stable set search_path = public as $$
  select coalesce(nullif(current_setting('request.headers', true)::json->>'cf-connecting-ip', ''),
                  nullif(split_part(coalesce(current_setting('request.headers', true)::json->>'x-forwarded-for', ''), ',', 1), ''),
                  '')
$$;

-- ============================================================================
--  1) MIRAS DE LA COMUNIDAD
-- ============================================================================
create table if not exists public.miras_comunidad (
  id          bigserial primary key,
  nombre      text not null check (char_length(nombre) between 2 and 30),
  cfg         jsonb not null check (char_length(cfg::text) <= 4000),
  autor       text not null default 'Anónimo' check (char_length(autor) <= 24),
  dispositivo text not null check (char_length(dispositivo) <= 100),
  ip          text,
  creada      timestamptz not null default now(),
  votos       int not null default 0,
  oculta      boolean not null default false
);
create index if not exists miras_votos_idx on public.miras_comunidad (votos desc, creada desc);
create index if not exists miras_creada_idx on public.miras_comunidad (creada desc);

create table if not exists public.votos_mira (
  mira_id     bigint not null references public.miras_comunidad(id) on delete cascade,
  dispositivo text not null,
  ip          text,
  t           timestamptz not null default now(),
  primary key (mira_id, dispositivo)
);
create index if not exists votos_ip_idx on public.votos_mira (ip, t);

alter table public.miras_comunidad enable row level security;
alter table public.votos_mira enable row level security;
drop policy if exists "admin gestiona miras" on public.miras_comunidad;
create policy "admin gestiona miras" on public.miras_comunidad for all to authenticated
  using (public.es_admin()) with check (public.es_admin());
revoke all on public.miras_comunidad, public.votos_mira from anon;
grant select, update, delete on public.miras_comunidad to authenticated;

create or replace function public.publicar_mira(p_nombre text, p_cfg jsonb, p_autor text, p_dispositivo text)
returns json language plpgsql security definer set search_path = public as $$
declare n text := left(trim(coalesce(p_nombre, '')), 30); a text := left(trim(coalesce(p_autor, '')), 24); m bigint;
begin
  if char_length(n) < 2 then return json_build_object('ok', false, 'error', 'nombre'); end if;
  if p_cfg is null or jsonb_typeof(p_cfg) <> 'object' or char_length(p_cfg::text) > 4000 then
    return json_build_object('ok', false, 'error', 'datos'); end if;
  if coalesce(p_dispositivo, '') = '' then return json_build_object('ok', false, 'error', 'datos'); end if;
  if (select count(*) from public.miras_comunidad where (dispositivo = p_dispositivo or (ip = public._ip() and public._ip() <> ''))
        and creada > now() - interval '1 day') >= 5 then
    return json_build_object('ok', false, 'error', 'limite'); end if;
  insert into public.miras_comunidad (nombre, cfg, autor, dispositivo, ip)
    values (n, p_cfg - 'image', case when a = '' then 'Anónimo' else a end, left(p_dispositivo, 100), public._ip())
    returning id into m;
  return json_build_object('ok', true, 'id', m);
end $$;

create or replace function public.votar_mira(p_id bigint, p_dispositivo text)
returns json language plpgsql security definer set search_path = public as $$
declare v int; ya boolean;
begin
  if coalesce(p_dispositivo, '') = '' then return json_build_object('ok', false, 'error', 'datos'); end if;
  if not exists (select 1 from public.miras_comunidad where id = p_id and not oculta) then
    return json_build_object('ok', false, 'error', 'no_existe'); end if;
  ya := exists (select 1 from public.votos_mira where mira_id = p_id and dispositivo = p_dispositivo);
  if ya then
    delete from public.votos_mira where mira_id = p_id and dispositivo = p_dispositivo;
    update public.miras_comunidad set votos = greatest(0, votos - 1) where id = p_id returning votos into v;
  else
    if (select count(*) from public.votos_mira where ip = public._ip() and public._ip() <> ''
          and t > now() - interval '1 hour') >= 60 then
      return json_build_object('ok', false, 'error', 'limite'); end if;
    insert into public.votos_mira (mira_id, dispositivo, ip) values (p_id, left(p_dispositivo, 100), public._ip());
    update public.miras_comunidad set votos = votos + 1 where id = p_id returning votos into v;
  end if;
  return json_build_object('ok', true, 'votos', v, 'votado', not ya);
end $$;

create or replace function public.listar_miras(p_orden text, p_dispositivo text, p_limite int)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object('ok', true, 'miras', coalesce(json_agg(x), '[]'::json)) from (
    select m.id, m.nombre, m.cfg, m.autor, m.creada, m.votos,
           exists (select 1 from public.votos_mira v where v.mira_id = m.id and v.dispositivo = p_dispositivo) as votado,
           (m.dispositivo = p_dispositivo) as mia
      from public.miras_comunidad m
     where not m.oculta
       and (p_orden <> 'semana' or m.creada > now() - interval '7 days')
     order by case when p_orden = 'nuevas' then extract(epoch from m.creada) else m.votos end desc, m.creada desc
     limit least(greatest(coalesce(p_limite, 60), 1), 200)
  ) x
$$;

create or replace function public.borrar_mi_mira(p_id bigint, p_dispositivo text)
returns json language plpgsql security definer set search_path = public as $$
begin
  delete from public.miras_comunidad where id = p_id and dispositivo = p_dispositivo;
  return json_build_object('ok', found);
end $$;

-- ============================================================================
--  2) INVITACIONES: 7 días de Premium por cada amigo nuevo (una vez por PC y por IP)
-- ============================================================================
create table if not exists public.referidos (
  invitado    uuid primary key references public.cuentas(id) on delete cascade,
  invitador   uuid not null references public.cuentas(id) on delete cascade,
  dispositivo text not null unique,
  ip          text,
  creado      timestamptz not null default now()
);
create unique index if not exists referidos_ip_idx on public.referidos (ip) where ip is not null and ip <> '';
create index if not exists referidos_invitador_idx on public.referidos (invitador);
alter table public.referidos enable row level security;
drop policy if exists "admin ve referidos" on public.referidos;
create policy "admin ve referidos" on public.referidos for select to authenticated using (public.es_admin());
revoke all on public.referidos from anon;
grant select on public.referidos to authenticated;

create or replace function public.usar_invitacion(p_token text, p_codigo text, p_dispositivo text)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare c public.cuentas; inv public.cuentas; base timestamptz; k text; ipx text := public._ip();
begin
  c := public._sesion_cuenta(p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'sesion'); end if;
  if c.creada < now() - interval '3 days' then return json_build_object('ok', false, 'error', 'cuenta_vieja'); end if;
  if exists (select 1 from public.referidos where invitado = c.id) then
    return json_build_object('ok', false, 'error', 'ya_usado'); end if;
  select * into inv from public.cuentas where usuario = lower(trim(coalesce(p_codigo, ''))) and not bloqueada;
  if not found then return json_build_object('ok', false, 'error', 'codigo'); end if;
  if inv.id = c.id then return json_build_object('ok', false, 'error', 'propio'); end if;
  if coalesce(p_dispositivo, '') = '' then return json_build_object('ok', false, 'error', 'datos'); end if;
  -- una sola vez por ordenador y por conexión
  if exists (select 1 from public.referidos where dispositivo = p_dispositivo or (ipx <> '' and ip = ipx)) then
    return json_build_object('ok', false, 'error', 'repetido'); end if;
  -- el ordenador no puede ser del que invita ni de otra cuenta más antigua
  if inv.dispositivo = p_dispositivo
     or exists (select 1 from public.sesiones where cuenta_id = inv.id and dispositivo = p_dispositivo)
     or exists (select 1 from public.cuentas where dispositivo = p_dispositivo and id <> c.id and creada < c.creada) then
    return json_build_object('ok', false, 'error', 'mismo_pc'); end if;
  insert into public.referidos (invitado, invitador, dispositivo, ip) values (c.id, inv.id, left(p_dispositivo, 100), nullif(ipx, ''));
  -- 7 días más para quien invita (se suman a lo que ya tenga)
  select greatest(now(), coalesce(max(usada_en + make_interval(days => duracion_dias)), now())) into base
    from public.claves where cuenta_id = inv.id and not revocada and duracion_dias is not null;
  k := 'ZX-' || upper(substr(encode(extensions.gen_random_bytes(8), 'hex'), 1, 4)) || '-' ||
       upper(substr(encode(extensions.gen_random_bytes(8), 'hex'), 1, 4)) || '-' ||
       upper(substr(encode(extensions.gen_random_bytes(8), 'hex'), 1, 4));
  insert into public.claves (clave, nota, duracion_dias, usada, usada_en, cuenta_id)
    values (k, left('Invitación: @' || c.usuario, 200), 7, true, base, inv.id);
  return json_build_object('ok', true, 'invitador', inv.usuario);
end $$;

create or replace function public.mis_invitaciones(p_token text)
returns json language plpgsql security definer set search_path = public as $$
declare c public.cuentas;
begin
  c := public._sesion_cuenta(p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'sesion'); end if;
  return json_build_object('ok', true, 'codigo', c.usuario,
    'puede_usar', c.creada > now() - interval '3 days' and not exists (select 1 from public.referidos where invitado = c.id),
    'total', (select count(*) from public.referidos where invitador = c.id),
    'amigos', coalesce((select json_agg(json_build_object('usuario', u.usuario, 'fecha', r.creado) order by r.creado desc)
                          from public.referidos r join public.cuentas u on u.id = r.invitado
                         where r.invitador = c.id), '[]'::json));
end $$;

-- ============================================================================
--  3) Permisos
-- ============================================================================
revoke all on function public._ip() from public, anon, authenticated;
revoke all on function public.publicar_mira(text, jsonb, text, text), public.votar_mira(bigint, text),
  public.listar_miras(text, text, int), public.borrar_mi_mira(bigint, text),
  public.usar_invitacion(text, text, text), public.mis_invitaciones(text) from public;
grant execute on function public.publicar_mira(text, jsonb, text, text), public.votar_mira(bigint, text),
  public.listar_miras(text, text, int), public.borrar_mi_mira(bigint, text),
  public.usar_invitacion(text, text, text), public.mis_invitaciones(text) to anon, authenticated;

-- Los vídeos de los clips también se pueden adjuntar a las sugerencias
update storage.buckets set allowed_mime_types = array['image/png', 'image/jpeg', 'image/gif', 'image/webp', 'image/bmp',
  'video/mp4', 'video/webm', 'video/quicktime', 'video/x-matroska'] where id = 'adjuntos';

-- ============================================================================
--  Zx_Crosshair 💎 · AMIGOS (lista de amigos + invitaciones con 7 días de Premium) + versión 4.20.1
--
--  Cómo se usa:  Supabase › SQL Editor › New query › pega este archivo ENTERO › Run.
--  Se puede ejecutar todas las veces que quieras: no borra cuentas, claves ni invitaciones.
--  Necesita las tablas de cuentas y claves (supabase_TODO.sql). Si ya lo ejecutaste, vale.
-- ============================================================================

create or replace function public._ip() returns text
language sql stable set search_path = public as $$
  select coalesce(nullif(current_setting('request.headers', true)::json->>'cf-connecting-ip', ''),
                  nullif(split_part(coalesce(current_setting('request.headers', true)::json->>'x-forwarded-for', ''), ',', 1), ''),
                  '')
$$;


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

-- Permisos de las invitaciones
revoke all on function public._ip() from public, anon, authenticated;
revoke all on function public.usar_invitacion(text, text, text), public.mis_invitaciones(text) from public;
grant execute on function public.usar_invitacion(text, text, text), public.mis_invitaciones(text) to anon, authenticated;

-- ============================================================================
--  LISTA DE AMIGOS: solicitudes, aceptar/rechazar, en línea y perfil (foto, marco y banner)
-- ============================================================================
alter table public.cuentas add column if not exists perfil jsonb not null default '{}'::jsonb;
alter table public.cuentas add column if not exists visto timestamptz;
alter table public.cuentas add column if not exists jugando text;

create table if not exists public.amistades (
  de      uuid not null references public.cuentas(id) on delete cascade,
  para    uuid not null references public.cuentas(id) on delete cascade,
  estado  text not null default 'pendiente' check (estado in ('pendiente', 'aceptada')),
  creada  timestamptz not null default now(),
  primary key (de, para),
  check (de <> para)
);
create index if not exists amistades_para_idx on public.amistades (para);
alter table public.amistades enable row level security;
drop policy if exists "admin ve amistades" on public.amistades;
create policy "admin ve amistades" on public.amistades for select to authenticated using (public.es_admin());
revoke all on public.amistades from anon;
grant select on public.amistades to authenticated;

create or replace function public._es_premium(p_cuenta uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.claves k where k.cuenta_id = p_cuenta and not k.revocada
                  and (k.duracion_dias is null or k.usada_en + make_interval(days => k.duracion_dias) > now()))
$$;

create or replace function public._amigo_json(u public.cuentas) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object('usuario', u.usuario, 'perfil', coalesce(u.perfil, '{}'::jsonb),
                           'online', coalesce(u.visto > now() - interval '3 minutes', false),
                           'visto', u.visto, 'premium', public._es_premium(u.id),
                           'jugando', case when u.visto > now() - interval '3 minutes' then u.jugando end)
$$;

-- guarda lo que ven tus amigos: frase, marco, banner y una foto pequeña (máx. 40 KB)
create or replace function public.perfil_guardar(p_token text, p_perfil jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare c public.cuentas; limpio jsonb;
begin
  c := public._sesion_cuenta(p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'sesion'); end if;
  if p_perfil is null or jsonb_typeof(p_perfil) <> 'object' then return json_build_object('ok', false, 'error', 'datos'); end if;
  limpio := jsonb_build_object(
    'bio',    left(coalesce(p_perfil->>'bio', ''), 80),
    'marco',  left(coalesce(p_perfil->>'marco', ''), 30),
    'banner', left(coalesce(p_perfil->>'banner', ''), 30),
    'avatar', coalesce(p_perfil->>'avatar', ''));
  if octet_length(limpio::text) > 40000 then return json_build_object('ok', false, 'error', 'grande'); end if;
  update public.cuentas set perfil = limpio, visto = now() where id = c.id;
  return json_build_object('ok', true);
end $$;

drop function if exists public.amigos_lista(text);
drop function if exists public.amigos_lista(text, text);
-- p_jugando: el juego que tienes abierto (lo ven tus amigos mientras estás en línea)
create or replace function public.amigos_lista(p_token text, p_jugando text default null)
returns json language plpgsql security definer set search_path = public as $$
declare c public.cuentas;
begin
  c := public._sesion_cuenta(p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'sesion'); end if;
  update public.cuentas set visto = now(), jugando = nullif(left(trim(coalesce(p_jugando, '')), 40), '')
   where id = c.id;
  return json_build_object('ok', true, 'yo', c.usuario,
    'amigos', coalesce((select json_agg(public._amigo_json(u) order by (u.visto > now() - interval '3 minutes') desc nulls last,
                                               (u.jugando is not null) desc, u.usuario)
        from public.amistades a join public.cuentas u on u.id = case when a.de = c.id then a.para else a.de end
       where a.estado = 'aceptada' and (a.de = c.id or a.para = c.id) and not u.bloqueada), '[]'::json),
    'recibidas', coalesce((select json_agg(public._amigo_json(u) order by a.creada desc)
        from public.amistades a join public.cuentas u on u.id = a.de
       where a.para = c.id and a.estado = 'pendiente' and not u.bloqueada), '[]'::json),
    'enviadas', coalesce((select json_agg(json_build_object('usuario', u.usuario) order by a.creada desc)
        from public.amistades a join public.cuentas u on u.id = a.para
       where a.de = c.id and a.estado = 'pendiente'), '[]'::json));
end $$;

create or replace function public.amigo_pedir(p_token text, p_usuario text)
returns json language plpgsql security definer set search_path = public as $$
declare c public.cuentas; o public.cuentas; r public.amistades;
begin
  c := public._sesion_cuenta(p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'sesion'); end if;
  select * into o from public.cuentas where usuario = lower(trim(coalesce(p_usuario, ''))) and not bloqueada;
  if not found then return json_build_object('ok', false, 'error', 'no_existe'); end if;
  if o.id = c.id then return json_build_object('ok', false, 'error', 'propio'); end if;
  select * into r from public.amistades where (de = c.id and para = o.id) or (de = o.id and para = c.id) limit 1;
  if found then
    if r.estado = 'aceptada' then return json_build_object('ok', false, 'error', 'ya_amigos'); end if;
    if r.de = c.id then return json_build_object('ok', false, 'error', 'ya_enviada'); end if;
    update public.amistades set estado = 'aceptada' where de = o.id and para = c.id;   -- te la había pedido: aceptada
    return json_build_object('ok', true, 'estado', 'aceptada', 'usuario', o.usuario);
  end if;
  if (select count(*) from public.amistades where de = c.id and creada > now() - interval '1 day') >= 30 then
    return json_build_object('ok', false, 'error', 'demasiadas'); end if;
  if (select count(*) from public.amistades where (de = c.id or para = c.id) and estado = 'aceptada') >= 300 then
    return json_build_object('ok', false, 'error', 'limite'); end if;
  insert into public.amistades (de, para) values (c.id, o.id);
  return json_build_object('ok', true, 'estado', 'pendiente', 'usuario', o.usuario);
end $$;

create or replace function public.amigo_responder(p_token text, p_usuario text, p_aceptar boolean)
returns json language plpgsql security definer set search_path = public as $$
declare c public.cuentas; o public.cuentas;
begin
  c := public._sesion_cuenta(p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'sesion'); end if;
  select * into o from public.cuentas where usuario = lower(trim(coalesce(p_usuario, '')));
  if not found then return json_build_object('ok', false, 'error', 'no_existe'); end if;
  if p_aceptar then
    update public.amistades set estado = 'aceptada' where de = o.id and para = c.id and estado = 'pendiente';
  else
    delete from public.amistades where de = o.id and para = c.id and estado = 'pendiente';
  end if;
  if not found then return json_build_object('ok', false, 'error', 'no_hay'); end if;
  return json_build_object('ok', true);
end $$;

create or replace function public.amigo_quitar(p_token text, p_usuario text)
returns json language plpgsql security definer set search_path = public as $$
declare c public.cuentas; o public.cuentas;
begin
  c := public._sesion_cuenta(p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'sesion'); end if;
  select * into o from public.cuentas where usuario = lower(trim(coalesce(p_usuario, '')));
  if not found then return json_build_object('ok', false, 'error', 'no_existe'); end if;
  delete from public.amistades where (de = c.id and para = o.id) or (de = o.id and para = c.id);
  return json_build_object('ok', true);
end $$;

revoke all on function public._es_premium(uuid), public._amigo_json(public.cuentas) from public, anon, authenticated;
revoke all on function public.perfil_guardar(text, jsonb), public.amigos_lista(text, text), public.amigo_pedir(text, text),
  public.amigo_responder(text, text, boolean), public.amigo_quitar(text, text) from public;
grant execute on function public.perfil_guardar(text, jsonb), public.amigos_lista(text, text), public.amigo_pedir(text, text),
  public.amigo_responder(text, text, boolean), public.amigo_quitar(text, text) to anon, authenticated;

-- ============================================================================
--  Versión nueva en el panel (la app la lee para avisar de la actualización)
-- ============================================================================
insert into public.app_config (id) values (1) on conflict (id) do nothing;
update public.app_config set
  ultima_version = '4.20.1',
  version_minima = '4.20.1',
  descarga       = 'https://rurumermar-ops.github.io/Zx-crosshair/descargas/Zx_Crosshair_Instalador.zip?v=4.20.1',
  novedades      = '["Nuevo: apartado de Amigos con solicitudes, quién está en línea y sus marcos y banners animados",
                     "Marcos y banners mucho más espectaculares",
                     "4 marcos y 5 banners en la tienda",
                     "El dragón del banner quema el castillo con su aliento"]'::jsonb
where id = 1;

-- Comprobación: debe salir 4.20.1 y 7 funciones
select (select ultima_version from public.app_config where id = 1) as version,
       (select count(*) from pg_proc where proname in ('usar_invitacion', 'mis_invitaciones', 'perfil_guardar', 'amigos_lista',
         'amigo_pedir', 'amigo_responder', 'amigo_quitar')) as funciones_amigos;

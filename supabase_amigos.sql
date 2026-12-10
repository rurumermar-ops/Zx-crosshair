-- ============================================================================
--  Zx_Crosshair 💎 · AMIGOS (invitaciones: 7 días de Premium por cada amigo) + versión 4.13.0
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

-- Permisos: la app (clave pública) solo puede llamar a estas dos funciones
revoke all on function public._ip() from public, anon, authenticated;
revoke all on function public.usar_invitacion(text, text, text), public.mis_invitaciones(text) from public;
grant execute on function public.usar_invitacion(text, text, text), public.mis_invitaciones(text) to anon, authenticated;

-- ============================================================================
--  Versión nueva en el panel (la app la lee para avisar de la actualización)
-- ============================================================================
insert into public.app_config (id) values (1) on conflict (id) do nothing;
update public.app_config set
  ultima_version = '4.13.0',
  version_minima = '4.13.0',
  descarga       = 'https://rurumermar-ops.github.io/Zx-crosshair/descargas/Zx_Crosshair_Instalador.zip?v=4.13.0',
  novedades      = '["Arreglado: la app ya no se queda sin abrir cuando hay una actualización",
                     "Arreglado: el instalador ya no se queda colgado",
                     "Tus ajustes se guardan de forma segura",
                     "Nuevo: marcos y banners animados en Mi perfil"]'::jsonb
where id = 1;

-- Comprobación: debe salir 4.13.0 y las dos funciones
select (select ultima_version from public.app_config where id = 1) as version,
       (select count(*) from pg_proc where proname in ('usar_invitacion', 'mis_invitaciones')) as funciones_amigos;

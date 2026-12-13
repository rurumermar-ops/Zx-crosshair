-- ============================================================================
--  Zx_Crosshair 4.30.0 — INVITACIONES QUE FUNCIONAN
--
--  Ejecútalo entero en Supabase → SQL Editor → New query → Run (se puede repetir).
--
--  · Los DOS ganan 7 días de Premium: quien invita y quien mete el código.
--  · Antes solo se podía usar un código una vez por conexión a internet PARA SIEMPRE, y como muchas
--    compañías comparten la misma IP entre miles de clientes, casi nadie podía. Ahora la misma
--    conexión solo se bloquea 24 horas. El mismo ordenador sigue sin poder usar dos códigos.
--  · Se puede meter el código durante los 7 primeros días de la cuenta (antes 3).
-- ============================================================================
drop index if exists public.referidos_ip_idx;
create index if not exists referidos_ip_fecha_idx on public.referidos (ip, creado);

-- Suma días de Premium a una cuenta (detrás de lo que ya tenga).
create or replace function public._dar_premium(p_cuenta uuid, p_dias int, p_nota text) returns timestamptz
language plpgsql security definer set search_path = public, extensions as $$
declare base timestamptz; k text;
begin
  select greatest(now(), coalesce(max(usada_en + make_interval(days => duracion_dias)), now())) into base
    from public.claves where cuenta_id = p_cuenta and not revocada and duracion_dias is not null;
  k := 'ZX-' || upper(substr(encode(extensions.gen_random_bytes(8), 'hex'), 1, 4)) || '-' ||
       upper(substr(encode(extensions.gen_random_bytes(8), 'hex'), 1, 4)) || '-' ||
       upper(substr(encode(extensions.gen_random_bytes(8), 'hex'), 1, 4));
  insert into public.claves (clave, nota, duracion_dias, usada, usada_en, cuenta_id)
    values (k, left(p_nota, 200), p_dias, true, base, p_cuenta);
  return base + make_interval(days => p_dias);
end $$;
revoke all on function public._dar_premium(uuid, int, text) from public, anon, authenticated;

create or replace function public.usar_invitacion(p_token text, p_codigo text, p_dispositivo text)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare c public.cuentas; inv public.cuentas; ipx text := public._ip(); hasta timestamptz;
begin
  c := public._sesion_cuenta(p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'sesion'); end if;
  if c.creada < now() - interval '7 days' then return json_build_object('ok', false, 'error', 'cuenta_vieja'); end if;
  if exists (select 1 from public.referidos where invitado = c.id) then
    return json_build_object('ok', false, 'error', 'ya_usado'); end if;
  select * into inv from public.cuentas
   where usuario = lower(regexp_replace(trim(coalesce(p_codigo, '')), '^@', '')) and not bloqueada;
  if not found then return json_build_object('ok', false, 'error', 'codigo'); end if;
  if inv.id = c.id then return json_build_object('ok', false, 'error', 'propio'); end if;
  if coalesce(p_dispositivo, '') = '' then return json_build_object('ok', false, 'error', 'datos'); end if;
  -- el mismo ordenador solo una vez; la misma conexión, como mucho una vez cada 24 h
  if exists (select 1 from public.referidos where dispositivo = p_dispositivo)
     or (ipx <> '' and exists (select 1 from public.referidos where ip = ipx and creado > now() - interval '24 hours')) then
    return json_build_object('ok', false, 'error', 'repetido'); end if;
  -- el ordenador no puede ser del que invita
  if inv.dispositivo = p_dispositivo
     or exists (select 1 from public.sesiones where cuenta_id = inv.id and dispositivo = p_dispositivo) then
    return json_build_object('ok', false, 'error', 'mismo_pc'); end if;
  insert into public.referidos (invitado, invitador, dispositivo, ip) values (c.id, inv.id, left(p_dispositivo, 100), nullif(ipx, ''));
  perform public._dar_premium(inv.id, 7, 'Invitación: invitó a @' || c.usuario);
  hasta := public._dar_premium(c.id, 7, 'Invitación: código de @' || inv.usuario);
  return json_build_object('ok', true, 'invitador', inv.usuario, 'dias', 7, 'hasta', hasta,
                           'cuenta', public._cuenta_json(c));
end $$;

create or replace function public.mis_invitaciones(p_token text)
returns json language plpgsql security definer set search_path = public as $$
declare c public.cuentas;
begin
  c := public._sesion_cuenta(p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'sesion'); end if;
  return json_build_object('ok', true, 'codigo', c.usuario,
    'puede_usar', c.creada > now() - interval '7 days' and not exists (select 1 from public.referidos where invitado = c.id),
    'invitado_por', (select u.usuario from public.referidos r join public.cuentas u on u.id = r.invitador where r.invitado = c.id),
    'total', (select count(*) from public.referidos where invitador = c.id),
    'amigos', coalesce((select json_agg(json_build_object('usuario', u.usuario, 'fecha', r.creado) order by r.creado desc)
                          from public.referidos r join public.cuentas u on u.id = r.invitado
                         where r.invitador = c.id), '[]'::json));
end $$;

revoke all on function public.usar_invitacion(text, text, text), public.mis_invitaciones(text) from public;
grant execute on function public.usar_invitacion(text, text, text), public.mis_invitaciones(text) to anon, authenticated;

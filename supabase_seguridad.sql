-- ============================================================================
--  Zx_Crosshair · ESCUDO ANTI-BOTS Y ANTI-ATAQUES
--  Pega este archivo entero en Supabase › SQL Editor › New query › Run.
--  Se puede ejecutar las veces que quieras.
--
--  Qué hace:
--   1) Límite de peticiones por IP en todas las funciones sensibles
--      (iniciar sesión, registrarse, canjear claves, códigos de correo, invitaciones,
--       reportes, publicar en la comunidad, votar, amigos…). Si una IP se pasa,
--       el servidor responde «demasiadas peticiones» (HTTP 429) y no hace nada.
--   2) Lista negra: las IP bloqueadas no pueden ni leer.
--   3) Tope global de archivos subidos por hora (adjuntos y comunidad), por si alguien
--      intenta llenar el almacenamiento.
--   4) Lista negra manual: public.zx_bloquear('1.2.3.4', 24, 'motivo').
--  Los admins con sesión iniciada en el panel no tienen límites.
-- ============================================================================

-- ---------------------------------------------------------------- tablas
create table if not exists public.zx_limites (
  ip      text        not null,
  grupo   text        not null,
  ventana timestamptz not null,
  n       int         not null default 0,
  primary key (ip, grupo, ventana)
);
create table if not exists public.zx_bloqueos (
  ip     text primary key,
  hasta  timestamptz not null,
  motivo text,
  creado timestamptz not null default now()
);
alter table public.zx_limites  enable row level security;
alter table public.zx_bloqueos enable row level security;
revoke all on public.zx_limites, public.zx_bloqueos from anon, authenticated;

-- las tablas que faltaban por cerrar del todo (solo se usan con sus reglas/funciones)
revoke all on public.admins from anon;
revoke all on public.copias from anon, authenticated;
revoke select, update, delete on public.reportes from anon;

-- ---------------------------------------------------------------- reglas
--  grupo, máximo de peticiones, ventana en segundos
create or replace function public._zx_regla(p_ruta text, p_metodo text,
  out grupo text, out maximo int, out ventana int)
language sql immutable as $$
  select g, m, v from (values
    ('/rpc/iniciar_sesion',        'login',    20,  900),
    ('/rpc/registrar',             'registro',  5, 3600),
    ('/rpc/canjear_clave',         'claves',   15, 3600),
    ('/rpc/canjear_clave_cuenta',  'claves',   15, 3600),
    ('/rpc/estado_clave',          'claves',   40, 3600),
    ('/rpc/verificar_email',       'email',    20, 3600),
    ('/rpc/reenviar_codigo',       'correo',    6, 3600),
    ('/rpc/pedir_reset',           'correo',    6, 3600),
    ('/rpc/restablecer_pass',      'email',    20, 3600),
    ('/rpc/cambiar_pass',          'email',    20, 3600),
    ('/rpc/usar_invitacion',       'invita',   10, 3600),
    ('/rpc/publicar_mira',         'publicar', 15, 3600),
    ('/rpc/publicar_comunidad',    'publicar', 15, 3600),
    ('/rpc/votar_mira',            'votar',   150, 3600),
    ('/rpc/amigo_pedir',           'amigos',   60,  600),
    ('/rpc/amigo_responder',       'amigos',   60,  600),
    ('/rpc/amigo_quitar',          'amigos',   60,  600),
    ('/rpc/guardar_copia',         'copias',   60,  600),
    ('/rpc/guardar_datos',         'copias',   60,  600),
    ('/rpc/perfil_guardar',        'copias',   60,  600),
    ('/reportes',                  'reportes', 10, 3600)
  ) r(ruta, g, m, v)
  where r.ruta = p_ruta
  union all
  -- el juego de Roblox comparte IP entre muchos servidores: límite muy alto y aparte
  select 'roblox', 3000, 300 where p_ruta like '/rpc/roblox%'
  limit 1
$$;

-- ---------------------------------------------------------------- contador
create or replace function public._zx_contar(p_ip text, p_grupo text, p_max int, p_seg int)
returns int language plpgsql security definer set search_path = public as $$
declare v timestamptz := to_timestamp(floor(extract(epoch from now()) / p_seg) * p_seg); c int;
begin
  insert into public.zx_limites (ip, grupo, ventana, n) values (p_ip, p_grupo, v, 1)
  on conflict (ip, grupo, ventana) do update set n = public.zx_limites.n + 1
  returning n into c;
  return c;
end $$;

-- ---------------------------------------------------------------- filtro de cada petición
create or replace function public._zx_filtro() returns void
language plpgsql security definer set search_path = public as $$
declare
  ipx    text := public._ip();
  ruta   text := coalesce(current_setting('request.path', true), '');
  metodo text := upper(coalesce(current_setting('request.method', true), ''));
  r record; c int; g int;
begin
  if ipx = '' then return; end if;
  if exists (select 1 from public.zx_bloqueos b where b.ip = ipx and b.hasta > now()) then
    raise sqlstate 'PT429' using message = 'demasiadas_peticiones', hint = 'bloqueado';
  end if;
  -- las lecturas van en modo solo lectura: no se cuentan (solo se mira la lista negra)
  if current_setting('transaction_read_only', true) = 'on' then return; end if;
  if metodo in ('GET', 'HEAD', 'OPTIONS') then return; end if;
  -- admins del panel: sin límites
  begin
    if public.es_admin() then return; end if;
  exception when others then null;
  end;

  select * into r from public._zx_regla(ruta, metodo);
  if r.grupo is not null then
    c := public._zx_contar(ipx, r.grupo, r.maximo, r.ventana);
    if c > r.maximo then
      raise sqlstate 'PT429' using message = 'demasiadas_peticiones', hint = r.grupo;
    end if;
  end if;
  -- tope general para cualquier escritura (frena bots que martillean todo)
  if r.grupo is distinct from 'roblox' then
    g := public._zx_contar(ipx, 'global', 600, 300);
    if g > 600 then
      raise sqlstate 'PT429' using message = 'demasiadas_peticiones', hint = 'global';
    end if;
  end if;
  -- limpieza de vez en cuando
  if random() < 0.01 then
    delete from public.zx_limites where ventana < now() - interval '1 day';
    delete from public.zx_bloqueos where hasta < now() - interval '7 days';
  end if;
end $$;

-- envoltorio a prueba de fallos: si algo del filtro fallara, la web y la app siguen funcionando
create or replace function public.zx_pre_request() returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public._zx_filtro();
exception
  when sqlstate 'PT429' then raise;
  when others then null;
end $$;

revoke all on function public._zx_contar(text, text, int, int) from public, anon, authenticated;
revoke all on function public._zx_filtro() from public, anon, authenticated;
grant execute on function public.zx_pre_request() to anon, authenticated;

-- activar el filtro en la API de Supabase
alter role authenticator set pgrst.db_pre_request = 'public.zx_pre_request';
notify pgrst, 'reload config';

-- ---------------------------------------------------------------- lista negra manual (solo admins)
create or replace function public.zx_bloquear(p_ip text, p_horas int default 24, p_motivo text default 'manual')
returns json language plpgsql security definer set search_path = public as $$
begin
  if not (public.es_admin() or session_user <> 'authenticator') then return json_build_object('ok', false, 'error', 'no_admin'); end if;
  insert into public.zx_bloqueos (ip, hasta, motivo) values (p_ip, now() + make_interval(hours => greatest(1, p_horas)), left(p_motivo, 200))
  on conflict (ip) do update set hasta = excluded.hasta, motivo = excluded.motivo;
  return json_build_object('ok', true);
end $$;
create or replace function public.zx_desbloquear(p_ip text)
returns json language plpgsql security definer set search_path = public as $$
begin
  if not (public.es_admin() or session_user <> 'authenticator') then return json_build_object('ok', false, 'error', 'no_admin'); end if;
  delete from public.zx_bloqueos where ip = p_ip;
  return json_build_object('ok', true);
end $$;
create or replace function public.zx_bloqueados()
returns setof public.zx_bloqueos language sql security definer set search_path = public as $$
  select * from public.zx_bloqueos where (public.es_admin() or session_user <> 'authenticator') and hasta > now() order by creado desc
$$;
revoke all on function public.zx_bloquear(text, int, text), public.zx_desbloquear(text), public.zx_bloqueados() from public, anon;
grant execute on function public.zx_bloquear(text, int, text), public.zx_desbloquear(text), public.zx_bloqueados() to authenticated;

-- ---------------------------------------------------------------- subidas de archivos
-- tope global por hora en cada carpeta (además del tamaño y tipo que ya tenían)
drop policy if exists "zx subir adjuntos" on storage.objects;
create policy "zx subir adjuntos" on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'adjuntos'
              and (select count(*) from storage.objects o
                   where o.bucket_id = 'adjuntos' and o.created_at > now() - interval '1 hour') < 200);
drop policy if exists "zx subir comunidad" on storage.objects;
create policy "zx subir comunidad" on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'comunidad'
              and (select count(*) from storage.objects o
                   where o.bucket_id = 'comunidad' and o.created_at > now() - interval '1 hour') < 150);

-- ---------------------------------------------------------------- reportes: nada de enlaces basura en masa
create or replace function public._zx_reporte_check() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from regexp_matches(coalesce(new.descripcion, ''), 'https?://', 'g')) > 5 then
    raise exception 'spam';
  end if;
  if (select count(*) from public.reportes where creado > now() - interval '1 hour') > 300 then
    raise exception 'demasiados_reportes';
  end if;
  -- los adjuntos solo pueden apuntar a archivos subidos por el formulario (id/1.png …)
  if exists (select 1 from jsonb_array_elements(coalesce(new.adjuntos, '[]'::jsonb)) a
             where jsonb_typeof(a) <> 'object'
                or coalesce(a->>'path', '') !~ '^[0-9a-f-]{36}/[0-9]{1,2}\.[a-z0-9]{1,5}$'
                or char_length(coalesce(a->>'nombre', '')) > 120
                or coalesce(a->>'tipo', '') !~ '^(image|video)/[a-z0-9.+-]{1,40}$') then
    raise exception 'adjuntos_no_validos';
  end if;
  new.estado := 'nuevo'; new.nota_admin := null;      -- nadie puede marcar su propio reporte
  return new;
end $$;
drop trigger if exists zx_reporte_check on public.reportes;
create trigger zx_reporte_check before insert on public.reportes
  for each row execute function public._zx_reporte_check();

-- ---------------------------------------------------------------- vigilar actividad sospechosa (solo admins)
--  select * from public.zx_actividad();   → IPs con más peticiones en la última hora
create or replace function public.zx_actividad()
returns table (ip text, grupo text, peticiones bigint, ultima timestamptz)
language sql security definer set search_path = public as $$
  select l.ip, l.grupo, sum(l.n)::bigint, max(l.ventana)
  from public.zx_limites l
  where (public.es_admin() or session_user <> 'authenticator')   -- admin del panel o tú desde el SQL Editor
    and l.ventana > now() - interval '1 hour'
  group by l.ip, l.grupo
  order by 3 desc
  limit 50
$$;
revoke all on function public.zx_actividad() from public, anon;
grant execute on function public.zx_actividad() to authenticated;

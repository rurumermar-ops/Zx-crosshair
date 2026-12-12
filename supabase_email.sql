-- ============================================================================
--  Zx_Crosshair 4.21.0 — VERIFICAR EL EMAIL CON UN CÓDIGO (y recuperar la contraseña)
--
--  Ejecútalo entero en Supabase → SQL Editor → New query → Run.
--  Necesita que antes se haya ejecutado supabase_TODO.sql (usa sus tablas de cuentas).
--  Se puede ejecutar varias veces: no borra cuentas, sesiones ni claves.
--
--  Mientras no configures el envío de correos (paso de abajo, configurar_email), todo sigue
--  funcionando como antes. En cuanto lo configures:
--    · las cuentas nuevas reciben un código de 6 cifras y no entran hasta escribirlo;
--    · las cuentas antiguas sin verificar lo reciben la próxima vez que entren (si su email era
--      falso, desde la app lo pueden cambiar escribiendo su contraseña);
--    · «¿Olvidaste la contraseña?» manda un código para poner una nueva.
-- ============================================================================
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create extension if not exists pg_net with schema extensions;   -- para llamar a la API de correo

alter table public.cuentas add column if not exists verificada boolean not null default false;
alter table public.cuentas add column if not exists verificada_en timestamptz;

create table if not exists public.codigos_email (
  id          bigserial primary key,
  cuenta_id   uuid not null references public.cuentas(id) on delete cascade,
  tipo        text not null check (tipo in ('verificar', 'reset')),
  email       text not null,
  codigo_hash text not null,
  creado      timestamptz not null default now(),
  caduca      timestamptz not null,
  intentos    int not null default 0,
  usado       boolean not null default false
);
create index if not exists codigos_email_idx on public.codigos_email (cuenta_id, tipo, creado desc);
create index if not exists codigos_email_dia_idx on public.codigos_email (creado);

create table if not exists public.email_config (
  id         int primary key default 1 check (id = 1),
  remitente  text not null,
  nombre     text not null default 'Zx_Crosshair',
  limite_dia int  not null default 280            -- el plan gratis de Brevo deja 300 al día
);

alter table public.codigos_email enable row level security;
alter table public.email_config  enable row level security;
revoke all on public.codigos_email, public.email_config from anon, authenticated;

-- ---------------------------------------------------------------- ayudantes internos
create or replace function public._email_activo() returns boolean
language plpgsql stable security definer set search_path = public as $$
begin
  return exists (select 1 from public.email_config where id = 1)
     and exists (select 1 from vault.decrypted_secrets where name = 'zx_brevo_key' and coalesce(decrypted_secret, '') <> '');
exception when others then
  return false;
end $$;

create or replace function public._ocultar_email(e text) returns text
language sql immutable as $$
  select case when position('@' in coalesce(e, '')) < 2 then '***'
              else left(e, least(2, position('@' in e) - 1)) || '***' || substr(e, position('@' in e)) end;
$$;

create or replace function public._enviar_email(p_para text, p_asunto text, p_html text, p_texto text)
returns boolean language plpgsql security definer set search_path = public, extensions as $$
declare cfg public.email_config; k text;
begin
  select * into cfg from public.email_config where id = 1;
  select decrypted_secret into k from vault.decrypted_secrets where name = 'zx_brevo_key' limit 1;
  if cfg.id is null or coalesce(k, '') = '' then return false; end if;
  perform net.http_post(
    url := 'https://api.brevo.com/v3/smtp/email',
    body := jsonb_build_object(
      'sender', jsonb_build_object('name', cfg.nombre, 'email', cfg.remitente),
      'to', jsonb_build_array(jsonb_build_object('email', p_para)),
      'subject', p_asunto, 'htmlContent', p_html, 'textContent', p_texto),
    headers := jsonb_build_object('api-key', k, 'Content-Type', 'application/json', 'Accept', 'application/json'),
    timeout_milliseconds := 10000);
  return true;
end $$;

-- Crea un código nuevo y lo manda. Devuelve json: ok / espera (segundos) / error.
create or replace function public._mandar_codigo(c public.cuentas, p_tipo text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare ult timestamptz; cod text; asunto text; titulo text; frase text; html text; cfg public.email_config;
begin
  select * into cfg from public.email_config where id = 1;
  select max(creado) into ult from public.codigos_email where cuenta_id = c.id and tipo = p_tipo and email = c.email and not usado;
  if ult is not null and ult > now() - interval '60 seconds' then
    return json_build_object('ok', true, 'enviado', false,
                             'espera', ceil(extract(epoch from (ult + interval '60 seconds' - now())))::int,
                             'email', public._ocultar_email(c.email));
  end if;
  if (select count(*) from public.codigos_email where cuenta_id = c.id and creado > now() - interval '1 hour') >= 6 then
    return json_build_object('ok', false, 'error', 'demasiados_codigos'); end if;
  if (select count(*) from public.codigos_email where creado > now() - interval '1 day') >= coalesce(cfg.limite_dia, 280) then
    return json_build_object('ok', false, 'error', 'limite_correos'); end if;

  cod := lpad(((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint) % 1000000)::text, 6, '0');
  update public.codigos_email set usado = true where cuenta_id = c.id and tipo = p_tipo and not usado;
  insert into public.codigos_email (cuenta_id, tipo, email, codigo_hash, caduca)
    values (c.id, p_tipo, c.email, extensions.crypt(cod, extensions.gen_salt('bf', 6)), now() + interval '15 minutes');
  delete from public.codigos_email where creado < now() - interval '7 days';

  if p_tipo = 'reset' then
    asunto := cod || ' es tu código para cambiar la contraseña';
    titulo := 'Cambiar la contraseña';
    frase  := 'Has pedido poner una contraseña nueva en tu cuenta <b>' || c.usuario || '</b>. Escribe este código en la app:';
  else
    asunto := cod || ' es tu código de Zx_Crosshair';
    titulo := 'Confirma tu email';
    frase  := 'Hola <b>' || c.usuario || '</b>, escribe este código en la app para activar tu cuenta:';
  end if;
  html := '<div style="background:#0b0614;padding:32px 12px;font-family:Segoe UI,Arial,sans-serif">'
       || '<div style="max-width:440px;margin:0 auto;background:#151024;border:1px solid #2a2140;border-radius:16px;padding:28px">'
       || '<div style="font-size:13px;color:#a78bfa;font-weight:700;letter-spacing:1px">ZX_CROSSHAIR</div>'
       || '<h1 style="color:#ffffff;font-size:22px;margin:10px 0 14px">' || titulo || '</h1>'
       || '<p style="color:#c4bdd6;font-size:15px;line-height:1.5;margin:0 0 20px">' || frase || '</p>'
       || '<div style="background:#0b0614;border-radius:12px;padding:18px;text-align:center;font-size:34px;'
       || 'font-weight:800;letter-spacing:10px;color:#ffffff;font-family:Consolas,monospace">' || cod || '</div>'
       || '<p style="color:#8b83a3;font-size:13px;line-height:1.5;margin:20px 0 0">Caduca en 15 minutos. '
       || 'Si no has sido tú, ignora este correo: nadie puede entrar sin el código.</p>'
       || '</div></div>';
  if not public._enviar_email(c.email, asunto, html,
        titulo || E'\n\nTu código: ' || cod || E'\n\nCaduca en 15 minutos. Si no has sido tú, ignora este correo.') then
    return json_build_object('ok', false, 'error', 'email_no_config');
  end if;
  return json_build_object('ok', true, 'enviado', true, 'espera', 60, 'email', public._ocultar_email(c.email));
end $$;

-- Comprueba el código. Más de 10 fallos en 24 h por cuenta → bloqueado un día (contra fuerza bruta).
create or replace function public._comprobar_codigo(c public.cuentas, p_tipo text, p_codigo text) returns text
language plpgsql security definer set search_path = public, extensions as $$
declare k public.codigos_email; v_quien text := 'cod:' || c.id::text;
begin
  if (select count(*) from public.intentos where quien = v_quien and t > now() - interval '1 day') >= 10 then
    return 'codigo_bloqueado'; end if;
  select * into k from public.codigos_email
   where cuenta_id = c.id and tipo = p_tipo and not usado order by creado desc limit 1;
  if not found then return 'codigo_no_hay'; end if;
  if k.caduca < now() then return 'codigo_caducado'; end if;
  if k.intentos >= 5 then return 'codigo_agotado'; end if;
  if k.email <> c.email or k.codigo_hash <> extensions.crypt(regexp_replace(coalesce(p_codigo, ''), '\D', '', 'g'), k.codigo_hash) then
    update public.codigos_email set intentos = intentos + 1 where id = k.id;
    insert into public.intentos (quien) values (v_quien);
    return 'codigo_mal';
  end if;
  update public.codigos_email set usado = true where id = k.id;
  return 'ok';
end $$;

-- La cuenta por usuario/email + (contraseña o token de sesión de esa cuenta)
create or replace function public._cuenta_auth(p_login text, p_pass text, p_token text) returns public.cuentas
language plpgsql security definer set search_path = public, extensions as $$
declare c public.cuentas; s public.cuentas; l text := lower(trim(coalesce(p_login, '')));
begin
  if coalesce(p_token, '') <> '' then
    s := public._sesion_cuenta(p_token);
    if s.id is not null and (l = '' or s.usuario = l or s.email = l) then return s; end if;
  end if;
  if l = '' or coalesce(p_pass, '') = '' then return null; end if;
  if (select count(*) from public.intentos where quien = l and t > now() - interval '15 minutes') >= 8 then return null; end if;
  select * into c from public.cuentas where usuario = l or email = l limit 1;
  if not found or c.pass_hash <> extensions.crypt(p_pass, c.pass_hash) then
    insert into public.intentos (quien) values (l);
    return null;
  end if;
  return c;
end $$;

-- ---------------------------------------------------------------- para la app
-- Crear cuenta: si el correo está configurado, la cuenta nace sin verificar y se manda el código.
create or replace function public.registrar(p_usuario text, p_email text, p_pass text, p_dispositivo text,
                                            p_version text, p_recordar boolean)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare u text := lower(trim(p_usuario)); e text := lower(trim(p_email)); c public.cuentas; r json;
begin
  if u !~ '^[a-z0-9_.]{3,20}$' then return json_build_object('ok', false, 'error', 'usuario_formato'); end if;
  if e !~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}$' or char_length(e) > 120 then
    return json_build_object('ok', false, 'error', 'email_formato'); end if;
  if char_length(coalesce(p_pass, '')) < 6 or char_length(p_pass) > 72 then
    return json_build_object('ok', false, 'error', 'pass_corta'); end if;
  if exists (select 1 from public.cuentas where usuario = u) then
    return json_build_object('ok', false, 'error', 'usuario_existe'); end if;
  if exists (select 1 from public.cuentas where email = e) then
    return json_build_object('ok', false, 'error', 'email_existe'); end if;
  if (select count(*) from public.cuentas where dispositivo = p_dispositivo and creada > now() - interval '1 day') >= 5 then
    return json_build_object('ok', false, 'error', 'demasiadas'); end if;
  insert into public.cuentas (usuario, email, pass_hash, ultimo_acceso, version_app, dispositivo, verificada)
    values (u, e, extensions.crypt(p_pass, extensions.gen_salt('bf', 10)), now(), left(p_version, 20),
            left(p_dispositivo, 100), not public._email_activo())
    returning * into c;
  if not c.verificada then
    r := public._mandar_codigo(c, 'verificar');
    return json_build_object('ok', false, 'error', 'verificar', 'usuario', c.usuario,
                             'email', public._ocultar_email(c.email), 'envio', r);
  end if;
  return json_build_object('ok', true, 'token', public._nueva_sesion(c.id, coalesce(p_recordar, false), p_dispositivo),
                           'cuenta', public._cuenta_json(c));
end $$;

create or replace function public.iniciar_sesion(p_login text, p_pass text, p_dispositivo text, p_version text,
                                                 p_recordar boolean)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare l text := lower(trim(p_login)); c public.cuentas; r json;
begin
  if (select count(*) from public.intentos where quien = l and t > now() - interval '15 minutes') >= 8 then
    return json_build_object('ok', false, 'error', 'bloqueado_temp'); end if;
  select * into c from public.cuentas where usuario = l or email = l limit 1;
  if not found or c.pass_hash <> extensions.crypt(coalesce(p_pass, ''), c.pass_hash) then
    insert into public.intentos (quien) values (l);
    delete from public.intentos where t < now() - interval '1 day';
    return json_build_object('ok', false, 'error', 'credenciales');
  end if;
  if c.bloqueada then return json_build_object('ok', false, 'error', 'cuenta_bloqueada'); end if;
  if not c.verificada and public._email_activo() then
    r := public._mandar_codigo(c, 'verificar');
    return json_build_object('ok', false, 'error', 'verificar', 'usuario', c.usuario,
                             'email', public._ocultar_email(c.email), 'envio', r);
  end if;
  update public.cuentas set ultimo_acceso = now(), version_app = left(p_version, 20), dispositivo = left(p_dispositivo, 100)
    where id = c.id returning * into c;
  return json_build_object('ok', true, 'token', public._nueva_sesion(c.id, coalesce(p_recordar, false), p_dispositivo),
                           'cuenta', public._cuenta_json(c));
end $$;

create or replace function public.sesion(p_token text, p_version text, p_dispositivo text)
returns json language plpgsql security definer set search_path = public as $$
declare c public.cuentas; cfg public.app_config;
begin
  c := public._sesion_cuenta(p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'sesion'); end if;
  if c.bloqueada then return json_build_object('ok', false, 'error', 'cuenta_bloqueada'); end if;
  if not c.verificada and public._email_activo() then
    return json_build_object('ok', false, 'error', 'verificar', 'usuario', c.usuario,
                             'email', public._ocultar_email(c.email));
  end if;
  update public.cuentas set ultimo_acceso = now(), version_app = left(p_version, 20), dispositivo = left(p_dispositivo, 100)
    where id = c.id returning * into c;
  select * into cfg from public.app_config where id = 1;
  return json_build_object('ok', true, 'cuenta', public._cuenta_json(c),
                           'ultima_version', cfg.ultima_version, 'version_minima', cfg.version_minima);
end $$;

-- Volver a mandar el código (y, si la cuenta aún no está verificada, cambiar el email antes).
create or replace function public.reenviar_codigo(p_login text, p_pass text, p_token text, p_email_nuevo text)
returns json language plpgsql security definer set search_path = public as $$
declare c public.cuentas; e text := lower(trim(coalesce(p_email_nuevo, '')));
begin
  c := public._cuenta_auth(p_login, p_pass, p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'credenciales'); end if;
  if c.verificada then return json_build_object('ok', false, 'error', 'ya_verificada'); end if;
  if e <> '' and e <> c.email then
    if e !~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}$' or char_length(e) > 120 then
      return json_build_object('ok', false, 'error', 'email_formato'); end if;
    if exists (select 1 from public.cuentas where email = e) then
      return json_build_object('ok', false, 'error', 'email_existe'); end if;
    update public.cuentas set email = e where id = c.id returning * into c;
    update public.codigos_email set usado = true where cuenta_id = c.id and not usado;
  end if;
  return public._mandar_codigo(c, 'verificar');
end $$;

-- Escribir el código: verifica la cuenta y entra (devuelve la sesión como iniciar_sesion).
create or replace function public.verificar_email(p_login text, p_pass text, p_token text, p_codigo text,
                                                  p_dispositivo text, p_version text, p_recordar boolean)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare c public.cuentas; s public.cuentas; r text; tok text := p_token;
begin
  c := public._cuenta_auth(p_login, p_pass, p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'credenciales'); end if;
  if not c.verificada then
    r := public._comprobar_codigo(c, 'verificar', p_codigo);
    if r <> 'ok' then
      return json_build_object('ok', false, 'error', r,
        'quedan', (select greatest(0, 5 - intentos) from public.codigos_email
                    where cuenta_id = c.id and tipo = 'verificar' and not usado order by creado desc limit 1));
    end if;
  end if;
  update public.cuentas set verificada = true, verificada_en = coalesce(verificada_en, now()), ultimo_acceso = now(),
         version_app = left(p_version, 20), dispositivo = left(p_dispositivo, 100)
   where id = c.id returning * into c;
  s := public._sesion_cuenta(coalesce(tok, ''));
  if s.id is distinct from c.id then
    tok := public._nueva_sesion(c.id, coalesce(p_recordar, false), p_dispositivo);
  end if;
  return json_build_object('ok', true, 'token', tok, 'cuenta', public._cuenta_json(c));
end $$;

-- ¿Olvidaste la contraseña? Manda un código al email (solo cuentas con el email ya verificado).
-- Responde lo mismo exista o no la cuenta, para no desvelar quién está registrado.
create or replace function public.pedir_reset(p_login text) returns json
language plpgsql security definer set search_path = public as $$
declare l text := lower(trim(coalesce(p_login, ''))); c public.cuentas; r json;
begin
  if not public._email_activo() then return json_build_object('ok', false, 'error', 'email_no_config'); end if;
  if (select count(*) from public.intentos where quien = 'reset:' || l and t > now() - interval '1 hour') >= 5 then
    return json_build_object('ok', false, 'error', 'demasiados_codigos'); end if;
  insert into public.intentos (quien) values ('reset:' || l);
  select * into c from public.cuentas where usuario = l or email = l limit 1;
  if found and c.verificada and not c.bloqueada then
    r := public._mandar_codigo(c, 'reset');
    if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  end if;
  return json_build_object('ok', true, 'espera', 60);
end $$;

create or replace function public.restablecer_pass(p_login text, p_codigo text, p_pass_nueva text, p_dispositivo text,
                                                   p_version text, p_recordar boolean)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare l text := lower(trim(coalesce(p_login, ''))); c public.cuentas; r text;
begin
  if char_length(coalesce(p_pass_nueva, '')) < 6 or char_length(p_pass_nueva) > 72 then
    return json_build_object('ok', false, 'error', 'pass_corta'); end if;
  select * into c from public.cuentas where usuario = l or email = l limit 1;
  if not found then return json_build_object('ok', false, 'error', 'codigo_mal'); end if;
  if c.bloqueada then return json_build_object('ok', false, 'error', 'cuenta_bloqueada'); end if;
  r := public._comprobar_codigo(c, 'reset', p_codigo);
  if r <> 'ok' then return json_build_object('ok', false, 'error', r); end if;
  delete from public.sesiones where cuenta_id = c.id;          -- cierra la sesión en todos los PCs
  delete from public.intentos where quien in (c.usuario, c.email);
  update public.cuentas set pass_hash = extensions.crypt(p_pass_nueva, extensions.gen_salt('bf', 10)),
         verificada = true, verificada_en = coalesce(verificada_en, now()), ultimo_acceso = now(),
         version_app = left(p_version, 20), dispositivo = left(p_dispositivo, 100)
   where id = c.id returning * into c;
  return json_build_object('ok', true, 'token', public._nueva_sesion(c.id, coalesce(p_recordar, false), p_dispositivo),
                           'cuenta', public._cuenta_json(c));
end $$;

-- ---------------------------------------------------------------- para ti (solo desde el SQL Editor)
-- 1 vez: select public.configurar_email('TU_API_KEY_DE_BREVO', 'correo-remitente@gmail.com');
create or replace function public.configurar_email(p_api_key text, p_remitente text) returns text
language plpgsql security definer set search_path = public as $$
declare sid uuid;
begin
  if coalesce(p_api_key, '') = '' or p_remitente !~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}$' then
    return 'Falta la API key o el correo remitente no es válido.'; end if;
  select id into sid from vault.secrets where name = 'zx_brevo_key';
  if sid is null then
    perform vault.create_secret(trim(p_api_key), 'zx_brevo_key', 'API key de Brevo para los correos de Zx_Crosshair');
  else
    perform vault.update_secret(sid, trim(p_api_key));
  end if;
  insert into public.email_config (id, remitente) values (1, lower(trim(p_remitente)))
    on conflict (id) do update set remitente = excluded.remitente;
  return 'Listo. Ahora prueba: select public.probar_email(''tu-correo@gmail.com'');';
end $$;

-- Manda un correo de prueba. A los pocos segundos mira el resultado con: select * from public.estado_email();
create or replace function public.probar_email(p_para text) returns text
language plpgsql security definer set search_path = public as $$
begin
  if not public._enviar_email(lower(trim(p_para)), 'Prueba de Zx_Crosshair',
      '<p style="font-family:Arial">Si lees esto, los códigos de Zx_Crosshair ya se envían bien. ✅</p>',
      'Si lees esto, los códigos de Zx_Crosshair ya se envían bien.') then
    return 'Primero ejecuta configurar_email.'; end if;
  return 'Enviado. En unos segundos ejecuta: select * from public.estado_email();';
end $$;

-- Últimas respuestas de Brevo: 201 = enviado. 401 = API key mal o IP no autorizada. 400 = remitente sin validar.
create or replace function public.estado_email() returns table (cuando timestamptz, codigo int, respuesta text)
language sql security definer set search_path = public as $$
  select created, status_code, left(coalesce(content::text, error_msg, ''), 300)
    from net._http_response order by created desc limit 5;
$$;

-- ---------------------------------------------------------------- permisos
revoke all on function public._email_activo(), public._ocultar_email(text), public._enviar_email(text, text, text, text),
  public._mandar_codigo(public.cuentas, text), public._comprobar_codigo(public.cuentas, text, text),
  public._cuenta_auth(text, text, text), public.configurar_email(text, text), public.probar_email(text),
  public.estado_email() from public, anon, authenticated;
revoke all on function public.reenviar_codigo(text, text, text, text),
  public.verificar_email(text, text, text, text, text, text, boolean), public.pedir_reset(text),
  public.restablecer_pass(text, text, text, text, text, boolean) from public;
grant execute on function public.registrar(text, text, text, text, text, boolean),
  public.iniciar_sesion(text, text, text, text, boolean), public.sesion(text, text, text),
  public.reenviar_codigo(text, text, text, text), public.verificar_email(text, text, text, text, text, text, boolean),
  public.pedir_reset(text), public.restablecer_pass(text, text, text, text, text, boolean) to anon, authenticated;

-- ---------------------------------------------------------------- versión en el panel
insert into public.app_config (id) values (1) on conflict (id) do nothing;
update public.app_config set
  ultima_version = '4.21.0',
  version_minima = '4.21.0',
  descarga       = 'https://rurumermar-ops.github.io/Zx-crosshair/descargas/Zx_Crosshair_Instalador.zip?v=4.21.0',
  novedades      = '["Las cuentas nuevas se confirman con un código que llega a tu email",
                     "¿Olvidaste la contraseña? Ahora te mandamos un código para poner una nueva"]'::jsonb
where id = 1;
select (select ultima_version from public.app_config where id = 1) as version,
       public._email_activo() as correo_configurado,
       (select count(*) from public.cuentas where not verificada) as cuentas_sin_verificar;

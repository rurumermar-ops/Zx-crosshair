-- ============================================================================
--  Zx_Crosshair 💎 · claves PREMIUM
--  Pégalo entero en Supabase › SQL Editor › New query › Run. Se puede ejecutar más de una vez.
--  (Necesita que antes hayas ejecutado supabase_setup.sql, que crea la tabla de admins.)
-- ============================================================================

-- 1) Tabla de claves -----------------------------------------------------------
create table if not exists public.claves (
  id            uuid primary key default gen_random_uuid(),
  clave         text not null unique check (char_length(clave) between 8 and 40),
  creada        timestamptz not null default now(),
  nota          text check (char_length(nota) <= 200),
  duracion_dias int check (duracion_dias is null or duracion_dias between 1 and 3650),  -- null = para siempre
  usada         boolean not null default false,
  usada_en      timestamptz,
  dispositivo   text check (char_length(dispositivo) <= 100),
  revocada      boolean not null default false,
  ultimo_uso    timestamptz
);
create index if not exists claves_creada_idx on public.claves (creada desc);

alter table public.claves enable row level security;
drop policy if exists "admin gestiona claves" on public.claves;
create policy "admin gestiona claves" on public.claves for all to authenticated
  using (public.es_admin()) with check (public.es_admin());
revoke all on public.claves from anon;
grant select, insert, update, delete on public.claves to authenticated;

-- 2) Canjear una clave desde la app ---------------------------------------------
-- Una clave solo vale para UN ordenador: el primero que la mete se la queda y deja de servir para los demás.
-- Si ese mismo ordenador la vuelve a meter (por ejemplo, tras reinstalar), sigue funcionando.
create or replace function public.canjear_clave(p_clave text, p_dispositivo text)
returns json language plpgsql security definer set search_path = public as $$
declare
  k public.claves;
  hasta timestamptz;
begin
  if p_clave is null or p_dispositivo is null or char_length(p_dispositivo) < 8 then
    return json_build_object('ok', false, 'error', 'datos');
  end if;
  select * into k from public.claves where clave = upper(trim(p_clave)) for update;
  if not found then
    perform pg_sleep(0.6);                                  -- frena a quien pruebe claves al azar
    return json_build_object('ok', false, 'error', 'no_existe');
  end if;
  if k.revocada then
    return json_build_object('ok', false, 'error', 'revocada');
  end if;
  if k.usada and k.dispositivo is distinct from p_dispositivo then
    return json_build_object('ok', false, 'error', 'usada');
  end if;
  if not k.usada then
    update public.claves set usada = true, usada_en = now(), dispositivo = p_dispositivo, ultimo_uso = now()
      where id = k.id returning * into k;
  else
    update public.claves set ultimo_uso = now() where id = k.id;
  end if;
  hasta := case when k.duracion_dias is null then null else k.usada_en + make_interval(days => k.duracion_dias) end;
  if hasta is not null and hasta < now() then
    return json_build_object('ok', false, 'error', 'caducada');
  end if;
  return json_build_object('ok', true, 'hasta', hasta);
end $$;

-- 3) Comprobar (la app lo hace al abrirse para saber si la clave sigue valiendo) ---
create or replace function public.estado_clave(p_clave text, p_dispositivo text)
returns json language plpgsql security definer set search_path = public as $$
declare
  k public.claves;
  hasta timestamptz;
begin
  select * into k from public.claves where clave = upper(trim(p_clave));
  if not found or not k.usada or k.dispositivo is distinct from p_dispositivo then
    return json_build_object('ok', false, 'error', 'no_valida');
  end if;
  if k.revocada then
    return json_build_object('ok', false, 'error', 'revocada');
  end if;
  update public.claves set ultimo_uso = now() where id = k.id;
  hasta := case when k.duracion_dias is null then null else k.usada_en + make_interval(days => k.duracion_dias) end;
  if hasta is not null and hasta < now() then
    return json_build_object('ok', false, 'error', 'caducada');
  end if;
  return json_build_object('ok', true, 'hasta', hasta);
end $$;

revoke all on function public.canjear_clave(text, text) from public;
revoke all on function public.estado_clave(text, text) from public;
grant execute on function public.canjear_clave(text, text) to anon, authenticated;
grant execute on function public.estado_clave(text, text) to anon, authenticated;

-- 4) Copia en la nube (Premium) ---------------------------------------------------
create table if not exists public.copias (
  clave_id    uuid primary key references public.claves(id) on delete cascade,
  datos       jsonb not null,
  actualizada timestamptz not null default now()
);
alter table public.copias enable row level security;   -- sin políticas: solo se usa con las funciones

create or replace function public.guardar_copia(p_clave text, p_dispositivo text, p_datos jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare k public.claves;
begin
  select * into k from public.claves where clave = upper(trim(p_clave));
  if not found or not k.usada or k.revocada or k.dispositivo is distinct from p_dispositivo then
    return json_build_object('ok', false, 'error', 'no_valida');
  end if;
  if octet_length(p_datos::text) > 1000000 then
    return json_build_object('ok', false, 'error', 'muy_grande');
  end if;
  insert into public.copias (clave_id, datos, actualizada) values (k.id, p_datos, now())
    on conflict (clave_id) do update set datos = excluded.datos, actualizada = now();
  return json_build_object('ok', true);
end $$;

create or replace function public.cargar_copia(p_clave text, p_dispositivo text)
returns json language plpgsql security definer set search_path = public as $$
declare k public.claves; c public.copias;
begin
  select * into k from public.claves where clave = upper(trim(p_clave));
  if not found or not k.usada or k.revocada or k.dispositivo is distinct from p_dispositivo then
    return json_build_object('ok', false, 'error', 'no_valida');
  end if;
  select * into c from public.copias where clave_id = k.id;
  if not found then
    return json_build_object('ok', false, 'error', 'sin_copia');
  end if;
  return json_build_object('ok', true, 'datos', c.datos, 'fecha', c.actualizada);
end $$;

revoke all on function public.guardar_copia(text, text, jsonb) from public;
revoke all on function public.cargar_copia(text, text) from public;
grant execute on function public.guardar_copia(text, text, jsonb) to anon, authenticated;
grant execute on function public.cargar_copia(text, text) to anon, authenticated;

-- 5) Soporte prioritario: los reportes pueden llevar la clave Premium --------------
do $$ begin
  if to_regclass('public.reportes') is not null then
    alter table public.reportes add column if not exists clave text;
  end if;
end $$;

-- ============================================================================
--  6) CUENTAS DE USUARIO (4.1): iniciar sesión, Premium por cuenta, datos en la nube y versión de cada uno
-- ============================================================================
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

create table if not exists public.cuentas (
  id            uuid primary key default gen_random_uuid(),
  usuario       text not null unique check (usuario ~ '^[a-z0-9_.]{3,20}$'),
  email         text not null unique check (char_length(email) between 5 and 120),
  pass_hash     text not null,
  creada        timestamptz not null default now(),
  ultimo_acceso timestamptz,
  version_app   text check (char_length(version_app) <= 20),
  dispositivo   text check (char_length(dispositivo) <= 100),
  bloqueada     boolean not null default false,
  datos         jsonb,
  datos_fecha   timestamptz
);
create index if not exists cuentas_acceso_idx on public.cuentas (ultimo_acceso desc);
alter table public.claves add column if not exists cuenta_id uuid references public.cuentas(id) on delete set null;

create table if not exists public.sesiones (
  token_hash  text primary key,
  cuenta_id   uuid not null references public.cuentas(id) on delete cascade,
  creada      timestamptz not null default now(),
  ultimo_uso  timestamptz not null default now(),
  caduca      timestamptz not null,
  dispositivo text
);
create index if not exists sesiones_cuenta_idx on public.sesiones (cuenta_id);
create table if not exists public.intentos (id bigserial primary key, quien text not null, t timestamptz not null default now());
create index if not exists intentos_idx on public.intentos (quien, t);

create table if not exists public.app_config (
  id             int primary key default 1 check (id = 1),
  ultima_version text,
  version_minima text,
  descarga       text,
  novedades      jsonb not null default '[]'::jsonb
);
insert into public.app_config (id, ultima_version, descarga) values
  (1, '4.1', 'https://rurumermar-ops.github.io/Zx-crosshair/descargas/Zx_Crosshair_Instalador.zip')
  on conflict (id) do nothing;

alter table public.cuentas    enable row level security;
alter table public.sesiones   enable row level security;
alter table public.intentos   enable row level security;
alter table public.app_config enable row level security;
drop policy if exists "admin lee cuentas" on public.cuentas;
drop policy if exists "admin edita cuentas" on public.cuentas;
drop policy if exists "admin borra cuentas" on public.cuentas;
create policy "admin lee cuentas"   on public.cuentas for select to authenticated using (public.es_admin());
create policy "admin edita cuentas" on public.cuentas for update to authenticated using (public.es_admin()) with check (public.es_admin());
create policy "admin borra cuentas" on public.cuentas for delete to authenticated using (public.es_admin());
revoke all on public.cuentas from anon, authenticated;
grant select (id, usuario, email, creada, ultimo_acceso, version_app, dispositivo, bloqueada, datos_fecha)
  on public.cuentas to authenticated;                       -- la contraseña cifrada y los datos NO se pueden leer
grant update (bloqueada) on public.cuentas to authenticated;
grant delete on public.cuentas to authenticated;
revoke all on public.sesiones, public.intentos from anon, authenticated;
drop policy if exists "todos leen config" on public.app_config;
drop policy if exists "admin cambia config" on public.app_config;
create policy "todos leen config"   on public.app_config for select to anon, authenticated using (true);
create policy "admin cambia config" on public.app_config for update to authenticated using (public.es_admin()) with check (public.es_admin());
revoke all on public.app_config from anon, authenticated;
grant select on public.app_config to anon, authenticated;
grant update on public.app_config to authenticated;

-- ---- funciones internas
create or replace function public._token_hash(p_token text) returns text
language sql immutable set search_path = public, extensions as $$
  select encode(extensions.digest(coalesce(p_token, ''), 'sha256'), 'hex')
$$;

create or replace function public._cuenta_json(c public.cuentas) returns json
language plpgsql stable security definer set search_path = public as $$
declare k public.claves; hasta timestamptz;
begin
  select * into k from public.claves
   where cuenta_id = c.id and not revocada
     and (duracion_dias is null or usada_en + make_interval(days => duracion_dias) > now())
   order by (duracion_dias is null) desc, usada_en + make_interval(days => coalesce(duracion_dias, 0)) desc
   limit 1;
  if found then
    hasta := case when k.duracion_dias is null then null else k.usada_en + make_interval(days => k.duracion_dias) end;
  end if;
  return json_build_object('id', c.id, 'usuario', c.usuario, 'email', c.email, 'creada', c.creada,
                           'premium', found, 'clave', case when found then k.clave end, 'hasta', hasta,
                           'datos_fecha', c.datos_fecha);
end $$;

create or replace function public._nueva_sesion(p_cuenta uuid, p_recordar boolean, p_dispositivo text) returns text
language plpgsql security definer set search_path = public, extensions as $$
declare tok text := encode(extensions.gen_random_bytes(32), 'hex');
begin
  delete from public.sesiones where caduca < now();
  insert into public.sesiones (token_hash, cuenta_id, caduca, dispositivo)
    values (public._token_hash(tok), p_cuenta,
            now() + case when p_recordar then interval '120 days' else interval '2 days' end, left(p_dispositivo, 100));
  return tok;
end $$;

create or replace function public._sesion_cuenta(p_token text) returns public.cuentas
language plpgsql security definer set search_path = public as $$
declare s public.sesiones; c public.cuentas;
begin
  select * into s from public.sesiones where token_hash = public._token_hash(p_token) and caduca > now();
  if not found then return null; end if;
  update public.sesiones set ultimo_uso = now() where token_hash = s.token_hash;
  select * into c from public.cuentas where id = s.cuenta_id;
  return c;
end $$;

-- ---- para la app
create or replace function public.registrar(p_usuario text, p_email text, p_pass text, p_dispositivo text,
                                            p_version text, p_recordar boolean)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare u text := lower(trim(p_usuario)); e text := lower(trim(p_email)); c public.cuentas;
begin
  if u !~ '^[a-z0-9_.]{3,20}$' then return json_build_object('ok', false, 'error', 'usuario_formato'); end if;
  if e !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or char_length(e) > 120 then
    return json_build_object('ok', false, 'error', 'email_formato'); end if;
  if char_length(coalesce(p_pass, '')) < 6 or char_length(p_pass) > 72 then
    return json_build_object('ok', false, 'error', 'pass_corta'); end if;
  if exists (select 1 from public.cuentas where usuario = u) then
    return json_build_object('ok', false, 'error', 'usuario_existe'); end if;
  if exists (select 1 from public.cuentas where email = e) then
    return json_build_object('ok', false, 'error', 'email_existe'); end if;
  if (select count(*) from public.cuentas where dispositivo = p_dispositivo and creada > now() - interval '1 day') >= 5 then
    return json_build_object('ok', false, 'error', 'demasiadas'); end if;
  insert into public.cuentas (usuario, email, pass_hash, ultimo_acceso, version_app, dispositivo)
    values (u, e, extensions.crypt(p_pass, extensions.gen_salt('bf', 10)), now(), left(p_version, 20), left(p_dispositivo, 100))
    returning * into c;
  return json_build_object('ok', true, 'token', public._nueva_sesion(c.id, coalesce(p_recordar, false), p_dispositivo),
                           'cuenta', public._cuenta_json(c));
end $$;

create or replace function public.iniciar_sesion(p_login text, p_pass text, p_dispositivo text, p_version text,
                                                 p_recordar boolean)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare l text := lower(trim(p_login)); c public.cuentas;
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
  update public.cuentas set ultimo_acceso = now(), version_app = left(p_version, 20), dispositivo = left(p_dispositivo, 100)
    where id = c.id returning * into c;
  select * into cfg from public.app_config where id = 1;
  return json_build_object('ok', true, 'cuenta', public._cuenta_json(c),
                           'ultima_version', cfg.ultima_version, 'version_minima', cfg.version_minima);
end $$;

create or replace function public.cerrar_sesion(p_token text) returns json
language sql security definer set search_path = public as $$
  delete from public.sesiones where token_hash = public._token_hash(p_token);
  select json_build_object('ok', true);
$$;

create or replace function public.canjear_clave_cuenta(p_token text, p_clave text, p_dispositivo text)
returns json language plpgsql security definer set search_path = public as $$
declare c public.cuentas; k public.claves;
begin
  c := public._sesion_cuenta(p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'sesion'); end if;
  select * into k from public.claves where clave = upper(trim(p_clave));
  if not found then return json_build_object('ok', false, 'error', 'no_existe'); end if;
  if k.revocada then return json_build_object('ok', false, 'error', 'revocada'); end if;
  if k.cuenta_id is not null and k.cuenta_id <> c.id then return json_build_object('ok', false, 'error', 'usada_cuenta'); end if;
  -- una clave ya canjeada en un PC solo se puede pasar a la cuenta desde ESE mismo PC
  if k.cuenta_id is null and k.usada and k.dispositivo is distinct from p_dispositivo then
    return json_build_object('ok', false, 'error', 'usada'); end if;
  if k.duracion_dias is not null and k.usada_en is not null and k.usada_en + make_interval(days => k.duracion_dias) < now() then
    return json_build_object('ok', false, 'error', 'caducada'); end if;
  update public.claves set usada = true, usada_en = coalesce(usada_en, now()), dispositivo = coalesce(dispositivo, left(p_dispositivo, 100)),
         cuenta_id = c.id, ultimo_uso = now() where id = k.id;
  return json_build_object('ok', true, 'cuenta', public._cuenta_json(c));
end $$;

create or replace function public.guardar_datos(p_token text, p_datos jsonb) returns json
language plpgsql security definer set search_path = public as $$
declare c public.cuentas;
begin
  c := public._sesion_cuenta(p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'sesion'); end if;
  if octet_length(p_datos::text) > 2000000 then return json_build_object('ok', false, 'error', 'muy_grande'); end if;
  update public.cuentas set datos = p_datos, datos_fecha = now() where id = c.id;
  return json_build_object('ok', true, 'fecha', now());
end $$;

create or replace function public.cargar_datos(p_token text) returns json
language plpgsql security definer set search_path = public as $$
declare c public.cuentas;
begin
  c := public._sesion_cuenta(p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'sesion'); end if;
  return json_build_object('ok', true, 'datos', c.datos, 'fecha', c.datos_fecha);
end $$;

create or replace function public.cambiar_pass(p_token text, p_actual text, p_nueva text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare c public.cuentas;
begin
  c := public._sesion_cuenta(p_token);
  if c.id is null then return json_build_object('ok', false, 'error', 'sesion'); end if;
  if c.pass_hash <> extensions.crypt(coalesce(p_actual, ''), c.pass_hash) then
    return json_build_object('ok', false, 'error', 'credenciales'); end if;
  if char_length(coalesce(p_nueva, '')) < 6 or char_length(p_nueva) > 72 then
    return json_build_object('ok', false, 'error', 'pass_corta'); end if;
  update public.cuentas set pass_hash = extensions.crypt(p_nueva, extensions.gen_salt('bf', 10)) where id = c.id;
  delete from public.sesiones where cuenta_id = c.id and token_hash <> public._token_hash(p_token);
  return json_build_object('ok', true);
end $$;

create or replace function public.info_version() returns json
language sql stable security definer set search_path = public as $$
  select json_build_object('version', ultima_version, 'minima', version_minima, 'descarga', descarga, 'novedades', novedades)
  from public.app_config where id = 1
$$;

-- ---- para el panel de admin
create or replace function public.admin_nueva_pass(p_cuenta uuid) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare p text := 'zx' || substr(encode(extensions.gen_random_bytes(6), 'hex'), 1, 8);
begin
  if not public.es_admin() then return json_build_object('ok', false, 'error', 'admin'); end if;
  update public.cuentas set pass_hash = extensions.crypt(p, extensions.gen_salt('bf', 10)) where id = p_cuenta;
  delete from public.sesiones where cuenta_id = p_cuenta;
  return json_build_object('ok', true, 'pass', p);
end $$;

create or replace function public.admin_premium(p_cuenta uuid, p_dias int, p_quitar boolean) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare k text;
begin
  if not public.es_admin() then return json_build_object('ok', false, 'error', 'admin'); end if;
  if p_quitar then
    update public.claves set revocada = true where cuenta_id = p_cuenta and not revocada;
    return json_build_object('ok', true);
  end if;
  k := 'ZX-' || upper(substr(encode(extensions.gen_random_bytes(8), 'hex'), 1, 4)) || '-' ||
       upper(substr(encode(extensions.gen_random_bytes(8), 'hex'), 1, 4)) || '-' ||
       upper(substr(encode(extensions.gen_random_bytes(8), 'hex'), 1, 4));
  insert into public.claves (clave, nota, duracion_dias, usada, usada_en, cuenta_id)
    values (k, 'Dada desde el panel', p_dias, true, now(), p_cuenta);
  return json_build_object('ok', true, 'clave', k);
end $$;

revoke all on function public._token_hash(text), public._cuenta_json(public.cuentas), public._nueva_sesion(uuid, boolean, text),
  public._sesion_cuenta(text) from public, anon, authenticated;
revoke all on function public.registrar(text, text, text, text, text, boolean), public.iniciar_sesion(text, text, text, text, boolean),
  public.sesion(text, text, text), public.cerrar_sesion(text), public.canjear_clave_cuenta(text, text, text),
  public.guardar_datos(text, jsonb), public.cargar_datos(text), public.cambiar_pass(text, text, text),
  public.info_version(), public.admin_nueva_pass(uuid), public.admin_premium(uuid, int, boolean) from public;
grant execute on function public.registrar(text, text, text, text, text, boolean), public.iniciar_sesion(text, text, text, text, boolean),
  public.sesion(text, text, text), public.cerrar_sesion(text), public.canjear_clave_cuenta(text, text, text),
  public.guardar_datos(text, jsonb), public.cargar_datos(text), public.cambiar_pass(text, text, text),
  public.info_version() to anon, authenticated;
grant execute on function public.admin_nueva_pass(uuid), public.admin_premium(uuid, int, boolean) to authenticated;

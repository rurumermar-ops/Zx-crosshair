-- ⚠️ Si vuelves a ejecutar este archivo, ejecuta DESPUÉS supabase_email.sql (verificación del email con código).
-- ============================================================================
--  Zx_Crosshair 💎 · TODO LO DE SUPABASE EN UN SOLO ARCHIVO (versión 4.9.2)
--
--  Cómo se usa:
--    1) Supabase › SQL Editor › New query
--    2) Pega este archivo ENTERO y pulsa Run.
--  Se puede ejecutar todas las veces que quieras: no borra nada de lo que ya tienes
--  (cuentas, claves, reportes, miras…), solo crea lo que falte y actualiza las funciones.
--
--  Incluye, en este orden:
--    · Sugerencias y bugs (tabla de reportes + carpeta de capturas y vídeos)
--    · Cuentas, sesiones, claves Premium, copias en la nube y aviso de versiones
--    · Miras de la comunidad con votos e invitaciones (7 días de Premium)
--  Los archivos sueltos supabase_setup.sql, supabase_premium.sql y supabase_49.sql
--  ya NO hacen falta: todo está aquí.
-- ============================================================================



-- ############################################################################
--  supabase_setup.sql
-- ############################################################################

-- ============================================================================
--  Zx_Crosshair 💎 · base de datos de sugerencias y bugs (Supabase)
--  Pégalo entero en Supabase › SQL Editor › New query › Run. Se puede ejecutar más de una vez.
-- ============================================================================

-- 1) Tabla de reportes ---------------------------------------------------------
create table if not exists public.reportes (
  id           uuid primary key default gen_random_uuid(),
  creado       timestamptz not null default now(),
  tipo         text not null check (tipo in ('bug', 'sugerencia')),
  titulo       text not null check (char_length(titulo) between 3 and 120),
  descripcion  text not null check (char_length(descripcion) between 5 and 5000),
  version_app  text check (char_length(version_app) <= 20),
  windows      text check (char_length(windows) <= 40),
  contacto     text check (char_length(contacto) <= 100),
  adjuntos     jsonb not null default '[]'::jsonb
               check (jsonb_typeof(adjuntos) = 'array' and jsonb_array_length(adjuntos) <= 6),
  estado       text not null default 'nuevo'
               check (estado in ('nuevo', 'visto', 'en_proceso', 'arreglado', 'descartado')),
  nota_admin   text check (char_length(nota_admin) <= 2000),
  navegador    text check (char_length(navegador) <= 300)
);
create index if not exists reportes_creado_idx on public.reportes (creado desc);

-- 2) Quién es admin (solo los usuarios que metas aquí pueden leer los reportes) --
create table if not exists public.admins (
  user_id uuid primary key references auth.users (id) on delete cascade
);

create or replace function public.es_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

-- 3) Reglas de seguridad -------------------------------------------------------
alter table public.reportes enable row level security;
alter table public.admins   enable row level security;

drop policy if exists "cualquiera envia"  on public.reportes;
drop policy if exists "admin lee"         on public.reportes;
drop policy if exists "admin edita"       on public.reportes;
drop policy if exists "admin borra"       on public.reportes;
drop policy if exists "admin se ve"       on public.admins;

-- cualquiera puede ENVIAR (pero no leer nada); siempre entra como «nuevo» y sin nota
create policy "cualquiera envia" on public.reportes for insert to anon, authenticated
  with check (estado = 'nuevo' and nota_admin is null);
create policy "admin lee"   on public.reportes for select to authenticated using (public.es_admin());
create policy "admin edita" on public.reportes for update to authenticated using (public.es_admin()) with check (public.es_admin());
create policy "admin borra" on public.reportes for delete to authenticated using (public.es_admin());
create policy "admin se ve" on public.admins   for select to authenticated using (user_id = auth.uid());

grant insert on public.reportes to anon;
grant select, insert, update, delete on public.reportes to authenticated;
grant select on public.admins to authenticated;

-- 4) Fotos y vídeos (Storage) --------------------------------------------------
-- carpeta privada: la gente puede SUBIR, solo el admin puede VER y BORRAR. Máximo 50 MB por archivo.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('adjuntos', 'adjuntos', false, 52428800,
        array['image/png', 'image/jpeg', 'image/gif', 'image/webp', 'image/bmp',
              'video/mp4', 'video/webm', 'video/quicktime'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit,
                               allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "zx subir adjuntos"      on storage.objects;
drop policy if exists "zx admin ve adjuntos"   on storage.objects;
drop policy if exists "zx admin borra adjuntos" on storage.objects;

create policy "zx subir adjuntos" on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'adjuntos');
create policy "zx admin ve adjuntos" on storage.objects for select to authenticated
  using (bucket_id = 'adjuntos' and public.es_admin());
create policy "zx admin borra adjuntos" on storage.objects for delete to authenticated
  using (bucket_id = 'adjuntos' and public.es_admin());

-- 5) HAZTE ADMIN ---------------------------------------------------------------
-- a) Supabase › Authentication › Users › «Add user» › «Create new user» (tu email + una contraseña,
--    marca «Auto Confirm User»).
-- b) Copia el «User UID» de ese usuario y ejecuta esta línea cambiando el texto:
--
--    insert into public.admins (user_id) values ('PEGA-AQUI-TU-USER-UID');
--
-- c) Recomendado: Authentication › Sign In / Providers › desactiva «Allow new users to sign up».


-- ############################################################################
--  supabase_premium.sql
-- ############################################################################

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
  (1, '4.2', 'https://rurumermar-ops.github.io/Zx-crosshair/descargas/Zx_Crosshair_Instalador.zip')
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


-- ############################################################################
--  supabase_49.sql
-- ############################################################################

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


-- ============================================================================
--  Zx_Crosshair 💎 · versión 4.9.5: comunidad con CURSORES y miras/cursores con IMAGEN
--  Se puede ejecutar más de una vez.
-- ============================================================================

-- 1) Tipo (mira o cursor) e imagen de cada publicación
alter table public.miras_comunidad add column if not exists tipo text not null default 'mira';
alter table public.miras_comunidad add column if not exists imagen text;
alter table public.miras_comunidad drop constraint if exists miras_comunidad_tipo_chk;
alter table public.miras_comunidad add constraint miras_comunidad_tipo_chk check (tipo in ('mira', 'cursor'));
alter table public.miras_comunidad drop constraint if exists miras_comunidad_imagen_chk;
alter table public.miras_comunidad add constraint miras_comunidad_imagen_chk
  check (imagen is null or imagen ~ '^[a-z0-9]{8,40}/[a-z0-9-]{8,40}\.(png|gif|webp)$');
create index if not exists miras_tipo_votos_idx on public.miras_comunidad (tipo, votos desc, creada desc);

-- 2) Carpeta PÚBLICA para las imágenes (cualquiera las ve; subir: solo imágenes de hasta 1 MB)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('comunidad', 'comunidad', true, 1048576, array['image/png', 'image/gif', 'image/webp'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit,
                               allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists "zx subir comunidad" on storage.objects;
create policy "zx subir comunidad" on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'comunidad');
drop policy if exists "zx admin borra comunidad" on storage.objects;
create policy "zx admin borra comunidad" on storage.objects for delete to authenticated
  using (bucket_id = 'comunidad' and public.es_admin());

-- 3) Publicar (mira o cursor)
create or replace function public.publicar_comunidad(p_tipo text, p_nombre text, p_cfg jsonb, p_autor text,
                                                     p_dispositivo text, p_imagen text)
returns json language plpgsql security definer set search_path = public as $$
declare n text := left(trim(coalesce(p_nombre, '')), 30); a text := left(trim(coalesce(p_autor, '')), 24);
        m bigint; img text := nullif(trim(coalesce(p_imagen, '')), '');
begin
  if p_tipo not in ('mira', 'cursor') then return json_build_object('ok', false, 'error', 'datos'); end if;
  if char_length(n) < 2 then return json_build_object('ok', false, 'error', 'nombre'); end if;
  if p_cfg is null or jsonb_typeof(p_cfg) <> 'object' or char_length(p_cfg::text) > 4000 then
    return json_build_object('ok', false, 'error', 'datos'); end if;
  if coalesce(p_dispositivo, '') = '' then return json_build_object('ok', false, 'error', 'datos'); end if;
  if img is not null and img !~ '^[a-z0-9]{8,40}/[a-z0-9-]{8,40}\.(png|gif|webp)$' then
    return json_build_object('ok', false, 'error', 'datos'); end if;
  if (select count(*) from public.miras_comunidad where (dispositivo = p_dispositivo or (ip = public._ip() and public._ip() <> ''))
        and creada > now() - interval '1 day') >= 8 then
    return json_build_object('ok', false, 'error', 'limite'); end if;
  insert into public.miras_comunidad (tipo, nombre, cfg, autor, dispositivo, ip, imagen)
    values (p_tipo, n, p_cfg - 'image' - 'img', case when a = '' then 'Anónimo' else a end, left(p_dispositivo, 100),
            public._ip(), img)
    returning id into m;
  return json_build_object('ok', true, 'id', m);
end $$;

-- 4) Listar (mira o cursor)
create or replace function public.listar_comunidad(p_tipo text, p_orden text, p_dispositivo text, p_limite int)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object('ok', true, 'miras', coalesce(json_agg(x), '[]'::json)) from (
    select m.id, m.tipo, m.nombre, m.cfg, m.imagen, m.autor, m.creada, m.votos,
           exists (select 1 from public.votos_mira v where v.mira_id = m.id and v.dispositivo = p_dispositivo) as votado,
           (m.dispositivo = p_dispositivo) as mia
      from public.miras_comunidad m
     where not m.oculta and m.tipo = coalesce(nullif(p_tipo, ''), 'mira')
       and (p_orden <> 'semana' or m.creada > now() - interval '7 days')
     order by case when p_orden = 'nuevas' then extract(epoch from m.creada) else m.votos end desc, m.creada desc
     limit least(greatest(coalesce(p_limite, 60), 1), 200)
  ) x
$$;

-- las versiones viejas de la app solo ven miras
create or replace function public.listar_miras(p_orden text, p_dispositivo text, p_limite int)
returns json language sql stable security definer set search_path = public as $$
  select public.listar_comunidad('mira', p_orden, p_dispositivo, p_limite)
$$;

revoke all on function public.publicar_comunidad(text, text, jsonb, text, text, text),
  public.listar_comunidad(text, text, text, int) from public;
grant execute on function public.publicar_comunidad(text, text, jsonb, text, text, text),
  public.listar_comunidad(text, text, text, int), public.listar_miras(text, text, int) to anon, authenticated;


-- ============================================================================
--  ✅ Listo. Si sale «Success. No rows returned», está todo puesto.
-- ============================================================================

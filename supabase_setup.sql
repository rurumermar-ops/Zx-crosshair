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

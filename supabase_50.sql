-- ============================================================================
--  Zx_Crosshair 💎 · versión 4.9.5: comunidad con CURSORES y miras/cursores con IMAGEN
--  (Ya va incluido en supabase_TODO.sql: si pegas ese, no hace falta este.)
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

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

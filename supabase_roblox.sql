-- ============================================================================
--  Zx_Crosshair 4.29.1 — TORRE DE TIKTOK EN ROBLOX
--
--  Ejecútalo entero en Supabase → SQL Editor → New query → Run.
--  Se puede ejecutar varias veces.
--
--  La app manda aquí los regalos y seguidores del directo (con el código de conexión del
--  streamer) y el juego de Roblox los lee cada 2 segundos. Solo se guardan 1 hora.
-- ============================================================================
create table if not exists public.roblox_eventos (
  id        bigserial primary key,
  codigo    text not null,
  tipo      text not null,
  quien     text not null default '',
  regalo    text not null default '',
  diamantes int  not null default 0,
  n         int  not null default 1,
  creado    timestamptz not null default now()
);
alter table public.roblox_eventos drop constraint if exists roblox_eventos_tipo_check;
alter table public.roblox_eventos add constraint roblox_eventos_tipo_check
  check (tipo in ('gift', 'follow', 'like', 'chat'));
create index if not exists roblox_eventos_codigo_id on public.roblox_eventos (codigo, id);
create index if not exists roblox_eventos_creado on public.roblox_eventos (creado);
alter table public.roblox_eventos enable row level security;   -- sin políticas: solo por las funciones
revoke all on public.roblox_eventos from anon, authenticated;

-- La app manda un regalo, un seguidor, un paquete de me gusta o un comando del chat (!algo).
create or replace function public.roblox_enviar(p_codigo text, p_tipo text, p_quien text,
                                                p_regalo text, p_diamantes int, p_n int)
returns json language plpgsql security definer set search_path = public as $$
declare
  c text := upper(coalesce(p_codigo, ''));
  recientes int;
begin
  if c !~ '^[A-Z0-9]{10}$' then
    return json_build_object('ok', false, 'error', 'codigo');
  end if;
  if p_tipo not in ('gift', 'follow', 'like', 'chat') then
    return json_build_object('ok', false, 'error', 'tipo');
  end if;
  select count(*) into recientes from public.roblox_eventos
   where codigo = c and creado > now() - interval '10 seconds';
  if recientes >= 80 then
    return json_build_object('ok', false, 'error', 'limite');
  end if;
  insert into public.roblox_eventos (codigo, tipo, quien, regalo, diamantes, n)
  values (c, p_tipo, left(coalesce(p_quien, ''), 40), left(coalesce(p_regalo, ''), 40),
          greatest(0, least(coalesce(p_diamantes, 0), 10000000)), greatest(1, least(coalesce(p_n, 1), 100000)));
  if random() < 0.02 then
    delete from public.roblox_eventos where creado < now() - interval '1 hour';
  end if;
  return json_build_object('ok', true);
end $$;

-- El juego de Roblox lee los eventos nuevos (después de p_despues).
create or replace function public.roblox_leer(p_code text, p_after bigint)
returns json language plpgsql security definer set search_path = public as $$
declare
  c text := upper(coalesce(p_code, ''));
  ult bigint;
begin
  if c !~ '^[A-Z0-9]{10}$' then
    return json_build_object('ok', false, 'error', 'codigo');
  end if;
  select coalesce(max(id), 0) into ult from public.roblox_eventos where codigo = c;
  return json_build_object(
    'ok', true,
    'ultimo', ult,
    'eventos', coalesce((
      select json_agg(json_build_object('id', id, 'kind', tipo, 'who', quien, 'gift', regalo,
                                        'diamonds', diamantes, 'n', n) order by id)
        from (select * from public.roblox_eventos
               where codigo = c and id > coalesce(p_after, 0) and creado > now() - interval '5 minutes'
               order by id limit 50) e), '[]'::json));
end $$;

revoke all on function public.roblox_enviar(text, text, text, text, int, int) from public;
revoke all on function public.roblox_leer(text, bigint) from public;
grant execute on function public.roblox_enviar(text, text, text, text, int, int) to anon, authenticated;
grant execute on function public.roblox_leer(text, bigint) to anon, authenticated;

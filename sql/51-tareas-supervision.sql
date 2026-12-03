-- 51 (02/12/2026): Tareas de supervisión (tareas-supervision.html) y su formato (formato-tareas-supervision.html, admin).
-- Reemplaza el guardado en el navegador de los prototipos de Codex.
--   supervision_formato:  una sola fila (id 1) con la lista de tareas tipo en jsonb (la edita solo el admin, de a toda la lista).
--   supervision_personas: nombres para elegir en "Supervisor" (los datos van en la base, nunca en el repo).
--   supervision_jornadas: una fila por tarea de cada jornada. Se crea copiando el formato (supervision_crear_jornada).
--     Varios supervisores completan la misma jornada a la vez: cada cambio toca solo su fila.
-- Permisos: supervisor o más arriba ve y completa Supervisor / Estado / Observaciones de la jornada de hoy y la de ayer
-- (la jornada se habilita a las 22:00 del día anterior); el admin cambia cualquier día y el formato.
-- Se puede correr más de una vez. Las tarjetas del menú van aparte (sql/52), después del push.

create table if not exists public.supervision_formato (
  id                int primary key default 1 check (id = 1),
  tareas            jsonb not null default '[]'::jsonb check (jsonb_typeof(tareas) = 'array'),
  modificado        timestamptz not null default now(),
  modificado_nombre text not null default ''
);

create table if not exists public.supervision_personas (
  nombre  text primary key check (length(btrim(nombre)) between 1 and 80),
  orden   int not null default 0
);

create table if not exists public.supervision_jornadas (
  fecha             date not null,
  tarea_id          int not null,
  orden             int not null default 0,
  turno             text not null default '',
  hora              text not null default '',
  tarea             text not null default '',
  detalle           text not null default '',
  grupo             text not null default '',
  supervisor        text not null default '' check (length(supervisor) <= 400),
  estado            text not null default '' check (estado in ('', 'Realizado', 'En proceso', 'Pendiente')),
  observaciones     text not null default '' check (length(observaciones) <= 2000),
  modificado        timestamptz,
  modificado_nombre text not null default '',
  primary key (fecha, tarea_id)
);

-- Jornada habilitada hoy: la de mañana desde las 22:00 de Montevideo
create or replace function public.supervision_jornada_disponible()
returns date language sql stable as $$ select ((now() at time zone 'America/Montevideo') + interval '2 hours')::date $$;

create or replace function public.supervision_formato_antes()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.id := 1; new.modificado := now(); new.modificado_nombre := public.cajas_mi_nombre();
  return new;
end $$;
drop trigger if exists supervision_formato_antes on public.supervision_formato;
create trigger supervision_formato_antes before insert or update on public.supervision_formato
  for each row execute function public.supervision_formato_antes();

-- El supervisor solo completa Supervisor / Estado / Observaciones, y solo en la jornada de hoy y la de ayer
create or replace function public.supervision_jornadas_antes()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.mi_rol() is distinct from 'admin' then
    if (new.fecha, new.tarea_id, new.orden, new.turno, new.hora, new.tarea, new.detalle, new.grupo)
       is distinct from (old.fecha, old.tarea_id, old.orden, old.turno, old.hora, old.tarea, old.detalle, old.grupo) then
      raise exception 'Solo el admin cambia la tarea; acá se completa Supervisor, Estado y Observaciones';
    end if;
    if old.fecha < public.supervision_jornada_disponible() - 1 then
      raise exception 'Día cerrado: solo se pueden editar la jornada de hoy y la de ayer';
    end if;
  end if;
  new.modificado := now(); new.modificado_nombre := public.cajas_mi_nombre();
  return new;
end $$;
drop trigger if exists supervision_jornadas_antes on public.supervision_jornadas;
create trigger supervision_jornadas_antes before update on public.supervision_jornadas
  for each row execute function public.supervision_jornadas_antes();

-- Crea la jornada copiando las tareas activas del formato para ese día de la semana. Si ya existe no hace nada.
-- No crea jornadas futuras (más allá de la habilitada).
create or replace function public.supervision_crear_jornada(p_fecha date)
returns void language plpgsql security definer set search_path = public as $$
declare
  dia text := (array['DOMINGO','LUNES','MARTES','MIERCOLES','JUEVES','VIERNES','SABADO'])[extract(dow from p_fecha)::int + 1];
begin
  if public.mi_rol() is null or public.mi_rol() > 'supervisor' then raise exception 'Tu usuario no tiene permiso para esto'; end if;
  if p_fecha > public.supervision_jornada_disponible() then raise exception 'Esa jornada todavía no está habilitada'; end if;
  perform pg_advisory_xact_lock(hashtext('supervision_jornada'), (p_fecha - date '2000-01-01'));
  if exists (select 1 from public.supervision_jornadas where fecha = p_fecha) then return; end if;
  insert into public.supervision_jornadas (fecha, tarea_id, orden, turno, hora, tarea, detalle, grupo)
  select p_fecha, (t.x->>'id')::int, t.n::int, coalesce(t.x->>'turno', ''), coalesce(t.x->>'hora', ''),
         coalesce(t.x->>'tarea', ''), coalesce(t.x->>'detalle', ''), coalesce(t.x->>'grupo', '')
  from public.supervision_formato f, jsonb_array_elements(f.tareas) with ordinality as t(x, n)
  where f.id = 1 and coalesce((t.x->>'activa')::boolean, true)
    and dia = any (select btrim(d) from unnest(string_to_array(translate(upper(coalesce(t.x->>'dias', '')), 'ÁÉÍÓÚ', 'AEIOU'), ',')) d)
  on conflict do nothing;
end $$;
revoke execute on function public.supervision_crear_jornada(date) from public, anon;
grant execute on function public.supervision_crear_jornada(date) to authenticated;
grant execute on function public.supervision_jornada_disponible() to authenticated;

revoke all on public.supervision_formato, public.supervision_personas, public.supervision_jornadas from anon;
grant select, insert, update, delete on public.supervision_formato, public.supervision_personas, public.supervision_jornadas to authenticated;
alter table public.supervision_formato enable row level security;
alter table public.supervision_personas enable row level security;
alter table public.supervision_jornadas enable row level security;

drop policy if exists "supervision ve formato" on public.supervision_formato;
create policy "supervision ve formato" on public.supervision_formato for select to authenticated using (public.mi_rol() <= 'supervisor');
drop policy if exists "admin cambia formato" on public.supervision_formato;
create policy "admin cambia formato" on public.supervision_formato for all to authenticated
  using (public.mi_rol() = 'admin') with check (public.mi_rol() = 'admin');

drop policy if exists "supervision ve personas" on public.supervision_personas;
create policy "supervision ve personas" on public.supervision_personas for select to authenticated using (public.mi_rol() <= 'supervisor');
drop policy if exists "admin cambia personas" on public.supervision_personas;
create policy "admin cambia personas" on public.supervision_personas for all to authenticated
  using (public.mi_rol() = 'admin') with check (public.mi_rol() = 'admin');

drop policy if exists "supervision ve jornadas" on public.supervision_jornadas;
create policy "supervision ve jornadas" on public.supervision_jornadas for select to authenticated using (public.mi_rol() <= 'supervisor');
drop policy if exists "supervision completa jornadas" on public.supervision_jornadas;
create policy "supervision completa jornadas" on public.supervision_jornadas for update to authenticated
  using (public.mi_rol() <= 'supervisor') with check (public.mi_rol() <= 'supervisor');
drop policy if exists "admin carga jornadas" on public.supervision_jornadas;
create policy "admin carga jornadas" on public.supervision_jornadas for insert to authenticated with check (public.mi_rol() = 'admin');
drop policy if exists "admin borra jornadas" on public.supervision_jornadas;
create policy "admin borra jornadas" on public.supervision_jornadas for delete to authenticated using (public.mi_rol() = 'admin');

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'supervision_jornadas') then
    alter publication supabase_realtime add table public.supervision_jornadas;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'supervision_formato') then
    alter publication supabase_realtime add table public.supervision_formato;
  end if;
end $$;

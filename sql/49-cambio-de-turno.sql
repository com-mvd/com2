-- 49 (02/12/2026): Cambio de turno (cambio-de-turno.html). Avisos importantes pendientes para que el próximo turno esté
-- en conocimiento, y tareas programadas para un día. No registra lo hecho en el turno (eso es Tareas de supervisión).
--   cambio_turno: una fila por aviso o tarea programada. Al resolverse pasa al historial (resuelto no nulo).
-- Permisos: supervisor o más arriba ve, carga y resuelve. Editar el texto, el servicio o la fecha: solo quien lo cargó
-- o el admin (lo controla el trigger). Borrar: solo el admin.
-- Se puede correr más de una vez. La tarjeta del menú va aparte (sql/50), después del push.

create table if not exists public.cambio_turno (
  id               uuid primary key default gen_random_uuid(),
  tipo             text not null check (tipo in ('aviso', 'tarea')),
  texto            text not null check (length(btrim(texto)) between 1 and 2000),
  servicio         text not null check (servicio in ('Generales', 'Gestión', 'Reclamos y Zona Limpia', 'Tareas especiales', 'Agenda', 'Bolsones')),
  fecha            date,                            -- solo tareas programadas: día en que hay que hacerla
  creado           timestamptz not null default now(),
  creado_por       uuid default auth.uid() references auth.users (id) on delete set null,
  creado_nombre    text not null default '',
  editado          timestamptz,
  resuelto         timestamptz,
  resuelto_por     uuid references auth.users (id) on delete set null,
  resuelto_nombre  text not null default '',
  check ((tipo = 'tarea') = (fecha is not null))
);
create index if not exists cambio_turno_abiertos on public.cambio_turno (creado desc) where resuelto is null;
create index if not exists cambio_turno_historial on public.cambio_turno (resuelto desc) where resuelto is not null;

-- Quién y cuándo lo pone la base, no la página (cajas_mi_nombre es de sql/16: lee perfiles con security definer)
create or replace function public.cambio_turno_antes()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  quien text := public.cajas_mi_nombre();
  hoy date := (now() at time zone 'America/Montevideo')::date;
  admin boolean := public.mi_rol() = 'admin';
begin
  if tg_op = 'INSERT' then
    new.creado := now(); new.creado_por := auth.uid(); new.creado_nombre := quien; new.editado := null;
    new.resuelto := null; new.resuelto_por := null; new.resuelto_nombre := '';
    if new.fecha < hoy then raise exception 'La fecha no puede ser anterior a hoy'; end if;
    return new;
  end if;
  new.id := old.id; new.tipo := old.tipo;
  new.creado := old.creado; new.creado_por := old.creado_por; new.creado_nombre := old.creado_nombre;
  -- Lo resuelto no se toca (solo el admin, que además es el único que borra)
  if old.resuelto is not null and not admin then raise exception 'Ya está resuelto'; end if;
  if (new.texto, new.servicio, new.fecha) is distinct from (old.texto, old.servicio, old.fecha) then
    if old.creado_por is distinct from auth.uid() and not admin then
      raise exception 'Solo quien lo cargó o el admin puede editarlo';
    end if;
    -- Una tarea vencida se puede editar sin cambiarle la fecha; si se cambia, no puede quedar antes de hoy
    if new.fecha is distinct from old.fecha and new.fecha < hoy then raise exception 'La fecha no puede ser anterior a hoy'; end if;
    new.editado := now();
  else
    new.editado := old.editado;
  end if;
  if old.resuelto is null and new.resuelto is not null then
    new.resuelto := now(); new.resuelto_por := auth.uid(); new.resuelto_nombre := quien;
  else
    new.resuelto := old.resuelto; new.resuelto_por := old.resuelto_por; new.resuelto_nombre := old.resuelto_nombre;
  end if;
  return new;
end $$;
drop trigger if exists cambio_turno_antes on public.cambio_turno;
create trigger cambio_turno_antes before insert or update on public.cambio_turno
  for each row execute function public.cambio_turno_antes();

revoke all on public.cambio_turno from anon;
grant select, insert, update, delete on public.cambio_turno to authenticated;
alter table public.cambio_turno enable row level security;
drop policy if exists "supervision ve cambio turno" on public.cambio_turno;
create policy "supervision ve cambio turno" on public.cambio_turno for select to authenticated
  using (public.mi_rol() <= 'supervisor');
drop policy if exists "supervision carga cambio turno" on public.cambio_turno;
create policy "supervision carga cambio turno" on public.cambio_turno for insert to authenticated
  with check (public.mi_rol() <= 'supervisor');
drop policy if exists "supervision cambia cambio turno" on public.cambio_turno;
create policy "supervision cambia cambio turno" on public.cambio_turno for update to authenticated
  using (public.mi_rol() <= 'supervisor') with check (public.mi_rol() <= 'supervisor');
drop policy if exists "admin borra cambio turno" on public.cambio_turno;
create policy "admin borra cambio turno" on public.cambio_turno for delete to authenticated
  using (public.mi_rol() = 'admin');

-- Al instante en las otras pantallas abiertas
do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'cambio_turno') then
    alter publication supabase_realtime add table public.cambio_turno;
  end if;
end $$;

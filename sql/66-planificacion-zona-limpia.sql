-- 66 (22/12/2026): Planificación Zona Limpia (planificacion-zona-limpia.html) pasa de localStorage a Supabase.
--   zl_planificacion: las filas en curso de los 3 turnos (una fila de la tabla = una fila de acá).
--     Todos los usuarios activos (operador incluido) ven, cargan, editan y borran.
--   zl_planificacion_historial: un registro por turno finalizado (filas en jsonb). Todos ven; nadie inserta, edita
--     ni borra directo: solo lo escribe zl_finalizar_turno (historial de solo lectura, pedido del usuario).
--   zl_finalizar_turno(turno): solo supervisión (supervisor, auxiliar, sup_gral, admin). Revisa que no haya filas
--     incompletas, guarda en el historial con la fecha de hoy (Montevideo) y vacía el turno, todo junto.
--   zl_ordenar_turno(turno): ordena por empresa, circuito y contenedor (cualquier usuario activo).
-- Los datos de prueba que quedaron en los navegadores no se pasan (decisión del usuario, 22/12).
-- Se puede correr más de una vez. La tarjeta del menú ya está (sql/65, panel Auxiliar).

create table if not exists public.zl_planificacion (
  id                 uuid primary key default gen_random_uuid(),
  turno              text not null check (turno in ('MATUTINO', 'VESPERTINO', 'NOCTURNO')),
  orden              double precision not null default 0,
  circuito           text not null default '' check (length(circuito) <= 20),
  empresa            text not null default '' check (length(empresa) <= 120),
  contenedor         text not null default '' check (length(contenedor) <= 10),
  estado             text not null default '' check (estado in ('', 'En proceso', 'Completo', 'Incompleto', 'No asistio',
                       'Enviado', 'Planificado (No enviar)', 'Cargar (envía Circuitos)', 'Listo para enviar', 'No realiza',
                       'Listo para cargar (no enviar)', 'Cargado')),
  tarea              text not null default 'ZONA LIMPIA' check (tarea in ('ZONA LIMPIA', 'RECOLECCIÓN EN BARRIOS',
                       'ATENCIÓN DE RECLAMOS', 'BOLSONES', 'PARQUES Y PLAZAS', 'BASURALES', 'AGENDA DE VOLUMINOSOS',
                       'COMPOSTERAS', 'TAREAS VARIAS', 'PLAYAS', 'INTRA')),
  creado             timestamptz not null default now(),
  creado_por         uuid default auth.uid() references auth.users (id) on delete set null,
  creado_nombre      text not null default '',
  modificado         timestamptz,
  modificado_por     uuid references auth.users (id) on delete set null,
  modificado_nombre  text not null default ''
);
create index if not exists zl_planificacion_turno on public.zl_planificacion (turno, orden);

create table if not exists public.zl_planificacion_historial (
  id               uuid primary key default gen_random_uuid(),
  fecha            date not null,
  turno            text not null check (turno in ('MATUTINO', 'VESPERTINO', 'NOCTURNO')),
  filas            jsonb not null default '[]'::jsonb,
  guardado         timestamptz not null default now(),
  guardado_por     uuid references auth.users (id) on delete set null,
  guardado_nombre  text not null default ''
);
create index if not exists zl_planificacion_historial_fecha on public.zl_planificacion_historial (fecha desc, turno);

-- Quién y cuándo lo pone la base (cajas_mi_nombre es de sql/16)
create or replace function public.zl_planificacion_antes()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  quien text := coalesce(public.cajas_mi_nombre(), '');
begin
  if auth.uid() is null then return new; end if;
  if tg_op = 'INSERT' then
    new.creado := now(); new.creado_por := auth.uid(); new.creado_nombre := quien;
    new.modificado := null; new.modificado_por := null; new.modificado_nombre := '';
    return new;
  end if;
  new.id := old.id; new.turno := old.turno;
  new.creado := old.creado; new.creado_por := old.creado_por; new.creado_nombre := old.creado_nombre;
  new.modificado := now(); new.modificado_por := auth.uid(); new.modificado_nombre := quien;
  return new;
end $$;
drop trigger if exists zl_planificacion_antes on public.zl_planificacion;
create trigger zl_planificacion_antes before insert or update on public.zl_planificacion
  for each row execute function public.zl_planificacion_antes();

-- Permisos de las filas en curso: todos los activos
revoke all on public.zl_planificacion from anon;
grant select, insert, update, delete on public.zl_planificacion to authenticated;
alter table public.zl_planificacion enable row level security;
drop policy if exists "activos ven zl planificacion" on public.zl_planificacion;
create policy "activos ven zl planificacion" on public.zl_planificacion for select to authenticated
  using (public.mi_rol() is not null);
drop policy if exists "activos cargan zl planificacion" on public.zl_planificacion;
create policy "activos cargan zl planificacion" on public.zl_planificacion for insert to authenticated
  with check (public.mi_rol() is not null);
drop policy if exists "activos editan zl planificacion" on public.zl_planificacion;
create policy "activos editan zl planificacion" on public.zl_planificacion for update to authenticated
  using (public.mi_rol() is not null) with check (public.mi_rol() is not null);
drop policy if exists "activos borran zl planificacion" on public.zl_planificacion;
create policy "activos borran zl planificacion" on public.zl_planificacion for delete to authenticated
  using (public.mi_rol() is not null);

-- Historial: solo lectura para todos los activos (sin políticas de insert/update/delete = nadie escribe directo)
revoke all on public.zl_planificacion_historial from anon, authenticated;
grant select on public.zl_planificacion_historial to authenticated;
alter table public.zl_planificacion_historial enable row level security;
drop policy if exists "activos ven zl planificacion historial" on public.zl_planificacion_historial;
create policy "activos ven zl planificacion historial" on public.zl_planificacion_historial for select to authenticated
  using (public.mi_rol() is not null);

-- Finalizar turno: supervisión, todo o nada
create or replace function public.zl_finalizar_turno(p_turno text)
returns public.zl_planificacion_historial
language plpgsql security definer set search_path = public as $$
declare
  r public.zl_planificacion_historial;
  v_filas jsonb;
  v_incompletas int;
begin
  if public.mi_rol() is null or public.mi_rol() > 'supervisor' then
    raise exception 'Solo supervisión puede finalizar el turno.';
  end if;
  if p_turno not in ('MATUTINO', 'VESPERTINO', 'NOCTURNO') then
    raise exception 'Turno inválido.';
  end if;
  perform 1 from public.zl_planificacion where turno = p_turno for update;

  select count(*) into v_incompletas from public.zl_planificacion
   where turno = p_turno
     and (btrim(circuito) <> '' or btrim(empresa) <> '' or btrim(contenedor) <> '' or estado <> '')
     and (btrim(circuito) = '' or btrim(empresa) = '' or btrim(contenedor) = '' or estado = '' or tarea = '');
  if v_incompletas > 0 then raise exception 'Hay filas incompletas.'; end if;

  select coalesce(jsonb_agg(jsonb_build_object('circuito', circuito, 'empresa', empresa, 'contenedor', contenedor,
           'estado', estado, 'tarea', tarea) order by orden, creado), '[]'::jsonb)
    into v_filas
    from public.zl_planificacion
   where turno = p_turno
     and (btrim(circuito) <> '' or btrim(empresa) <> '' or btrim(contenedor) <> '' or estado <> '');
  if jsonb_array_length(v_filas) = 0 then raise exception 'No hay filas para guardar.'; end if;

  insert into public.zl_planificacion_historial (fecha, turno, filas, guardado, guardado_por, guardado_nombre)
  values ((now() at time zone 'America/Montevideo')::date, p_turno, v_filas, now(), auth.uid(),
          coalesce(public.cajas_mi_nombre(), ''))
  returning * into r;

  delete from public.zl_planificacion where turno = p_turno;
  return r;
end $$;
revoke execute on function public.zl_finalizar_turno(text) from public, anon;
grant execute on function public.zl_finalizar_turno(text) to authenticated;

-- Ordenar por empresa, circuito y contenedor (vacías al final)
create or replace function public.zl_ordenar_turno(p_turno text)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if public.mi_rol() is null then raise exception 'Sin permiso.'; end if;
  with o as (
    select id, row_number() over (order by
             (btrim(empresa) = ''), lower(empresa), lower(circuito),
             case when contenedor ~ '^\d+$' then contenedor::int end nulls last, contenedor, orden) as n
      from public.zl_planificacion where turno = p_turno)
  update public.zl_planificacion p set orden = o.n from o where p.id = o.id and p.orden is distinct from o.n;
end $$;
revoke execute on function public.zl_ordenar_turno(text) from public, anon;
grant execute on function public.zl_ordenar_turno(text) to authenticated;

-- Al instante en las otras pantallas abiertas
do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'zl_planificacion') then
    alter publication supabase_realtime add table public.zl_planificacion;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'zl_planificacion_historial') then
    alter publication supabase_realtime add table public.zl_planificacion_historial;
  end if;
end $$;

select table_name, (select count(*) from pg_publication_tables p where p.pubname='supabase_realtime' and p.tablename=t.table_name) as realtime
  from information_schema.tables t where table_schema = 'public' and table_name like 'zl_planificacion%';

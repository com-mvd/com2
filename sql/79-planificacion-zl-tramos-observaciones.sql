-- 79 (30/12/2026): Planificación Zona Limpia, a pedido: Contenedor acepta tramos ("25-55, 70-71") y columna Observaciones.
--   contenedor: de 10 a 300 caracteres (el formato lo controla la página).
--   observaciones: texto libre y opcional, hasta 500. Pasa al historial al finalizar el turno; una fila que solo tiene
--     observaciones cuenta como incompleta, así no se pierde.
--   zl_ordenar_turno: ordena por el primer contenedor del tramo.
-- Correr ANTES de publicar la página (la versión anterior sigue andando). Si se vuelve a correr sql/66, correr este después.
begin;
alter table public.zl_planificacion drop constraint if exists zl_planificacion_contenedor_check;
alter table public.zl_planificacion add constraint zl_planificacion_contenedor_check check (length(contenedor) <= 300);
alter table public.zl_planificacion add column if not exists observaciones text not null default '' check (length(observaciones) <= 500);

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
     and (btrim(circuito) <> '' or btrim(empresa) <> '' or btrim(contenedor) <> '' or estado <> '' or btrim(observaciones) <> '')
     and (btrim(circuito) = '' or btrim(empresa) = '' or btrim(contenedor) = '' or estado = '' or tarea = '');
  if v_incompletas > 0 then raise exception 'Hay filas incompletas.'; end if;

  select coalesce(jsonb_agg(jsonb_build_object('circuito', circuito, 'empresa', empresa, 'contenedor', contenedor,
           'estado', estado, 'tarea', tarea, 'observaciones', observaciones) order by orden, creado), '[]'::jsonb)
    into v_filas
    from public.zl_planificacion
   where turno = p_turno
     and (btrim(circuito) <> '' or btrim(empresa) <> '' or btrim(contenedor) <> '' or estado <> '' or btrim(observaciones) <> '');
  if jsonb_array_length(v_filas) = 0 then raise exception 'No hay filas para guardar.'; end if;

  insert into public.zl_planificacion_historial (fecha, turno, filas, guardado, guardado_por, guardado_nombre)
  values ((now() at time zone 'America/Montevideo')::date, p_turno, v_filas, now(), auth.uid(),
          coalesce(public.cajas_mi_nombre(), ''))
  returning * into r;

  delete from public.zl_planificacion where turno = p_turno;
  return r;
end $$;

create or replace function public.zl_ordenar_turno(p_turno text)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if public.mi_rol() is null then raise exception 'Sin permiso.'; end if;
  with o as (
    select id, row_number() over (order by
             (btrim(empresa) = ''), lower(empresa), lower(circuito),
             substring(contenedor from '^\d+')::numeric nulls last, contenedor, orden) as n
      from public.zl_planificacion where turno = p_turno)
  update public.zl_planificacion p set orden = o.n from o where p.id = o.id and p.orden is distinct from o.n;
end $$;

commit;

select column_name, data_type from information_schema.columns
 where table_schema = 'public' and table_name = 'zl_planificacion' and column_name in ('contenedor', 'observaciones');

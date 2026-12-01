-- 47 (01/12/2026): Reclamos Coordinación, la foto pasa a ser opcional al cargar un reclamo (a pedido).
-- Para resolverlo la foto final sigue siendo obligatoria (check de sql/21: estado <> 'resuelto' or foto_resuelto <> '').
-- Se cambia el check sin nombre de sql/21 (foto, servicio, solicitante y grupo) por uno sin la foto. Se puede correr más de una vez.

do $$
declare c text;
begin
  for c in select conname from pg_constraint
           where conrelid = 'public.reclamos_coordinacion'::regclass and contype = 'c'
             and pg_get_constraintdef(oid) like '%(foto <>%'
  loop
    execute format('alter table public.reclamos_coordinacion drop constraint %I', c);
  end loop;
end $$;

alter table public.reclamos_coordinacion drop constraint if exists reclamos_coordinacion_datos;
alter table public.reclamos_coordinacion add constraint reclamos_coordinacion_datos
  check (servicio <> '' and solicitante <> '' and grupo <> '');

-- Control: tiene que quedar el de la foto final y el nuevo de datos
select conname, pg_get_constraintdef(oid) from pg_constraint
where conrelid = 'public.reclamos_coordinacion'::regclass and contype = 'c' order by 1;

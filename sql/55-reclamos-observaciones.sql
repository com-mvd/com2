-- 55 (09/12/2026): Reclamos Coordinación, campo Observaciones (texto libre, a pedido).
-- Se escribe en la ficha desde que el reclamo existe (sin asignar, asignado o resuelto); lo puede escribir el operador
-- (el trigger de sql/26 solo le bloquea los datos del reclamo y Respondido, no esta columna).
-- No es obs_resuelto (sql/21): esa se borra al reabrir; Observaciones se mantiene. Se puede correr más de una vez.

alter table public.reclamos_coordinacion add column if not exists observaciones text not null default '';

alter table public.reclamos_coordinacion drop constraint if exists reclamos_coordinacion_observaciones;
alter table public.reclamos_coordinacion add constraint reclamos_coordinacion_observaciones
  check (length(observaciones) <= 1000);

-- Control: tiene que aparecer la columna
select column_name, data_type, column_default from information_schema.columns
where table_schema = 'public' and table_name = 'reclamos_coordinacion' and column_name = 'observaciones';

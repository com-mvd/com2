-- 71 (28/12/2026): Agendas para llamar (agendas-llamar.html), campos obligatorios y borrado del historial.
--   Alta: número, dirección y motivo no pueden ir vacíos (la fecha ya es not null en sql/62).
--   Cierre (RESUELTA): tiene que tener resolución (comentarios), fecha de llamada y quién la cerró (operador).
--   Borrar: solo admin (antes, sql/62: Sup Gral o admin) y solo las cerradas.
-- "not valid": las filas de antes quedan como están (hay una de prueba cerrada sin resolución); se controla de acá en más.
-- Se puede correr más de una vez.
begin;

alter table public.agendas_llamar drop constraint if exists agendas_llamar_alta_completa;
alter table public.agendas_llamar add constraint agendas_llamar_alta_completa
  check (numero ~ '\S' and direccion ~ '\S' and motivo ~ '\S') not valid;

alter table public.agendas_llamar drop constraint if exists agendas_llamar_cierre_completo;
alter table public.agendas_llamar add constraint agendas_llamar_cierre_completo
  check (estado <> 'RESUELTA' or (comentarios ~ '\S' and fecha_llamada is not null and operador ~ '\S')) not valid;

drop policy if exists "sup gral borra agendas llamar" on public.agendas_llamar;
drop policy if exists "admin borra agendas llamar" on public.agendas_llamar;
create policy "admin borra agendas llamar" on public.agendas_llamar for delete to authenticated
  using (public.mi_rol() = 'admin' and estado = 'RESUELTA');

commit;

select conname, convalidated from pg_constraint where conrelid = 'public.agendas_llamar'::regclass
  and conname in ('agendas_llamar_alta_completa', 'agendas_llamar_cierre_completo');
select policyname, cmd, qual from pg_policies where tablename = 'agendas_llamar';

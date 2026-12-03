-- 54 (03/12/2026, a pedido): los operadores también leen la planilla del Semáforo de Zona Limpia, para ver los circuitos
-- por turno (botones Matutino, Vespertino y Nocturno) en Reclamos Coordinación (assets/capa-circuitos.js).
-- Solo lectura: editar sigue siendo de auxiliar o superior (sql/31). La regla de supervisión (sql/31) queda igual.
-- Orden del tipo rol: admin < sup_gral < auxiliar < supervisor < operador, así que "<= 'operador'" = todos los roles.
-- Se puede correr más de una vez.

drop policy if exists "operadores leen planilla del semaforo" on public.zona_limpia_semaforo_planilla;
create policy "operadores leen planilla del semaforo" on public.zona_limpia_semaforo_planilla
  for select to authenticated using (
    (select public.mi_rol()) <= 'operador'
    and exists (select 1 from public.perfiles where id = (select auth.uid()) and not debe_cambiar_clave)
  );

select policyname, cmd from pg_policies where tablename = 'zona_limpia_semaforo_planilla' order by cmd, policyname;

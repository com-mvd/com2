-- 53 (03/12/2026, a pedido): la tabla de Recursos del Asignador de Zona Limpia la edita solo Sup Gral (y admin).
-- Antes (sql/35) la editaban auxiliar, sup_gral y admin. El plan del día (GOL) y el Semáforo no cambian.
-- Orden del tipo rol: admin < sup_gral < auxiliar < supervisor < operador, así que "<= 'sup_gral'" = admin y sup_gral.
-- Se puede correr más de una vez.

drop policy if exists "auxiliares y superiores crean recursos del asignador" on public.zona_limpia_asignador_recursos;
drop policy if exists "sup gral crea recursos del asignador" on public.zona_limpia_asignador_recursos;
create policy "sup gral crea recursos del asignador" on public.zona_limpia_asignador_recursos
  for insert to authenticated with check (
    (select public.mi_rol()) <= 'sup_gral'
    and exists (select 1 from public.perfiles where id = (select auth.uid()) and not debe_cambiar_clave)
  );

drop policy if exists "auxiliares y superiores editan recursos del asignador" on public.zona_limpia_asignador_recursos;
drop policy if exists "sup gral edita recursos del asignador" on public.zona_limpia_asignador_recursos;
create policy "sup gral edita recursos del asignador" on public.zona_limpia_asignador_recursos
  for update to authenticated
  using (
    (select public.mi_rol()) <= 'sup_gral'
    and exists (select 1 from public.perfiles where id = (select auth.uid()) and not debe_cambiar_clave)
  )
  with check (
    (select public.mi_rol()) <= 'sup_gral'
    and exists (select 1 from public.perfiles where id = (select auth.uid()) and not debe_cambiar_clave)
  );

select policyname, cmd from pg_policies where tablename = 'zona_limpia_asignador_recursos' order by cmd;

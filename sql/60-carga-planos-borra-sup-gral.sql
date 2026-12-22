-- 60 (22/12/2026, a pedido): en Carga Manual y Cierre de Planos borran Sup Gral y admin.
-- Antes (sql/29) borraba solo admin.
-- Orden del tipo rol: admin < sup_gral < auxiliar < supervisor < operador, así que "<= 'sup_gral'" = admin y sup_gral.
-- Se puede correr más de una vez.
begin;

drop policy if exists "admin borra cargas municipales" on public.zona_limpia_municipal_cargas;
drop policy if exists "sup gral borra cargas municipales" on public.zona_limpia_municipal_cargas;
create policy "sup gral borra cargas municipales" on public.zona_limpia_municipal_cargas
  for delete to authenticated using (
    (select public.mi_rol()) <= 'sup_gral'
    and exists (
      select 1 from public.perfiles where id = (select auth.uid()) and not debe_cambiar_clave
    )
  );

commit;

select policyname, cmd from pg_policies where tablename = 'zona_limpia_municipal_cargas' order by cmd;

begin;

-- "Carga Zona Limpia Municipal" pasa a llamarse "Carga Manual y Cierre de Planos".
-- Suma el programa de cada carga y la marca "Plano cerrado?".
-- Las cargas anteriores quedan sin programa y con el plano sin cerrar.

alter table public.zona_limpia_municipal_cargas
  add column if not exists programa text,
  add column if not exists plano_cerrado boolean not null default false;

alter table public.zona_limpia_municipal_cargas
  drop constraint if exists cargas_municipales_programa_valido;
alter table public.zona_limpia_municipal_cargas
  add constraint cargas_municipales_programa_valido
    check (programa is null or programa in ('Fideicomiso', 'Región Este', 'Barrio Limpio'));

grant insert (programa, plano_cerrado) on public.zona_limpia_municipal_cargas to authenticated;
grant update (plano_cerrado) on public.zona_limpia_municipal_cargas to authenticated;

drop policy if exists "supervision cierra planos municipales" on public.zona_limpia_municipal_cargas;
create policy "supervision cierra planos municipales" on public.zona_limpia_municipal_cargas
  for update to authenticated
  using (
    (select public.mi_rol()) <= 'supervisor'
    and exists (
      select 1 from public.perfiles where id = (select auth.uid()) and not debe_cambiar_clave
    )
  )
  with check (
    (select public.mi_rol()) <= 'supervisor'
    and exists (
      select 1 from public.perfiles where id = (select auth.uid()) and not debe_cambiar_clave
    )
  );

update public.secciones
  set nombre = 'Carga Manual y Cierre de Planos'
  where id = 'carga-zona-limpia-municipal';

commit;

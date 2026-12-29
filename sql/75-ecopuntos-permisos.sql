-- 75 (29/12/2026): Ecopuntos (ecopuntos.html): permisos por apartado y descarga obligatoria para cerrar.
--   Jornada HOY: todos los usuarios activos hacen todo, incluido reabrir la jornada del mismo día (antes, solo admin).
--   Historial de vaciados: solo admin edita o elimina (ya estaba en sql/74; no cambia).
--   Base de datos de edificios: todos la ven; agregar, editar y dar de baja, solo admin (antes, supervisión).
--   Cerrar jornada: todo lugar con vaciados necesita una descarga de ese día a la misma hora o después.
--   Planta "No descarga": el camión se retira cargado. El historial la completa con la próxima descarga real.
-- Necesita sql/74. Se puede correr más de una vez.

drop policy if exists "supervision crea ecopuntos" on public.ecopuntos;
drop policy if exists "admin crea ecopuntos" on public.ecopuntos;
create policy "admin crea ecopuntos" on public.ecopuntos for insert to authenticated with check (public.mi_rol() = 'admin');
drop policy if exists "supervision edita ecopuntos" on public.ecopuntos;
drop policy if exists "admin edita ecopuntos" on public.ecopuntos;
create policy "admin edita ecopuntos" on public.ecopuntos for update to authenticated
  using (public.mi_rol() = 'admin') with check (public.mi_rol() = 'admin');

alter table public.ecopuntos_descargas drop constraint if exists ecopuntos_descargas_planta_check;
alter table public.ecopuntos_descargas add constraint ecopuntos_descargas_planta_check
  check (planta in ('La Paloma', 'Burgues', 'Durán', 'Géminis', 'Usina 5 bis', 'No descarga'));

create or replace function public.ecopuntos_jornadas_antes()
returns trigger language plpgsql security definer set search_path = public as $$
declare faltan integer;
begin
  if tg_op = 'INSERT' then
    new.fecha := (now() at time zone 'America/Montevideo')::date;
    if exists (select 1 from public.ecopuntos_jornadas where fecha = new.fecha) then
      raise exception 'La jornada de hoy ya está creada';
    end if;
    if exists (select 1 from public.ecopuntos_jornadas where cerrada is null) then
      raise exception 'Hay una jornada sin cerrar';
    end if;
    new.creado := now(); new.creado_por := auth.uid(); new.creado_nombre := public.cajas_mi_nombre();
    new.cerrada := null; new.cerrada_por := null; new.cerrada_nombre := '';
    return new;
  end if;
  new.fecha := old.fecha; new.creado := old.creado; new.creado_por := old.creado_por; new.creado_nombre := old.creado_nombre;
  if old.cerrada is null and new.cerrada is not null then
    select count(*) into faltan from public.ecopuntos_gestiones
      where fecha = old.fecha and hora is not null
        and (resultado = '' or (resultado = 'Vaciado' and vaciados is null));
    if faltan > 0 then raise exception 'Faltan completar % lugares', faltan; end if;
    select count(*) into faltan from public.ecopuntos_gestiones g
      where g.fecha = old.fecha and g.hora is not null and g.vaciados > 0
        and not exists (select 1 from public.ecopuntos_descargas d where d.fecha = g.fecha and d.hora >= g.hora);
    if faltan > 0 then raise exception 'Falta la descarga de % lugares. Si el camión se retiró cargado, agregá "No descarga"', faltan; end if;
    new.cerrada := now(); new.cerrada_por := auth.uid(); new.cerrada_nombre := public.cajas_mi_nombre();
  elsif old.cerrada is not null and new.cerrada is null then
    if auth.uid() is not null and public.mi_rol() is distinct from 'admin' and old.fecha <> (now() at time zone 'America/Montevideo')::date then
      raise exception 'Solo un admin puede reabrir una jornada de otro día';
    end if;
    if exists (select 1 from public.ecopuntos_jornadas where cerrada is null) then
      raise exception 'Hay una jornada sin cerrar';
    end if;
    new.cerrada_por := null; new.cerrada_nombre := '';
  else
    new.cerrada := old.cerrada; new.cerrada_por := old.cerrada_por; new.cerrada_nombre := old.cerrada_nombre;
  end if;
  return new;
end $$;

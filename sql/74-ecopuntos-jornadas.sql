-- 74 (29/12/2026): Ecopuntos (ecopuntos.html): jornadas que se crean y se cierran, descargas en planta y enlace de ubicación.
--   ecopuntos_jornadas: una por día. Solo puede haber una abierta. La crea y la cierra cualquier usuario activo; la reabre un admin.
--   ecopuntos_descargas: una fila por descarga (planta y hora), varias por día. El historial las cruza por hora con los vaciados.
--   ecopuntos.enlace: enlace largo de Google Maps de cada lugar ('' = falta cargarlo).
-- Permisos: operador y supervisión cargan solo en la jornada abierta. Lo ya cerrado lo corrige o elimina solo un admin.
-- Necesita sql/69. Se puede correr más de una vez. Correrlo justo antes de publicar la página: la versión anterior no crea jornadas.

alter table public.ecopuntos add column if not exists enlace text not null default '';
alter table public.ecopuntos drop constraint if exists ecopuntos_enlace_check;
alter table public.ecopuntos add constraint ecopuntos_enlace_check
  check (enlace = '' or (length(enlace) <= 2000 and enlace ~ '^https://(www\.|maps\.)?google\.com(\.uy)?/maps([/?]|$)'));

-- Resultado: Vaciado o No se pudo vaciar. "No hacía falta" pasa a ser Vaciado con 0. Los vaciados van de a medio (1,5 de 3).
alter table public.ecopuntos_gestiones alter column vaciados type numeric(4,1);
alter table public.ecopuntos_gestiones drop constraint if exists ecopuntos_gestiones_medios_check;
alter table public.ecopuntos_gestiones add constraint ecopuntos_gestiones_medios_check check (vaciados * 2 = trunc(vaciados * 2));
alter table public.ecopuntos_gestiones drop constraint if exists ecopuntos_gestiones_resultado_check;
alter table public.ecopuntos_gestiones add constraint ecopuntos_gestiones_resultado_check
  check (resultado in ('', 'Vaciado', 'No se pudo vaciar'));

create table if not exists public.ecopuntos_jornadas (
  fecha           date primary key,
  creado          timestamptz not null default now(),
  creado_por      uuid references auth.users (id) on delete set null,
  creado_nombre   text not null default '',
  cerrada         timestamptz,                      -- null = abierta
  cerrada_por     uuid references auth.users (id) on delete set null,
  cerrada_nombre  text not null default ''
);
create unique index if not exists ecopuntos_jornadas_una_abierta on public.ecopuntos_jornadas ((true)) where cerrada is null;

create table if not exists public.ecopuntos_descargas (
  id                 uuid primary key default gen_random_uuid(),
  fecha              date not null,
  hora               time not null,
  planta             text not null check (planta in ('La Paloma', 'Burgues', 'Durán', 'Géminis', 'Usina 5 bis')),
  creado             timestamptz not null default now(),
  creado_por         uuid references auth.users (id) on delete set null,
  creado_nombre      text not null default '',
  modificado         timestamptz,
  modificado_por     uuid references auth.users (id) on delete set null,
  modificado_nombre  text not null default ''
);
create index if not exists ecopuntos_descargas_fecha on public.ecopuntos_descargas (fecha desc);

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
    new.cerrada := now(); new.cerrada_por := auth.uid(); new.cerrada_nombre := public.cajas_mi_nombre();
  elsif old.cerrada is not null and new.cerrada is null then
    if auth.uid() is not null and public.mi_rol() is distinct from 'admin' then
      raise exception 'Solo un admin puede reabrir la jornada';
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
drop trigger if exists ecopuntos_jornadas_antes on public.ecopuntos_jornadas;
create trigger ecopuntos_jornadas_antes before insert or update on public.ecopuntos_jornadas
  for each row execute function public.ecopuntos_jornadas_antes();

-- true = abierta. Si no lo está, solo deja seguir a un admin. Traba la fila para que no se cierre en el medio de un guardado.
create or replace function public.ecopuntos_exige_abierta(f date)
returns boolean language plpgsql volatile security definer set search_path = public as $$
declare abierta boolean;
begin
  select cerrada is null into abierta from public.ecopuntos_jornadas where fecha = f for share;
  if abierta is not true and auth.uid() is not null and public.mi_rol() is distinct from 'admin' then
    raise exception 'La jornada de ese día no está abierta';
  end if;
  return coalesce(abierta, false);
end $$;
revoke execute on function public.ecopuntos_exige_abierta(date) from public, anon, authenticated;

create or replace function public.ecopuntos_gestiones_antes()
returns trigger language plpgsql security definer set search_path = public as $$
declare abierta boolean;
begin
  if tg_op = 'INSERT' then
    select cantidad into new.total from public.ecopuntos where id = new.ecopunto_id;
    new.creado := now(); new.creado_por := auth.uid(); new.creado_nombre := public.cajas_mi_nombre();
    new.modificado := null; new.modificado_por := null; new.modificado_nombre := '';
  else
    new.id := old.id; new.ecopunto_id := old.ecopunto_id; new.fecha := old.fecha; new.total := old.total;
    new.creado := old.creado; new.creado_por := old.creado_por; new.creado_nombre := old.creado_nombre;
    new.modificado := now(); new.modificado_por := auth.uid(); new.modificado_nombre := public.cajas_mi_nombre();
  end if;
  if new.fecha > (now() at time zone 'America/Montevideo')::date then
    raise exception 'La fecha no puede ser futura';
  end if;
  abierta := public.ecopuntos_exige_abierta(new.fecha);
  -- Lo retirado y el destino solo valen si se vació
  if new.resultado <> 'Vaciado' then new.vaciados := null; new.destino := ''; end if;
  if new.vaciados > new.total then
    raise exception 'En ese lugar hay % ecopuntos', new.total;
  end if;
  if not abierta and (new.hora is null or new.resultado = '' or (new.resultado = 'Vaciado' and new.vaciados is null)) then
    raise exception 'Falta completar la hora, el resultado o los vaciados';
  end if;
  return new;
end $$;

create or replace function public.ecopuntos_descargas_antes()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    perform public.ecopuntos_exige_abierta(old.fecha);
    return old;
  end if;
  if tg_op = 'INSERT' then
    new.creado := now(); new.creado_por := auth.uid(); new.creado_nombre := public.cajas_mi_nombre();
    new.modificado := null; new.modificado_por := null; new.modificado_nombre := '';
  else
    new.id := old.id; new.fecha := old.fecha;
    new.creado := old.creado; new.creado_por := old.creado_por; new.creado_nombre := old.creado_nombre;
    new.modificado := now(); new.modificado_por := auth.uid(); new.modificado_nombre := public.cajas_mi_nombre();
  end if;
  perform public.ecopuntos_exige_abierta(new.fecha);
  return new;
end $$;
drop trigger if exists ecopuntos_descargas_antes on public.ecopuntos_descargas;
create trigger ecopuntos_descargas_antes before insert or update or delete on public.ecopuntos_descargas
  for each row execute function public.ecopuntos_descargas_antes();

revoke all on public.ecopuntos_jornadas, public.ecopuntos_descargas from anon, authenticated;
grant select, insert, update on public.ecopuntos_jornadas to authenticated;
grant select, insert, update, delete on public.ecopuntos_descargas to authenticated;
alter table public.ecopuntos_jornadas enable row level security;
alter table public.ecopuntos_descargas enable row level security;

drop policy if exists "activos ven jornadas ecopuntos" on public.ecopuntos_jornadas;
create policy "activos ven jornadas ecopuntos" on public.ecopuntos_jornadas for select to authenticated using (public.mi_rol() is not null);
drop policy if exists "activos crean jornadas ecopuntos" on public.ecopuntos_jornadas;
create policy "activos crean jornadas ecopuntos" on public.ecopuntos_jornadas for insert to authenticated with check (public.mi_rol() is not null);
drop policy if exists "activos cierran jornadas ecopuntos" on public.ecopuntos_jornadas;
create policy "activos cierran jornadas ecopuntos" on public.ecopuntos_jornadas for update to authenticated
  using (public.mi_rol() is not null) with check (public.mi_rol() is not null);

drop policy if exists "activos ven descargas ecopuntos" on public.ecopuntos_descargas;
create policy "activos ven descargas ecopuntos" on public.ecopuntos_descargas for select to authenticated using (public.mi_rol() is not null);
drop policy if exists "activos cargan descargas ecopuntos" on public.ecopuntos_descargas;
create policy "activos cargan descargas ecopuntos" on public.ecopuntos_descargas for insert to authenticated with check (public.mi_rol() is not null);
drop policy if exists "activos editan descargas ecopuntos" on public.ecopuntos_descargas;
create policy "activos editan descargas ecopuntos" on public.ecopuntos_descargas for update to authenticated
  using (public.mi_rol() is not null) with check (public.mi_rol() is not null);
drop policy if exists "activos borran descargas ecopuntos" on public.ecopuntos_descargas;
create policy "activos borran descargas ecopuntos" on public.ecopuntos_descargas for delete to authenticated using (public.mi_rol() is not null);

-- Eliminar del historial: antes supervisión, ahora solo admin
drop policy if exists "supervision borra gestiones ecopuntos" on public.ecopuntos_gestiones;
drop policy if exists "admin borra gestiones ecopuntos" on public.ecopuntos_gestiones;
create policy "admin borra gestiones ecopuntos" on public.ecopuntos_gestiones for delete to authenticated using (public.mi_rol() = 'admin');

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'ecopuntos_jornadas') then
    alter publication supabase_realtime add table public.ecopuntos_jornadas;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'ecopuntos_descargas') then
    alter publication supabase_realtime add table public.ecopuntos_descargas;
  end if;
end $$;

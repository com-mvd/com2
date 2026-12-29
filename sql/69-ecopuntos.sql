-- 69 (28/12/2026): Ecopuntos (ecopuntos.html). Lugares con ecopuntos ya instalados y registro diario de lo que se hizo en cada uno.
--   ecopuntos: un lugar por fila (sale de la hoja "YA INSTALADOS" de la planilla de ubicaciones).
--   ecopuntos_gestiones: una fila por lugar y día. hora = "Realizado" (a qué hora se pasó); sin hora, no se pasó.
-- Permisos: todos los usuarios activos ven y cargan gestiones (operador incluido). Los lugares los cambia supervisión.
--   Las gestiones no se borran desde la página salvo supervisión; para corregir se edita la fila.
-- Los lugares tienen contactos (nombres y teléfonos): NO van en este archivo, porque el repo es público. Se cargan aparte
-- con Desktop/IA/ecopuntos-com2/privado (en la PC del COM, no se sube).
-- Se puede correr más de una vez. La tarjeta del menú va aparte (sql/70), después del push.

create table if not exists public.ecopuntos (
  id                 uuid primary key default gen_random_uuid(),
  municipio          text not null check (municipio in ('A', 'B', 'C', 'CH', 'D', 'E', 'F', 'G')),
  lugar              text not null check (btrim(lugar) <> '' and length(lugar) <= 200),
  direccion          text not null default '' check (length(direccion) <= 300),
  cantidad           integer not null default 1 check (cantidad between 1 and 50),
  cerrado            boolean,                       -- null = la planilla no lo dice
  horario            text not null default '' check (length(horario) <= 200),
  contacto           text not null default '' check (length(contacto) <= 300),
  notas              text not null default '' check (length(notas) <= 1000),
  activo             boolean not null default true,
  creado             timestamptz not null default now(),
  creado_nombre      text not null default '',
  modificado         timestamptz,
  modificado_nombre  text not null default ''
);

create table if not exists public.ecopuntos_gestiones (
  id                 uuid primary key default gen_random_uuid(),
  ecopunto_id        uuid not null references public.ecopuntos (id) on delete restrict,
  fecha              date not null,
  hora               time,
  resultado          text not null default '' check (resultado in ('', 'Vaciado', 'No se pudo vaciar', 'No hacía falta')),
  transportista      text not null default '' check (length(transportista) <= 120),
  vaciados           integer check (vaciados >= 0),
  total              integer not null default 1,    -- ecopuntos que había en el lugar ese día (lo pone la base)
  destino            text not null default '' check (destino in ('', 'La Paloma', 'Burgues', 'Durán', 'Géminis', 'Usina 5 bis')),
  observaciones      text not null default '' check (length(observaciones) <= 1000),
  creado             timestamptz not null default now(),
  creado_por         uuid references auth.users (id) on delete set null,
  creado_nombre      text not null default '',
  modificado         timestamptz,
  modificado_por     uuid references auth.users (id) on delete set null,
  modificado_nombre  text not null default '',
  unique (ecopunto_id, fecha)
);
create index if not exists ecopuntos_gestiones_fecha on public.ecopuntos_gestiones (fecha desc);

create or replace function public.ecopuntos_antes()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;
  if tg_op = 'INSERT' then
    new.creado := now(); new.creado_nombre := public.cajas_mi_nombre(); new.modificado := null; new.modificado_nombre := '';
  else
    new.id := old.id; new.creado := old.creado; new.creado_nombre := old.creado_nombre;
    new.modificado := now(); new.modificado_nombre := public.cajas_mi_nombre();
  end if;
  return new;
end $$;
drop trigger if exists ecopuntos_antes on public.ecopuntos;
create trigger ecopuntos_antes before insert or update on public.ecopuntos
  for each row execute function public.ecopuntos_antes();

create or replace function public.ecopuntos_gestiones_antes()
returns trigger language plpgsql security definer set search_path = public as $$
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
  -- Lo retirado y el destino solo valen si se vació
  if new.resultado <> 'Vaciado' then new.vaciados := null; new.destino := ''; end if;
  if new.vaciados > new.total then
    raise exception 'En ese lugar hay % ecopuntos', new.total;
  end if;
  return new;
end $$;
drop trigger if exists ecopuntos_gestiones_antes on public.ecopuntos_gestiones;
create trigger ecopuntos_gestiones_antes before insert or update on public.ecopuntos_gestiones
  for each row execute function public.ecopuntos_gestiones_antes();

revoke all on public.ecopuntos, public.ecopuntos_gestiones from anon;
grant select, insert, update on public.ecopuntos to authenticated;
grant select, insert, update, delete on public.ecopuntos_gestiones to authenticated;
alter table public.ecopuntos enable row level security;
alter table public.ecopuntos_gestiones enable row level security;

drop policy if exists "activos ven ecopuntos" on public.ecopuntos;
create policy "activos ven ecopuntos" on public.ecopuntos for select to authenticated using (public.mi_rol() is not null);
drop policy if exists "supervision crea ecopuntos" on public.ecopuntos;
create policy "supervision crea ecopuntos" on public.ecopuntos for insert to authenticated with check (public.mi_rol() <= 'supervisor');
drop policy if exists "supervision edita ecopuntos" on public.ecopuntos;
create policy "supervision edita ecopuntos" on public.ecopuntos for update to authenticated
  using (public.mi_rol() <= 'supervisor') with check (public.mi_rol() <= 'supervisor');

drop policy if exists "activos ven gestiones ecopuntos" on public.ecopuntos_gestiones;
create policy "activos ven gestiones ecopuntos" on public.ecopuntos_gestiones for select to authenticated using (public.mi_rol() is not null);
drop policy if exists "activos cargan gestiones ecopuntos" on public.ecopuntos_gestiones;
create policy "activos cargan gestiones ecopuntos" on public.ecopuntos_gestiones for insert to authenticated with check (public.mi_rol() is not null);
drop policy if exists "activos editan gestiones ecopuntos" on public.ecopuntos_gestiones;
create policy "activos editan gestiones ecopuntos" on public.ecopuntos_gestiones for update to authenticated
  using (public.mi_rol() is not null) with check (public.mi_rol() is not null);
drop policy if exists "supervision borra gestiones ecopuntos" on public.ecopuntos_gestiones;
create policy "supervision borra gestiones ecopuntos" on public.ecopuntos_gestiones for delete to authenticated using (public.mi_rol() <= 'supervisor');

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'ecopuntos') then
    alter publication supabase_realtime add table public.ecopuntos;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'ecopuntos_gestiones') then
    alter publication supabase_realtime add table public.ecopuntos_gestiones;
  end if;
end $$;

-- 62 (22/12/2026): Agendas para llamar (agendas-llamar.html). Reemplaza la planilla "Agendas para llamar 2025-2026":
-- sus dos hojas en uso ("PARA LLAMAR - actual" y "AGENDAS SIN CONFIRMAR") son la columna lista.
--   agendas_llamar: una fila por agenda a llamar. Los nombres de las columnas siguen a la planilla:
--   FECHA, NÚMERO, DIRECCIÓN, ESTADO, MOTIVO (en Sin confirmar: COMENTARIO), OPERADOR, FECHA LLAMADA,
--   GESTION REALIZADA, COMENTARIOS (en Sin confirmar: COMENTARIO GESTION).
-- Permisos: todos los usuarios activos de COM 2 (operador incluido) ven, cargan y editan. Borrar: Sup Gral o admin.
-- Quién cargó y quién tocó por última vez lo pone la base. Los datos de la planilla (teléfonos y direcciones) NO van
-- en el repo: se cargan aparte con el archivo local de Desktop/IA/agendas-llamar-datos.
-- Se puede correr más de una vez. La tarjeta del menú va aparte (sql/64), después del push.

create table if not exists public.agendas_llamar (
  id                 uuid primary key default gen_random_uuid(),
  lista              text not null default 'llamar' check (lista in ('llamar', 'sin_confirmar')),
  fecha              date not null default ((now() at time zone 'America/Montevideo')::date),
  numero             text not null default '' check (length(numero) <= 60),
  direccion          text not null default '' check (length(direccion) <= 300),
  estado             text not null default 'PENDIENTE A LLAMAR'
                     check (estado in ('PENDIENTE A LLAMAR', 'LLAMAR DE NUEVO', 'LLAMADA REALIZADA', 'RESUELTA')),
  motivo             text not null default '' check (length(motivo) <= 2000),
  operador           text not null default '' check (length(operador) <= 120),
  fecha_llamada      date,
  gestion            text not null default '' check (gestion in ('', 'Se ofrece nueva fecha', 'CONFIRMADA', 'SE RETOMA EL CHAT',
                       'Reactivamos chat', 'Cerrada en el COM', 'Se le explican las condiciones', 'No atiende',
                       'Quedamos en volver a llamar', 'Le pedimos al vecino que se reagende', 'SIN CONFIRMAR', 'CANCELADA S/C')),
  comentarios        text not null default '' check (length(comentarios) <= 2000),
  creado             timestamptz not null default now(),
  creado_por         uuid default auth.uid() references auth.users (id) on delete set null,
  creado_nombre      text not null default '',
  modificado         timestamptz,
  modificado_por     uuid references auth.users (id) on delete set null,
  modificado_nombre  text not null default ''
);
create index if not exists agendas_llamar_lista on public.agendas_llamar (lista, fecha desc, creado desc);
create index if not exists agendas_llamar_abiertas on public.agendas_llamar (lista) where estado <> 'RESUELTA';

-- Quién y cuándo lo pone la base (cajas_mi_nombre es de sql/16). Sin sesión (SQL Editor, carga de la planilla)
-- se respeta lo que venga, para poder pasar la historia con sus fechas.
create or replace function public.agendas_llamar_antes()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  quien text := coalesce(public.cajas_mi_nombre(), '');
begin
  if auth.uid() is null then return new; end if;
  if tg_op = 'INSERT' then
    new.creado := now(); new.creado_por := auth.uid(); new.creado_nombre := quien;
    new.modificado := null; new.modificado_por := null; new.modificado_nombre := '';
    return new;
  end if;
  new.id := old.id;
  new.creado := old.creado; new.creado_por := old.creado_por; new.creado_nombre := old.creado_nombre;
  new.modificado := now(); new.modificado_por := auth.uid(); new.modificado_nombre := quien;
  return new;
end $$;
drop trigger if exists agendas_llamar_antes on public.agendas_llamar;
create trigger agendas_llamar_antes before insert or update on public.agendas_llamar
  for each row execute function public.agendas_llamar_antes();

revoke all on public.agendas_llamar from anon;
grant select, insert, update, delete on public.agendas_llamar to authenticated;
alter table public.agendas_llamar enable row level security;
drop policy if exists "activos ven agendas llamar" on public.agendas_llamar;
create policy "activos ven agendas llamar" on public.agendas_llamar for select to authenticated
  using (public.mi_rol() is not null);
drop policy if exists "activos cargan agendas llamar" on public.agendas_llamar;
create policy "activos cargan agendas llamar" on public.agendas_llamar for insert to authenticated
  with check (public.mi_rol() is not null);
drop policy if exists "activos editan agendas llamar" on public.agendas_llamar;
create policy "activos editan agendas llamar" on public.agendas_llamar for update to authenticated
  using (public.mi_rol() is not null) with check (public.mi_rol() is not null);
drop policy if exists "sup gral borra agendas llamar" on public.agendas_llamar;
create policy "sup gral borra agendas llamar" on public.agendas_llamar for delete to authenticated
  using (public.mi_rol() <= 'sup_gral');

-- Al instante en las otras pantallas abiertas
do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'agendas_llamar') then
    alter publication supabase_realtime add table public.agendas_llamar;
  end if;
end $$;

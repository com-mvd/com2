-- 61 (22/12/2026, a pedido): Carga Manual y Cierre de Planos puede cargar tramos desde el PDF del recorrido (solo Fideicomiso).
-- Cada tramo del PDF es una fila; guardan el N° de viaje y la matrícula del PDF (las cargas a mano quedan sin viaje).
-- Un viaje se sube una sola vez: la página lo controla antes de subir; el índice hace rápida esa consulta.
-- No se guarda el chofer (dato personal).
-- Se puede correr más de una vez.
begin;

alter table public.zona_limpia_municipal_cargas
  add column if not exists viaje integer,
  add column if not exists matricula text;

alter table public.zona_limpia_municipal_cargas
  drop constraint if exists cargas_municipales_viaje_valido;
alter table public.zona_limpia_municipal_cargas
  add constraint cargas_municipales_viaje_valido
    check (viaje is null or viaje > 0);

alter table public.zona_limpia_municipal_cargas
  drop constraint if exists cargas_municipales_matricula_valida;
alter table public.zona_limpia_municipal_cargas
  add constraint cargas_municipales_matricula_valida
    check (matricula is null or (matricula = upper(btrim(matricula)) and char_length(matricula) between 1 and 20));

create index if not exists zona_limpia_municipal_cargas_viaje
  on public.zona_limpia_municipal_cargas (viaje) where viaje is not null;

grant insert (viaje, matricula) on public.zona_limpia_municipal_cargas to authenticated;

commit;

select column_name, data_type from information_schema.columns
 where table_name = 'zona_limpia_municipal_cargas' and column_name in ('viaje', 'matricula');

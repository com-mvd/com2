-- 76 (29/12/2026): Ecopuntos (ecopuntos.html): orden de recorrido de la jornada, compartido entre todos los usuarios.
--   orden = lista de ids de lugares acomodada a mano. null = orden inicial: arriba los que hace más tiempo que no se vacían.
--   La cambia cualquier usuario activo (los permisos de la tabla son los de sql/74).
-- Necesita sql/74. Se puede correr más de una vez. Correrlo antes de publicar la página.

alter table public.ecopuntos_jornadas add column if not exists orden jsonb;
alter table public.ecopuntos_jornadas drop constraint if exists ecopuntos_jornadas_orden_check;
alter table public.ecopuntos_jornadas add constraint ecopuntos_jornadas_orden_check
  check (orden is null or (jsonb_typeof(orden) = 'array' and length(orden::text) <= 40000));

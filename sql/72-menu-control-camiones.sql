-- 72 (28/12/2026): tarjeta de Control de camiones en el panel Admin (a pedido: no va en Auxiliar). La ve solo admin.
-- La página solo lee: bases públicas de Storage, asistencia de transportistas y Tareas Especiales. No crea tablas.
-- Sirve igual si ya se había corrido la versión anterior (panel Auxiliar): pasa la tarjeta a Admin.
begin;

insert into public.secciones (id, nombre, archivo, grupo, orden, panel, icono, color, activa) values
  ('control-camiones', 'Control de camiones', 'control-camiones.html', 'Control', 10, 'admin', 'camion', 'blue', true)
on conflict (id) do update set nombre = excluded.nombre, archivo = excluded.archivo, grupo = excluded.grupo,
  orden = excluded.orden, panel = excluded.panel, icono = excluded.icono, color = excluded.color, activa = true;

commit;

select id, nombre, grupo, panel, activa from public.secciones where panel = 'admin' order by grupo, orden;

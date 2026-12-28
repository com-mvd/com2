-- 72 (28/12/2026): tarjeta de Control de camiones (versión de prueba) en el panel Auxiliar.
-- Ejecutar cuando GitHub Pages ya sirva control-camiones.html. La ven auxiliar, sup_gral y admin.
-- La página solo lee: bases públicas de Storage, asistencia de transportistas y Tareas Especiales. No crea tablas.
begin;

insert into public.secciones (id, nombre, archivo, grupo, orden, panel, icono, color, activa) values
  ('control-camiones', 'Control de camiones', 'control-camiones.html', 'Agendas', 20, 'auxiliar', 'camion', 'blue', true)
on conflict (id) do update set nombre = excluded.nombre, archivo = excluded.archivo, grupo = excluded.grupo,
  orden = excluded.orden, panel = excluded.panel, icono = excluded.icono, color = excluded.color, activa = true;

commit;

select id, nombre, grupo, panel, activa from public.secciones where panel = 'auxiliar' order by grupo, orden;

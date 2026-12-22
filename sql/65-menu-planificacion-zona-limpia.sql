-- 65 (22/12/2026): tarjeta de Planificación Zona Limpia (versión de prueba) en el panel Auxiliar.
-- Ejecutar cuando GitHub Pages ya sirva planificacion-zona-limpia.html. La ven auxiliar, sup_gral y admin.
-- La página deja entrar también a operador y supervisor (Finalizar turno solo supervisión), pero por ahora
-- la tarjeta está solo en Auxiliar, donde quedan las páginas en prueba.
-- Lo que se carga en la página se guarda en cada navegador hasta pasar los datos a tablas de Supabase.
begin;

insert into public.secciones (id, nombre, archivo, grupo, orden, panel, icono, color, activa) values
  ('planificacion-zona-limpia', 'Planificación Zona Limpia', 'planificacion-zona-limpia.html', 'Zona Limpia', 10, 'auxiliar', 'planilla', 'teal', true)
on conflict (id) do update set nombre = excluded.nombre, archivo = excluded.archivo, grupo = excluded.grupo,
  orden = excluded.orden, panel = excluded.panel, icono = excluded.icono, color = excluded.color, activa = true;

commit;

select id, nombre, grupo, panel, activa from public.secciones where panel = 'auxiliar' order by grupo, orden;

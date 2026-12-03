-- 52 (02/12/2026): tarjetas de Tareas de supervisión (Supervisor → Generales) y de su formato (panel Admin).
-- Ejecutar cuando GitHub Pages ya sirva las dos páginas. Reemplaza las filas de prueba del bloque PRUEBA LOCAL de index.html.
begin;

insert into public.secciones (id, nombre, archivo, grupo, orden, panel, icono, color) values
  ('tareas-supervision', 'Tareas de supervisión', 'tareas-supervision.html', 'Generales', 91, 'supervisor', 'tareas', 'violet'),
  ('formato-tareas-supervision', 'Formato tareas de supervisión', 'formato-tareas-supervision.html', 'zz', 90, 'admin', 'planilla', 'violet')
on conflict (id) do update set nombre = excluded.nombre, archivo = excluded.archivo, grupo = excluded.grupo,
  orden = excluded.orden, panel = excluded.panel, icono = excluded.icono, color = excluded.color;

commit;

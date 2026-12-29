-- 70 (29/12/2026): tarjeta de Ecopuntos en el panel Operador, recuadro Generales.
-- Ejecutar cuando GitHub Pages ya sirva ecopuntos.html y sql/69 esté corrido. La ven operador y todos los roles de arriba.
insert into public.secciones (id, nombre, archivo, grupo, orden, panel, icono, color, activa) values
  ('ecopuntos', 'Ecopuntos', 'ecopuntos.html', 'Generales', 60, 'operador', 'planilla', 'teal', true)
on conflict (id) do update set nombre = excluded.nombre, archivo = excluded.archivo, grupo = excluded.grupo,
  orden = excluded.orden, panel = excluded.panel, icono = excluded.icono, color = excluded.color, activa = true;

select id, nombre, grupo, orden, panel, icono, color, activa from public.secciones where panel = 'operador' order by grupo, orden;

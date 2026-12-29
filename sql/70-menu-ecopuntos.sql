-- 70 (29/12/2026): tarjeta de Ecopuntos (versión de prueba) en el panel Auxiliar. La ven auxiliar, sup_gral y admin.
-- Ejecutar cuando GitHub Pages ya sirva ecopuntos.html y sql/69 esté corrido.
-- Cuando el usuario la apruebe para producción: panel 'operador', grupo 'Generales', orden 60.
insert into public.secciones (id, nombre, archivo, grupo, orden, panel, icono, color, activa) values
  ('ecopuntos', 'Ecopuntos', 'ecopuntos.html', 'Ecopuntos', 10, 'auxiliar', 'planilla', 'teal', true)
on conflict (id) do update set nombre = excluded.nombre, archivo = excluded.archivo, grupo = excluded.grupo,
  orden = excluded.orden, panel = excluded.panel, icono = excluded.icono, color = excluded.color, activa = true;

select id, nombre, grupo, panel, activa from public.secciones where panel = 'auxiliar' order by grupo, orden;

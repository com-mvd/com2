-- 50 (02/12/2026): tarjeta de Cambio de turno en el panel Supervisor, recuadro Generales (la ve supervisor o más arriba).
-- Ejecutar cuando GitHub Pages ya sirva cambio-de-turno.html. Reemplaza la fila de prueba del bloque PRUEBA LOCAL de index.html.
begin;

insert into public.secciones (id, nombre, archivo, grupo, orden, panel, icono, color)
values ('cambio-de-turno', 'Cambio de turno', 'cambio-de-turno.html', 'Generales', 90, 'supervisor', 'documento', 'violet')
on conflict (id) do update set nombre = excluded.nombre, archivo = excluded.archivo, grupo = excluded.grupo,
  orden = excluded.orden, panel = excluded.panel, icono = excluded.icono, color = excluded.color;

commit;

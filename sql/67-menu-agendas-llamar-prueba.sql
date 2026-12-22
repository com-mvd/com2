-- 67 (22/12/2026): tarjeta de Agendas para llamar (versión de prueba) en el panel Auxiliar.
-- Ejecutar cuando GitHub Pages ya sirva agendas-llamar.html. La ven auxiliar, sup_gral y admin.
-- La tabla es la de sql/62. Cuando pase a uso real, la tarjeta se mueve al panel Operador (sql/64).
begin;

insert into public.secciones (id, nombre, archivo, grupo, orden, panel, icono, color, activa) values
  ('agendas-llamar', 'Agendas para llamar', 'agendas-llamar.html', 'Agendas', 10, 'auxiliar', 'calendario', 'violet', true)
on conflict (id) do update set nombre = excluded.nombre, archivo = excluded.archivo, grupo = excluded.grupo,
  orden = excluded.orden, panel = excluded.panel, icono = excluded.icono, color = excluded.color, activa = true;

commit;

select id, nombre, grupo, panel, activa from public.secciones where panel = 'auxiliar' order by grupo, orden;

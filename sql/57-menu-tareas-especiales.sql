-- 57 (15/12/2026): tarjeta de Tareas Especiales (versión de prueba) en el panel Auxiliar.
-- Ejecutar cuando GitHub Pages ya sirva tareas-especiales.html. La ven auxiliar, sup_gral y admin.
-- Los datos de prueba (formato, ferias, conceptos de bolsas, lista de asistencia; tienen nombres) van en el
-- bucket privado: privado/tareas-especiales/semilla.json (lo leen supervisor y para arriba, ver sql/06 y sql/13).
-- Lo que se carga en la página se guarda en cada navegador hasta pasar los datos a tablas de Supabase.
begin;

insert into public.secciones (id, nombre, archivo, grupo, orden, panel, icono, color, activa) values
  ('tareas-especiales', 'Tareas Especiales', 'tareas-especiales.html', 'Tareas especiales', 10, 'auxiliar', 'planilla', 'amber', true)
on conflict (id) do update set nombre = excluded.nombre, archivo = excluded.archivo, grupo = excluded.grupo,
  orden = excluded.orden, panel = excluded.panel, icono = excluded.icono, color = excluded.color, activa = true;

commit;

select id, nombre, panel, activa from public.secciones where panel = 'auxiliar' order by grupo, orden;

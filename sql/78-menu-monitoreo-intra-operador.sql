-- 78 (30/12/2026): Monitoreo Intradomiciliarios también en el panel Operador, recuadro Zona Limpia (a pedido).
-- La tarjeta del panel Supervisor (id 'generador-informes', recuadro Intradomiciliarios) no cambia: esta es una copia.
-- Correr DESPUÉS de publicar monitoreo-intradomiciliarios.html con el rol operador habilitado.
insert into public.secciones (id, nombre, archivo, grupo, orden, panel, icono, color, activa)
select 'monitoreo-intradomiciliarios-operador', nombre, archivo, 'Zona Limpia', 20, 'operador', icono, color, true
  from public.secciones where id = 'generador-informes'
on conflict (id) do update set nombre = excluded.nombre, archivo = excluded.archivo, grupo = excluded.grupo,
  orden = excluded.orden, panel = excluded.panel, icono = excluded.icono, color = excluded.color, activa = true;

select id, nombre, archivo, grupo, orden, panel, icono, color, activa from public.secciones
 where archivo = 'monitoreo-intradomiciliarios.html' or (panel = 'operador' and grupo = 'Zona Limpia') order by panel, orden;
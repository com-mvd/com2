-- 68 (23/12/2026): Planificación Zona Limpia sale de prueba (a pedido).
-- La tarjeta del panel Auxiliar (sql/65) pasa al panel Supervisor, recuadro Zona Limpia, y se suma
-- una tarjeta en el panel Operador, en el recuadro nuevo Zona Limpia (index.html lo dibuja sin Actualizar).
-- Ejecutar cuando GitHub Pages ya sirva el index.html con el recuadro de operador.
-- La página y los datos (sql/66) no cambian: operador carga y edita filas; Finalizar turno solo supervisión.
begin;

update public.secciones
   set panel = 'supervisor', grupo = 'Zona Limpia', orden = 50, activa = true
 where id = 'planificacion-zona-limpia';

insert into public.secciones (id, nombre, archivo, grupo, orden, panel, icono, color, activa) values
  ('planificacion-zona-limpia-operador', 'Planificación Zona Limpia', 'planificacion-zona-limpia.html', 'Zona Limpia', 10, 'operador', 'planilla', 'teal', true)
on conflict (id) do update set nombre = excluded.nombre, archivo = excluded.archivo, grupo = excluded.grupo,
  orden = excluded.orden, panel = excluded.panel, icono = excluded.icono, color = excluded.color, activa = true;

commit;

select id, nombre, grupo, orden, panel, activa from public.secciones
 where grupo = 'Zona Limpia' or id like 'planificacion-zona-limpia%' order by panel, orden;

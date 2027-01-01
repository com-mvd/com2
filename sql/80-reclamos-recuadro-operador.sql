-- 80 (01/01/2027): recuadro Reclamos en el panel Operador, abajo de Zona Limpia (a pedido).
-- Reclamos Coordinación deja el recuadro Generales (sql/48) y pasa a Reclamos. El panel Supervisor no cambia.
-- Ejecutar cuando GitHub Pages ya sirva el index.html con ese recuadro.
begin;

update public.secciones set grupo = 'Reclamos', orden = 10, activa = true
 where id = 'reclamos-coordinacion-operador' and panel = 'operador';

commit;

select id, nombre, grupo, orden, panel, activa from public.secciones
 where panel = 'operador' or grupo = 'Reclamos' order by panel, grupo, orden;

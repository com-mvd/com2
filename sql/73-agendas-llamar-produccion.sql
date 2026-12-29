-- 73 (28/12/2026): Agendas para llamar sale de prueba (a pedido).
-- La tarjeta deja el panel Auxiliar (sql/67) y pasa al panel Operador, recuadro nuevo Agenda
-- (index.html lo dibuja sin Actualizar). La ven operador y todos los roles de arriba, en el panel Operador.
-- Ejecutar cuando GitHub Pages ya sirva el index.html con ese recuadro, y después de sql/71.
begin;

update public.secciones
   set panel = 'operador', grupo = 'Agenda', orden = 10, activa = true
 where id = 'agendas-llamar';

commit;

select id, nombre, grupo, orden, panel, activa from public.secciones
 where panel in ('operador', 'auxiliar') order by panel, grupo, orden;

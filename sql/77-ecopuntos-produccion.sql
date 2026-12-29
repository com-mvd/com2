-- 77 (29/12/2026): Ecopuntos sale de prueba (a pedido) y se arma el recuadro Bolsones en el panel Operador.
-- Ecopuntos deja el panel Auxiliar (sql/70) y Monitoreo de plantas deja el recuadro Generales (sql/40): los dos van a Bolsones,
-- a la derecha de Generales (index.html lo dibuja sin Actualizar). El panel Supervisor no cambia.
-- Ejecutar cuando GitHub Pages ya sirva el index.html con ese recuadro.
begin;

update public.secciones set panel = 'operador', grupo = 'Bolsones', orden = 10, activa = true where id = 'ecopuntos';
update public.secciones set grupo = 'Bolsones', orden = 20 where id = 'recambio-cajas' and panel = 'operador';

commit;

select id, nombre, grupo, orden, panel, activa from public.secciones
 where panel in ('operador', 'auxiliar') order by panel, grupo, orden;

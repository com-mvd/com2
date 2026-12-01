-- 48 (01/12/2026): Reclamos Coordinación también en el panel Operador, recuadro Generales (a pedido).
-- La tarjeta de supervisión (reclamos-coordinacion-op, panel supervisor, recuadro Reclamos) queda como está.
-- Es la misma página: el operador asigna, desasigna y resuelve; no carga reclamos nuevos.
begin;

insert into public.secciones (id, nombre, archivo, grupo, orden, panel, icono, color)
values ('reclamos-coordinacion-operador', 'Reclamos Coordinación', 'reclamos-coordinacion.html', 'Generales', 10, 'operador', 'mapa', 'violet')
on conflict (id) do update set nombre = excluded.nombre, archivo = excluded.archivo, grupo = excluded.grupo,
  orden = excluded.orden, panel = excluded.panel, icono = excluded.icono, color = excluded.color;

commit;

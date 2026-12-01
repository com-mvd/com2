-- Mapa COM (01/12/2026): tarjeta en el recuadro Generales del panel Operador.
-- Lo ven operador y todos los roles de arriba (cada rol ve su panel y los de abajo).
-- Ejecutar cuando GitHub Pages ya sirva mapa-com.html.
begin;

insert into public.secciones (id, nombre, archivo, grupo, orden, panel, icono, color)
values ('mapa-com', 'Mapa COM', 'mapa-com.html', 'Generales', 30, 'operador', 'mapa', 'blue')
on conflict (id) do update set nombre = excluded.nombre, archivo = excluded.archivo, grupo = excluded.grupo,
  orden = excluded.orden, panel = excluded.panel, icono = excluded.icono, color = excluded.color;

commit;

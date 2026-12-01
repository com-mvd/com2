-- 46 (01/12/2026): Reclamos Coordinación ubica con el enlace corto de Google Maps (https://maps.app.goo.gl/…), en vez del
-- "enlace de VIPS" (la dirección en texto que se buscaba en OpenStreetMap). El navegador no puede abrir el enlace corto
-- (Google no deja leer a dónde redirige desde otra página), así que lo abre esta función en la base y devuelve el punto.
-- Solo acepta enlaces maps.app.goo.gl (no sirve para abrir otras direcciones). La página guarda el enlace en `direccion`.
-- Se puede correr más de una vez.

create extension if not exists http with schema extensions;

create or replace function public.ubicacion_de_maps(enlace text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  e text := btrim(coalesce(enlace, ''));
  r extensions.http_response;
  destino text;
  m text[];
begin
  if public.mi_rol() is null then raise exception 'Sin permiso'; end if;
  if e !~ '^https://maps\.app\.goo\.gl/[A-Za-z0-9_-]{4,60}(\?[A-Za-z0-9_=&%.-]*)?$' then
    raise exception 'No es un enlace de Google Maps';
  end if;
  perform extensions.http_set_curlopt('CURLOPT_TIMEOUT', '10');
  r := extensions.http(('GET', e, null, null, null)::extensions.http_request);
  -- Si la extensión no sigue la redirección, el destino está en Location; si la sigue, se busca en la página.
  select h.value into destino from unnest(r.headers) h where lower(h.field) = 'location' limit 1;
  destino := coalesce(destino, '') || ' ' || coalesce(left(r.content, 200000), '');
  -- 1) el pin del lugar (…!3d-34.9078262!4d-56.1838196…)
  m := regexp_match(destino, '!3d(-?[0-9]+\.[0-9]+)!4d(-?[0-9]+\.[0-9]+)');
  -- 2) un punto suelto (…/maps/search/-34.90,+-56.18 o …?q=-34.90,-56.18)
  if m is null then m := regexp_match(destino, '/maps/search/(-?[0-9]+\.[0-9]+),\+?(-?[0-9]+\.[0-9]+)'); end if;
  if m is null then m := regexp_match(destino, '[?&](?:q|query|ll)=(-?[0-9]+\.[0-9]+),\+?(-?[0-9]+\.[0-9]+)'); end if;
  -- 3) el centro de la vista (…/@-34.90,-56.18,17z)
  if m is null then m := regexp_match(destino, '/@(-?[0-9]+\.[0-9]+),(-?[0-9]+\.[0-9]+)'); end if;
  if m is null then raise exception 'No se pudo ubicar el enlace'; end if;
  if m[1]::float8 not between -35.2 and -30 or m[2]::float8 not between -58.6 and -53 then
    raise exception 'El enlace no es de un punto en Uruguay';
  end if;
  return jsonb_build_object('lat', m[1]::float8, 'lng', m[2]::float8);
end $$;

revoke all on function public.ubicacion_de_maps(text) from public, anon;
grant execute on function public.ubicacion_de_maps(text) to authenticated;

-- Prueba (con la sesión del SQL Editor mi_rol() es null: probar desde la página, o comentar la primera línea del cuerpo)
-- select public.ubicacion_de_maps('https://maps.app.goo.gl/qWteWXFHhHvP4Gnj8');

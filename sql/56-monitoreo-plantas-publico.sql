-- 56 (15/12/2026): lectura pública (sin login) de Monitoreo de plantas, para la copia de solo lectura
-- dashboard/monitoreo-plantas.html (a pedido: cualquiera con el link ve cajas, recambios e incidentes, con transportista y fotos).
-- No abre las tablas: dos funciones security definer que devuelven solo lo que muestra la página. Nadie puede escribir sin login.
-- Se puede correr más de una vez.

create or replace function public.plantas_publico()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'cajas', coalesce((select jsonb_agg(to_jsonb(c) order by c.orden, c.caja)
                       from (select lugar, caja, empresa, activa, orden from public.cajas) c), '[]'::jsonb),
    'recambios', coalesce((select jsonb_agg(to_jsonb(r) order by r.id desc)
                           from (select id, lugar, caja, estado, pedido, obs_pedido, realizado, obs_realizado, modificado,
                                        llena, llena_regularizada
                                 from public.cajas_recambios) r), '[]'::jsonb),
    'incidentes', coalesce((select jsonb_agg(to_jsonb(i) order by i.ocurrido desc, i.id desc)
                            from (select id, incidente, transportista, ocurrido, observaciones, tiene_foto
                                  from public.incidentes_plantas) i), '[]'::jsonb),
    'generado', now()
  )
$$;

create or replace function public.plantas_publico_foto(p_id bigint)
returns text language sql stable security definer set search_path = public as $$
  select foto from public.incidentes_plantas where id = p_id
$$;

revoke all on function public.plantas_publico() from public;
revoke all on function public.plantas_publico_foto(bigint) from public;
grant execute on function public.plantas_publico() to anon, authenticated;
grant execute on function public.plantas_publico_foto(bigint) to anon, authenticated;

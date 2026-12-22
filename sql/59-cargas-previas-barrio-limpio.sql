begin;

-- Las cargas hechas antes de que existiera el Recurso (22/12/2026)
-- quedan como Barrio Limpio y con el plano cerrado.
update public.zona_limpia_municipal_cargas
  set programa = 'Barrio Limpio', plano_cerrado = true
  where programa is null;

commit;

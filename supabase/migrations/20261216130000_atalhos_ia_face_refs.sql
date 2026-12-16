-- Recorte do rosto como referência extra para a FLUX (identidade da pessoa).
--
-- O app recorta os rostos da foto (MediaPipe) e manda junto; o servidor só usa
-- nos atalhos com model_params.face_refs = true. Nos testes (cabelo, maquiagem,
-- corte, super-herói), foi o que mais manteve formato do rosto, nariz e tom de pele.
-- Fica fora dos estilos (anime, chibi…), de envelhecer/rejuvenescer e do preto e
-- branco, em que "rosto idêntico, mesmo tom de pele" brigaria com o pedido.

UPDATE public.atalhos_ia
SET model_params = COALESCE(model_params, '{}'::jsonb) || '{"face_refs": true}'::jsonb,
    updated_at = now()
WHERE slug IN (
  'trocar-cenario', 'realcar-beleza', 'nitidez', 'melhorar-cores', 'desfocar-fundo',
  'papainoel', 'roupa-noel', 'gorro-natal', 'natal', 'neve', 'reveillon',
  'foto-profissional', 'fundo-estudio', 'trocar-roupa', 'cor-cabelo', 'corte-cabelo',
  'maquiagem', 'barba', 'oculos', 'tatuagem', 'foto-3x4', 'mudar-angulo', 'close',
  'capa-revista', 'poster-filme', 'super-heroi', 'astronauta', 'realeza', 'anos-80',
  'neon', 'noite', 'por-do-sol', 'carnaval', 'pascoa', 'namorados', 'festa-junina',
  'aniversario', 'torcida', 'formatura', 'halloween'
);

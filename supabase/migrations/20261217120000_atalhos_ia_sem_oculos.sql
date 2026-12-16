-- A FLUX.2 reage à palavra, não à negação: "no glasses ... that are not in the
-- photo" fazia tirar óculos de quem usava e, às vezes, colocar em quem não usava.
-- Tira os exemplos (óculos, barba, maquiagem) da frase de proteção do rosto.
UPDATE public.atalhos_ia
SET prompt = replace(
      replace(prompt,
        'Add nothing to the face: no glasses, beard or makeup that are not already in the photo.',
        'Add nothing to the face that is not already in the photo, and remove nothing from it.'),
      'Add nothing to the faces: no glasses or beards that are not in the photo.',
      'Add nothing to the faces that is not already in the photo, and remove nothing from them.'),
    guard_prompt = replace(
      replace(guard_prompt,
        'Add nothing to the face: no glasses, beard or makeup that are not already in the photo.',
        'Add nothing to the face that is not already in the photo, and remove nothing from it.'),
      'Add nothing to the faces: no glasses or beards that are not in the photo.',
      'Add nothing to the faces that is not already in the photo, and remove nothing from them.')
WHERE prompt LIKE '%no glasses%' OR guard_prompt LIKE '%no glasses%';

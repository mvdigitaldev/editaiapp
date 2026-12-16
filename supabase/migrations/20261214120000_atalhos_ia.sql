-- Atalhos de IA ("edições prontas"): o usuário toca num card (ou digita /natal no
-- campo de pedido), escolhe a foto e a edição roda com um prompt já testado,
-- sem ninguém precisar escrever nada. Ideia do Fabiano.
--
-- Modelo: FLUX.2 [pro] (api.bfl.ai/v1/flux-2-pro), o mesmo das outras edições.
-- Regras de prompt (docs.bfl.ai):
--   * a API não tem prompt negativo: a proteção é escrita em positivo e vai em guard_prompt;
--   * disable_pup=true manda o prompt exatamente como está (sem reescrita automática);
--   * até 8 imagens de referência; saída até 4 MP; largura/altura mínimas 64.
--
-- Campos do prompt:
--   {{pedido}}  -> trocado pelo pedido do usuário (traduzido para inglês) ou por default_request;
--   {{imagens}} -> "image 1 and image 2" etc., para atalhos com várias fotos.
-- Sem {{pedido}}, um texto do usuário entra no fim como "Additional instruction".
--
-- model_params (jsonb), todos opcionais:
--   disable_pup (bool, padrão true), safety_tolerance (0..5, padrão 2), seed (int),
--   output_mp (número: escala a saída mantendo a proporção da foto, ex. 2.0 na restauração),
--   width / height (tamanho fixo, ex. montagens com várias fotos).
--
-- O app lê só as colunas de exibição; prompt, guard_prompt, default_request e
-- model_params ficam só para o servidor (edge function editar-imagem-atalho).

CREATE TABLE IF NOT EXISTS public.atalhos_ia (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  aliases text[] NOT NULL DEFAULT '{}',
  title text NOT NULL CHECK (char_length(btrim(title)) BETWEEN 1 AND 40),
  subtitle text,
  category text NOT NULL DEFAULT 'essenciais',
  emoji text,
  prompt text NOT NULL CHECK (char_length(btrim(prompt)) > 20),
  guard_prompt text,
  default_request text,
  request_hint text,
  model_params jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(model_params) = 'object'),
  min_images int NOT NULL DEFAULT 1 CHECK (min_images BETWEEN 1 AND 8),
  max_images int NOT NULL DEFAULT 1 CHECK (max_images BETWEEN 1 AND 8),
  images_hint text,
  credits int NOT NULL DEFAULT 7 CHECK (credits > 0),
  example_image_url text,
  example_before_url text,
  example_after_url text,
  featured boolean NOT NULL DEFAULT false,
  sort_order int NOT NULL DEFAULT 0,
  active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (max_images >= min_images)
);

COMMENT ON TABLE public.atalhos_ia IS 'Edições prontas de IA (galeria "Quero esse" e comandos /natal no pedido).';

CREATE INDEX IF NOT EXISTS atalhos_ia_active_order_idx
  ON public.atalhos_ia (active, sort_order);

ALTER TABLE public.atalhos_ia ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "atalhos_ia_select" ON public.atalhos_ia;
CREATE POLICY "atalhos_ia_select" ON public.atalhos_ia
  FOR SELECT
  TO anon, authenticated
  USING (active OR public.is_admin_user());

DROP POLICY IF EXISTS "atalhos_ia_admin_write" ON public.atalhos_ia;
CREATE POLICY "atalhos_ia_admin_write" ON public.atalhos_ia
  FOR ALL
  TO authenticated
  USING (public.is_admin_user())
  WITH CHECK (public.is_admin_user());

-- O app vê só o que precisa para mostrar; os prompts ficam no servidor.
REVOKE ALL ON public.atalhos_ia FROM anon, authenticated;
GRANT SELECT (
  id, slug, aliases, title, subtitle, category, emoji, request_hint,
  min_images, max_images, images_hint, credits,
  example_image_url, example_before_url, example_after_url,
  featured, sort_order, active
) ON public.atalhos_ia TO anon, authenticated;

-- ---------------------------------------------------------------------------
-- Seed. Proteções comuns (em positivo, porque FLUX.2 não tem prompt negativo).
-- ---------------------------------------------------------------------------

INSERT INTO public.atalhos_ia (
  slug, aliases, title, subtitle, category, emoji, sort_order, featured,
  min_images, max_images, images_hint, credits, request_hint, default_request,
  model_params, prompt, guard_prompt
) VALUES

-- ===================== Essenciais (os 6 cards do Fabiano) =====================
(
  'restaurar', ARRAY['restauracao', 'fotoantiga', 'antiga'],
  'Restaurar fotos antigas', 'Tira riscos, manchas e dá cor', 'essenciais', '🖼️', 10, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2, "output_mp": 2.0}',
  $p$Restore this old photograph into a clean, sharp, high-resolution photo. Repair every scratch, crack, tear, crease, dust spot, stain and faded area, and remove the old paper border, paper texture, handwriting and stamps from the print. Remove the blur and heavy grain and recover fine natural detail in the faces, eyes, hair, clothing and background. If the photo is black-and-white or sepia, colorize it with natural, realistic, period-appropriate colors and true-to-life skin tones. Keep every person exactly as they are: the same faces, facial features, expressions, ages, hairstyles, clothing, poses and positions. Keep the same composition, background, buildings, plants and objects, and keep the same number of people. The result must look like the same moment photographed with a good modern camera.$p$,
  $g$Photorealistic and faithful to the original scene. Do not add any text, letters, logos, watermarks, signatures or frames. Do not invent new people or objects.$g$
),
(
  'remover', ARRAY['removerpessoas', 'apagar', 'limpar'],
  'Remover pessoas e objetos', 'Some com quem passou atrás', 'essenciais', '🧹', 20, true,
  1, 1, NULL, 7, 'Opcional: diga o que tirar. Ex.: o poste e o carro', 'all the people in the background behind the main subject, and small distracting objects such as trash, cones and signs',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Remove {{pedido}}, together with their shadows and reflections. Fill each removed area with what would naturally be behind it, continuing the same architecture, ground texture, vegetation, sky, lighting and perspective so no trace, smear or blur remains. Keep the main subject in the foreground exactly as it is: the same person or people, faces, expressions, hair, clothing, pose, size and position. Keep all buildings, monuments, fountains, trees and other fixed parts of the place unchanged.$p$,
  $g$Photorealistic result with the original colors, sharpness and grain. Do not add any text, logos, watermarks or new objects. Keep the original framing and aspect ratio; do not crop or zoom.$g$
),
(
  'trocar-cenario', ARRAY['cenario', 'fundo', 'trocarfundo'],
  'Trocar cenários', 'Leve a foto para outro lugar', 'essenciais', '🏝️', 30, true,
  1, 1, NULL, 7, 'Opcional: para onde? Ex.: uma praia, Paris, na neve', 'a beautiful tropical beach at golden hour, with soft sand, gentle turquoise waves, palm trees and a warm sunset sky',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Replace the background with {{pedido}}. Keep the person exactly the same: the same face, facial features, skin tone, expression, hair, clothing, pose, body proportions and camera angle. Relight the person to match the light of the new place, with light coming from the same direction as in the new scene and natural shadows on the ground, so the person blends in as if they were really photographed there. Keep the person's size and position in the frame, and make the background perspective and focus match a real photo taken with the same camera.$p$,
  $g$Photorealistic with natural skin texture. Do not add any text, letters, logos or watermarks. Keep the original framing and aspect ratio; do not crop or zoom.$g$
),
(
  'melhorar-cores', ARRAY['cores', 'iluminacao', 'melhorar', 'luz'],
  'Melhorar cores e iluminação', 'Cores vivas e luz bonita', 'essenciais', '🌈', 40, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Enhance this photo like a professional photo editor. Correct the white balance, recover detail in the dark shadows and bright highlights, add natural contrast and clarity, and make the colors richer and more vibrant while still realistic: blue sky, fresh green vegetation, clear water and natural skin tones. Give the scene bright, clear daylight. If the sky is gray and overcast, turn it into a pleasant blue sky with a few soft white clouds. Keep everything else exactly the same: the same people, faces, poses, clothing, objects, landscape, composition and framing. Only the color, light, sky and clarity change.$p$,
  $g$Photorealistic, no oversaturated or HDR look. Do not add any text, logos or watermarks. Do not add or remove people or objects. Keep the original framing and aspect ratio.$g$
),
(
  'montagem', ARRAY['juntar', 'familia', 'juntarfotos'],
  'Criar lindas montagens', 'Junta pessoas de fotos diferentes', 'essenciais', '👨‍👩‍👧', 50, true,
  2, 4, 'Escolha de 2 a 4 fotos, uma de cada pessoa, com o rosto bem visível', 7, 'Opcional: onde e como? Ex.: no sofá da sala, abraçados', 'sitting close together and hugging on a wooden bench in a sunny garden with flowers',
  '{"disable_pup": true, "safety_tolerance": 2, "width": 1408, "height": 1056}',
  $p$Create one natural, candid photo where all the people from {{imagens}} are together, {{pedido}}. Each person must keep exactly their own face, facial features, age, skin tone, hairstyle, hair color, glasses and body proportions from their own reference image; never mix or blend faces between people. Show each person only once, all looking happy and relaxed, with realistic relative heights and sizes, natural poses and consistent soft daylight falling on everyone from the same direction. It must look like a real photo taken with a camera at eye level, with everyone in focus.$p$,
  $g$Photorealistic with natural skin texture. Do not add any text, letters, logos, watermarks, borders or collage frames. Do not add extra people.$g$
),
(
  'realcar-beleza', ARRAY['beleza', 'retoque', 'pele'],
  'Realçar sua beleza', 'Retoque leve e natural', 'essenciais', '✨', 60, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Give this portrait a subtle, natural professional retouch. Even out the skin tone and gently soften blemishes, redness, shine and dark circles while keeping real skin texture, pores and the natural expression lines. Add soft, flattering light on the face, a gentle catchlight in the eyes and a healthy natural shine to the hair, and make the background slightly cleaner and softer. Keep the person fully recognizable: the same face shape, eyes, nose, lips, eyebrows, age, wrinkles, expression, hairstyle, hair color, makeup, clothing and pose. Do not reshape the face or body.$p$,
  $g$Photorealistic, natural and not plastic or airbrushed. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio; do not crop or zoom.$g$
),

-- ================================ Natal ================================
(
  'papainoel', ARRAY['papai-noel', 'noel', 'santa'],
  'Foto com o Papai Noel', 'Papai Noel do seu lado', 'natal', '🎅', 100, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Add a friendly, realistic Santa Claus standing right next to the person (or people) in the photo, as if they were posing together for a picture: a kind elderly man with a warm smile, rosy cheeks and a full natural white beard, wearing a classic red velvet Santa suit with white fur trim, a black belt with a gold buckle and a red Santa hat, gently resting a hand on the nearest person's shoulder. Add a cozy Christmas atmosphere behind them, with warm fairy lights and a decorated Christmas tree softly out of focus. Keep the person (or people) exactly the same: the same faces, expressions, hair, clothing, pose, size and position. Match Santa's lighting, scale, perspective, sharpness and grain to the original photo so it looks like one real photo taken together.$p$,
  $g$Photorealistic with natural skin texture. Do not add any text, letters, logos, watermarks or frames. Keep the original framing and aspect ratio.$g$
),
(
  'roupa-noel', ARRAY['vestirnoel', 'fantasianoel', 'mamaenoel'],
  'Roupa de Papai Noel', 'Vista-se de Noel', 'natal', '🧑‍🎄', 110, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Change the clothing of the person (or people) to a classic Santa Claus outfit: a red velvet suit with white fur trim on the cuffs and collar, a black belt with a gold buckle and a matching red Santa hat with a white pompom, fitted naturally to their body and pose. Keep each person's own face exactly the same: the same facial features, skin tone, age, expression and hairstyle visible under the hat; do not add a beard or change the face. Keep the pose, body proportions, background, lighting and framing exactly the same.$p$,
  $g$Photorealistic fabric with realistic folds and shadows. Do not add any text, letters, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'natal', ARRAY['clima-natal', 'christmas', 'natalino'],
  'Clima de Natal', 'Sala com árvore e luzinhas', 'natal', '🎄', 120, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Transform the setting around the person (or people) into a cozy Christmas living room: a tall decorated Christmas tree with warm golden lights and red and gold ornaments, wrapped presents with ribbons, pine garlands and a softly glowing fireplace, all with warm, festive evening light and a gentle background blur. Keep the person (or people) exactly the same: the same faces, facial features, expressions, hair, clothing, pose, size and position in the frame. Relight them with the same warm light so they blend naturally into the scene.$p$,
  $g$Photorealistic with natural skin texture. Do not add any text, letters, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'gorro-natal', ARRAY['gorro', 'gorrinho'],
  'Gorro de Natal', 'Gorrinho vermelho em todos', 'natal', '🎩', 130, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Put a red Santa hat with white fur trim and a white pompom on the head of every person in the photo, sitting naturally on their head at the right size and angle, with their own hair visible around it and realistic shadows. Change nothing else: keep the same faces, expressions, hair, clothing, poses, background, lighting, colors and framing.$p$,
  $g$Photorealistic. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'neve', ARRAY['inverno', 'nevando'],
  'Cenário com neve', 'Inverno branquinho', 'natal', '❄️', 140, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Replace the background with a snowy winter village at dusk: snow-covered pine trees, wooden houses with warm glowing windows, soft snowflakes gently falling and a calm blue evening sky. Keep the person (or people) exactly the same: the same faces, facial features, expressions, hair, clothing, pose, size and position. Add a few snowflakes on their hair and shoulders and relight them with soft cool light and warm accents from the windows, so they blend naturally into the scene.$p$,
  $g$Photorealistic with natural skin texture. Do not add any text, letters, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'cartao-natal', ARRAY['cartao', 'feliznatal'],
  'Cartão de Natal', 'Com "Feliz Natal" escrito', 'natal', '💌', 150, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this photo into an elegant Christmas greeting card. Keep the original photo exactly as it is, with the same people, faces and scene, placed in the center, and surround it with a festive border of fresh pine branches, red berries, golden ornaments, soft fairy lights and light snow on a deep red background. At the bottom, write the words "Feliz Natal" in elegant gold script lettering, spelled exactly like that, clearly legible and centered.$p$,
  $g$The only text in the image is "Feliz Natal". Do not add any other words, logos or watermarks. Keep the faces in the photo unchanged.$g$
),
(
  'reveillon', ARRAY['anonovo', 'ano-novo', 'virada'],
  'Réveillon na praia', 'Roupa branca e fogos', 'natal', '🎆', 160, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this into a New Year's Eve photo on a Brazilian beach at night: change the clothing of the person (or people) to elegant all-white summer outfits, and replace the background with a beach at midnight with colorful fireworks bursting in the dark sky and reflecting on the sea. Keep each person exactly the same: the same faces, facial features, skin tone, expressions, hair, pose, body proportions, size and position. Light them with warm, colorful glow from the fireworks so they blend naturally into the scene.$p$,
  $g$Photorealistic with natural skin texture. Do not add any text, numbers, letters, logos or watermarks. Keep the original framing and aspect ratio.$g$
),

-- ================================ Retratos ================================
(
  'foto-profissional', ARRAY['profissional', 'linkedin', 'curriculo'],
  'Foto profissional', 'Para currículo e LinkedIn', 'retratos', '💼', 200, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this into a professional corporate headshot. Change the clothing to a well-fitted dark navy blazer over a plain light shirt, and replace the background with a clean, softly lit light-gray studio backdrop. Use soft, even studio lighting on the face with a gentle catchlight in the eyes. Keep the person exactly the same: the same face, facial features, skin tone, age, expression, hairstyle, hair color, glasses and accessories. Keep the head size, angle and position in the frame.$p$,
  $g$Photorealistic with natural skin texture, not airbrushed. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'fundo-estudio', ARRAY['estudio', 'fundoliso'],
  'Fundo de estúdio', 'Fundo liso e luz de estúdio', 'retratos', '📸', 210, false,
  1, 1, NULL, 7, 'Opcional: cor do fundo. Ex.: azul-claro, bege', 'a smooth light-gray seamless paper backdrop',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Replace the background with {{pedido}}, lit like a professional photo studio, with soft, even light on the person and a subtle natural shadow behind them. Keep the person exactly the same: the same face, facial features, skin tone, expression, hair, clothing, pose, size and position. Keep clean, precise edges around the hair and shoulders.$p$,
  $g$Photorealistic with natural skin texture. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'desfocar-fundo', ARRAY['desfoque', 'retrato', 'bokeh'],
  'Desfocar o fundo', 'Efeito retrato de câmera', 'retratos', '🔭', 220, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Make this look like it was shot with a professional camera and a fast portrait lens: keep the main subject perfectly sharp and blur the background with a smooth, creamy, natural depth of field, increasing gradually with distance, with soft round highlights. Keep the subject exactly the same, with clean, precise edges around the hair. Do not change the subject, the background content, the colors, the light or the framing; only the background focus changes.$p$,
  $g$Photorealistic. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'preto-e-branco', ARRAY['pb', 'pretoebranco'],
  'Preto e branco artístico', 'Clássico, com contraste', 'retratos', '🖤', 230, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Convert this photo into a fine-art black-and-white photograph with rich deep blacks, clean whites, a full range of gray tones, gentle contrast on the faces and fine natural film grain. Keep everything exactly the same: the same people, faces, expressions, poses, clothing, background and framing. Only the color changes to black and white.$p$,
  $g$No color tint. Do not add any text, logos, watermarks or borders. Keep the original framing and aspect ratio.$g$
),

-- ================================ Estilos ================================
(
  'animacao-3d', ARRAY['animacao', 'desenho', 'cartoon', '3d'],
  'Personagem de animação', 'Como num filme 3D', 'estilos', '🧸', 300, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Transform this photo into a frame from a family 3D animated movie: stylized characters with soft rounded shapes, slightly larger expressive eyes, smooth stylized skin and hair, and warm cinematic lighting. Each person must stay clearly recognizable as themselves: keep their face shape, hairstyle, hair color, skin tone, glasses, expression, clothing colors, pose and position. Keep the same scene, background elements and composition, rendered in the same animated style.$p$,
  $g$Do not add any text, letters, logos, watermarks or signatures. Do not copy any existing character. Keep the original framing and aspect ratio.$g$
),
(
  'anime', ARRAY['manga'],
  'Estilo anime', 'Desenho japonês', 'estilos', '🌸', 310, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Redraw this photo as a hand-drawn anime illustration with clean line art, soft cel shading, gentle pastel colors and a painterly background. Each person must stay recognizable as themselves: keep their hairstyle, hair color, skin tone, glasses, expression, clothing, pose and position. Keep the same scene and composition.$p$,
  $g$Do not add any text, letters, logos, watermarks or signatures. Do not copy any existing character. Keep the original framing and aspect ratio.$g$
),
(
  'aquarela', ARRAY['pintura-aquarela'],
  'Pintura em aquarela', 'Arte delicada', 'estilos', '🎨', 320, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Transform this photo into a delicate watercolor painting on textured cotton paper, with soft washes of color, gentle bleeding edges, visible brush strokes and light pencil sketch lines. Keep the same people, faces, expressions, poses, clothing colors, scene and composition, so everyone stays recognizable.$p$,
  $g$Do not add any text, letters, logos, watermarks or signatures. Keep the original framing and aspect ratio.$g$
),
(
  'pintura-oleo', ARRAY['oleo', 'quadro', 'classico'],
  'Pintura a óleo', 'Retrato de museu', 'estilos', '🖌️', 330, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Transform this photo into a classical oil painting on canvas in the style of an old master portrait, with rich warm colors, soft dramatic light from one side, visible brush strokes and fine canvas texture. Keep the same people, faces, facial features, expressions, poses, clothing and composition, so everyone stays clearly recognizable.$p$,
  $g$Do not add any text, letters, logos, watermarks, signatures or picture frames. Keep the original framing and aspect ratio.$g$
),
(
  'desenho-lapis', ARRAY['lapis', 'esboco', 'sketch'],
  'Desenho a lápis', 'Esboço feito à mão', 'estilos', '✏️', 340, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Transform this photo into a detailed graphite pencil drawing on white sketchbook paper, with fine hatching, soft shading, precise contours and a few loose sketch lines at the edges. Keep the same people, faces, facial features, expressions, poses, clothing and composition, so everyone stays clearly recognizable.$p$,
  $g$Black and gray pencil only. Do not add any text, letters, logos, watermarks or signatures. Keep the original framing and aspect ratio.$g$
),

-- =============================== Personagens ===============================
(
  'super-heroi', ARRAY['heroi', 'superheroi'],
  'Super-herói', 'Uniforme e capa', 'personagens', '🦸', 400, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn the person into an original superhero: a sleek, modern fitted suit in deep blue and red with subtle armored panels and a flowing red cape, with a plain chest without any emblem, standing on a rooftop above a city skyline at sunset with dramatic cinematic light. Keep the person's face completely uncovered and exactly the same: the same facial features, skin tone, age, expression and hairstyle. Keep their pose and body proportions.$p$,
  $g$Photorealistic movie still. Do not add any text, letters, logos, emblems, watermarks or symbols of existing heroes. Keep the original framing and aspect ratio.$g$
),
(
  'astronauta', ARRAY['espaco', 'nasa'],
  'Astronauta', 'Direto para o espaço', 'personagens', '🧑‍🚀', 410, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn the person into an astronaut: a detailed white spacesuit with the helmet off or with an open clear visor, standing on the surface of the Moon with the Earth glowing in the black starry sky behind them, lit by strong, crisp sunlight. Keep the person's face fully visible and exactly the same: the same facial features, skin tone, age, expression and hairstyle. Keep their pose and body proportions.$p$,
  $g$Photorealistic. Do not add any text, letters, flags, logos, mission patches or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'realeza', ARRAY['rei', 'rainha', 'princesa', 'principe'],
  'Realeza', 'Coroa e roupa de gala', 'personagens', '👑', 420, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn the person (or people) into royalty in a royal portrait: elegant regal clothing in deep red and gold velvet with embroidery, a jeweled golden crown, standing in a grand palace hall with marble columns, rich curtains and warm candlelight. Keep each person's face exactly the same: the same facial features, skin tone, age, expression, hairstyle and hair color. Keep their pose, body proportions and positions.$p$,
  $g$Photorealistic. Do not add any text, letters, logos, coats of arms or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'anos-80', ARRAY['anos80', 'retro', 'oitenta'],
  'Foto dos anos 80', 'Roupa e cor da época', 'personagens', '📼', 430, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Make this look like an authentic photo from the 1980s: change the clothing of the person (or people) to colorful 1980s fashion and give the image the look of a vintage film print, with warm faded colors, soft contrast, light film grain and a slight flash glow. Keep each person's face exactly the same: the same facial features, skin tone, age, expression and hairstyle. Keep the pose, background, composition and framing.$p$,
  $g$Do not add any text, dates, letters, logos, watermarks or borders. Keep the original framing and aspect ratio.$g$
)
ON CONFLICT (slug) DO UPDATE SET
  aliases = EXCLUDED.aliases,
  title = EXCLUDED.title,
  subtitle = EXCLUDED.subtitle,
  category = EXCLUDED.category,
  emoji = EXCLUDED.emoji,
  sort_order = EXCLUDED.sort_order,
  featured = EXCLUDED.featured,
  min_images = EXCLUDED.min_images,
  max_images = EXCLUDED.max_images,
  images_hint = EXCLUDED.images_hint,
  credits = EXCLUDED.credits,
  request_hint = EXCLUDED.request_hint,
  default_request = EXCLUDED.default_request,
  model_params = EXCLUDED.model_params,
  prompt = EXCLUDED.prompt,
  guard_prompt = EXCLUDED.guard_prompt,
  updated_at = now();

-- Exemplos de antes/depois dos 6 cards do Fabiano (recortes do mockup dele,
-- enviados para o bucket público `thumbnail` em atalhos/<slug>.jpg; arquivos em
-- supabase/seed_assets/atalhos). Os outros cards mostram o emoji até ganharem foto.
UPDATE public.atalhos_ia
SET example_image_url =
      'https://dqlkcrdkgtpsmshwarzx.supabase.co/storage/v1/object/public/thumbnail/atalhos/' || slug || '.jpg',
    updated_at = now()
WHERE slug IN ('restaurar', 'remover', 'trocar-cenario', 'melhorar-cores', 'montagem', 'realcar-beleza')
  AND example_image_url IS NULL;

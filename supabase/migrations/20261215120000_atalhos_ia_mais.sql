-- Mais edições prontas (comandos /), a partir do levantamento do que as pessoas
-- mais fazem no ChatGPT, Gemini e apps de edição: ângulo e câmera, vista explodida,
-- produto e anúncio, bonequinho colecionável, pets, casa e datas brasileiras.
-- Mesmo formato da 20261214120000_atalhos_ia.sql; roda de novo sem duplicar.

INSERT INTO public.atalhos_ia (
  slug, aliases, title, subtitle, category, emoji, sort_order, featured,
  min_images, max_images, images_hint, credits, request_hint, default_request,
  model_params, prompt, guard_prompt
) VALUES

-- ============================ Essenciais (mais) ============================
(
  'nitidez', ARRAY['melhorarqualidade', 'qualidade', 'hd', 'desembacar', 'foco', 'upscale'],
  'Deixar nítida', 'Tira o borrado e aumenta a qualidade', 'essenciais', '🔍', 70, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2, "output_mp": 2.0}',
  $p$Turn this photo into a sharp, clean, high-resolution version of itself. Remove blur, camera shake, noise and compression artifacts, and recover crisp natural detail in faces, eyes, hair, skin texture, fabrics, text on signs and the background. Keep everything exactly the same: the same people, faces, facial features, expressions, ages, clothing, poses, objects, colors, lighting and composition. Only the sharpness and quality improve.$p$,
  $g$Photorealistic, not over-sharpened and not plastic. Do not add any new text, logos or watermarks. Do not add or remove people or objects. Keep the original framing and aspect ratio.$g$
),
(
  'colorir-foto', ARRAY['colorir', 'colorizar', 'darcor', 'pbcolorido'],
  'Colorir foto preto e branco', 'Cores reais em fotos antigas', 'essenciais', '🎨', 75, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Colorize this black-and-white or sepia photo with natural, realistic, period-appropriate colors: true-to-life skin tones, natural hair colors, believable fabric colors, green vegetation, a natural sky and realistic materials. Keep every detail exactly as it is: the same people, faces, facial features, expressions, ages, hairstyles, clothing, poses, objects, background and composition. Only the color changes.$p$,
  $g$Photorealistic and subtle, not oversaturated. Do not add any text, logos or watermarks. Do not add or remove people or objects. Keep the original framing and aspect ratio.$g$
),
(
  'remover-fundo', ARRAY['semfundo', 'recortar', 'fundobranco', 'tirarfundo'],
  'Tirar o fundo', 'Pessoa ou objeto no fundo branco', 'essenciais', '✂️', 80, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Remove the entire background and place the main subject on a pure, solid, evenly lit white background (#FFFFFF), as a clean cutout. Keep clean, precise edges, including fine hair strands. Keep the subject exactly the same: the same face, facial features, skin tone, expression, hair, clothing, pose, colors, shape, size and position in the frame. Add only a very soft, natural contact shadow under the subject if it touches the ground.$p$,
  $g$Photorealistic. Do not add any text, logos, watermarks, borders or other objects. Keep the original framing and aspect ratio; do not crop or zoom.$g$
),
(
  'trocar-cor', ARRAY['cor', 'mudarcor', 'mudar-cor'],
  'Trocar a cor de algo', 'Roupa, carro, objeto…', 'essenciais', '🪣', 85, false,
  1, 1, NULL, 7, 'Diga o quê e qual cor. Ex.: a blusa para vermelho', 'the main object to a vibrant red',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Change the color of {{pedido}}. Keep its exact shape, material, texture, folds, reflections, shading and lighting, so the new color looks real and not painted over. Keep everything else exactly the same: the same people, faces, expressions, poses, other objects, colors, background and composition.$p$,
  $g$Photorealistic. Do not add any text, logos or watermarks. Do not add or remove people or objects. Keep the original framing and aspect ratio; do not crop or zoom.$g$
),

-- ============================ Ângulo e câmera ============================
(
  'mudar-angulo', ARRAY['angulo', 'outroangulo', 'girar', 'outraposicao'],
  'Mudar o ângulo', 'Veja a cena de outro lado', 'camera', '🎥', 500, true,
  1, 1, NULL, 7, 'Opcional: de onde? Ex.: de lado, de frente, de trás', 'a three-quarter view, with the camera moved about 45 degrees to the left around the subject',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Show this exact same scene photographed from a different camera position: {{pedido}}. Keep the main subject identical: the same person or object, face, facial features, skin tone, hair, clothing, colors, materials, details, proportions and pose, and the same place, objects, lighting and time of day. Reconstruct the parts that become visible from the new viewpoint so they are consistent with the original, with correct perspective, as if a photographer simply walked to another spot and took a second photo of the same moment.$p$,
  $g$Photorealistic. Do not add any text, letters, logos or watermarks. Do not add or remove people or objects.$g$
),
(
  'vista-de-cima', ARRAY['decima', 'drone', 'aerea', 'vistaaerea'],
  'Vista de cima', 'Como foto de drone', 'camera', '🚁', 510, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Show this exact same scene from a high overhead camera angle, looking down at it from above like a photo taken from a drone. Keep the main subject identical: the same person or object, face, hair, clothing, colors, details and pose, and the same place, surroundings, lighting and time of day. Reconstruct the areas that become visible from above so they are consistent with the original scene, with correct top-down perspective.$p$,
  $g$Photorealistic. Do not add any text, letters, logos or watermarks. Do not add or remove people or objects.$g$
),
(
  'vista-de-baixo', ARRAY['debaixo', 'contrapicado', 'heroico'],
  'Vista de baixo', 'Ângulo poderoso, de baixo para cima', 'camera', '🦒', 520, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Show this exact same scene from a low camera angle near the ground, looking up at the main subject so it appears tall and impressive. Keep the main subject identical: the same person or object, face, facial features, hair, clothing, colors, details, proportions and pose, and the same place, lighting and time of day. Reconstruct what becomes visible from below, such as more sky or ceiling, consistently with the original, with correct perspective.$p$,
  $g$Photorealistic. Do not add any text, letters, logos or watermarks. Do not add or remove people or objects.$g$
),
(
  'close', ARRAY['closeup', 'aproximar', 'zoomin', 'detalhe'],
  'Aproximar (close)', 'Foco no rosto ou no detalhe', 'camera', '🔎', 530, false,
  1, 1, NULL, 7, 'Opcional: aproximar em quê? Ex.: no rosto, no anel', 'the main subject''s face or most important detail',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Show a close-up shot of this same scene, with the camera moved closer so that {{pedido}} fills most of the frame. Keep it identical to the original: the same face, facial features, skin tone, expression, hair, clothing, colors, materials and details, with the same lighting. Render fine realistic detail and a natural, softly blurred background, as if taken with a portrait lens.$p$,
  $g$Photorealistic with natural skin texture. Do not add any text, letters, logos or watermarks. Do not change the person's identity.$g$
),
(
  'afastar', ARRAY['zoomout', 'expandir', 'ampliarcena', 'mostrarmais', 'aumentar'],
  'Afastar e mostrar mais', 'Expande a foto para os lados', 'camera', '🖼️', 540, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Zoom out from this photo: show the same scene with a wider view, as if the camera stepped back, revealing more of the surroundings on every side. Everything from the original photo stays exactly the same and appears smaller in the center: the same people, faces, expressions, poses, clothing, objects and lighting. Extend the place naturally and consistently, continuing the same ground, walls, sky, landscape, perspective, colors and light, with no visible seams.$p$,
  $g$Photorealistic. Do not add any text, letters, logos, watermarks or frames. Do not add new people.$g$
),
(
  'varios-angulos', ARRAY['turnaround', 'multiangulo', '4angulos', 'todososlados'],
  'Quatro ângulos', 'Frente, lado, costas e 3/4', 'camera', '🧭', 550, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2, "width": 1408, "height": 1408}',
  $p$Create a clean 2x2 grid showing the main subject of this photo from four camera angles: front view (top left), three-quarter view (top right), side profile view (bottom left) and back view (bottom right). In every view the subject is identical to the original: the same face, facial features, skin tone, hair, clothing, colors, materials, details and proportions. Use the same neutral light-gray studio background and the same soft, even lighting in all four views, with the subject the same size in each.$p$,
  $g$Photorealistic and consistent across the four views. Do not add any text, letters, numbers, labels, logos or watermarks.$g$
),
(
  'vista-explodida', ARRAY['explodida', 'desmontar', 'camadas', 'pecas', 'desmontado'],
  'Vista explodida', 'Desmonta o objeto em camadas', 'camera', '🧩', 560, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Create a technical exploded-view image of the main object in this photo, such as a phone, gadget, shoe or machine. Separate it into its realistic internal components and layers (for example: screen glass, display panel, frame, battery, circuit board, chips, cameras, speakers, buttons, back cover), floating apart in order along one axis with even spacing, perfectly aligned as if pulled out from the assembled object. Keep the outer parts identical to the original object: the same shape, colors, materials and finish. Show the internal parts with plausible, detailed, realistic engineering design. Place everything on a clean, softly lit neutral background with gentle shadows, like a premium product render.$p$,
  $g$Clean and realistic product render. Do not add any text, labels, arrows, numbers, brand names, logos or watermarks.$g$
),
(
  'raio-x', ARRAY['raiox', 'pordentro', 'transparente', 'pordentrodo'],
  'Ver por dentro (raio-x)', 'O objeto fica transparente', 'camera', '🩻', 570, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Show the main object in this photo as a semi-transparent cutaway, as if its outer shell were made of clear glass, revealing the realistic internal mechanisms, parts and structure inside it in fine detail. Keep the outer shape, size, position, colors and silhouette of the object identical, and keep the background, other objects and lighting the same. If the main subject is a person or animal, apply this only to an object they are holding or next to it, never to the body.$p$,
  $g$High-detail, realistic render. Do not add any text, labels, arrows, logos or watermarks.$g$
),
(
  'planta-tecnica', ARRAY['blueprint', 'esquema', 'desenhotecnico', 'projeto'],
  'Desenho técnico', 'Como um projeto de engenharia', 'camera', '📐', 580, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn the main object in this photo into a technical blueprint drawing: precise white and light-blue line art on a deep blue blueprint paper background with a faint grid, showing the object in a front view and a side view with thin dimension lines and construction lines. Keep the object's exact shape, proportions and details from the photo.$p$,
  $g$Clean technical drawing style. Use no words, letters or numbers anywhere; dimension lines without numbers. No logos or watermarks.$g$
),

-- ============================ Produtos e anúncios ============================
(
  'foto-produto', ARRAY['produto', 'ecommerce', 'lojavirtual', 'catalogo'],
  'Foto de produto', 'Fundo branco de loja virtual', 'produtos', '🛍️', 600, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2, "width": 1216, "height": 1216}',
  $p$Turn this into a professional e-commerce product photo. Place the product alone, centered, on a seamless pure white background (#FFFFFF), with soft, even studio lighting, a subtle natural shadow beneath it and crisp detail. Keep the product exactly the same: the same shape, proportions, colors, materials, texture, printed label, text and logo on the product itself. Remove hands, clutter and the original background.$p$,
  $g$Photorealistic studio photo. Keep the product's own label and printed text exactly as in the original, sharp and legible; do not invent new text, prices, badges, logos or watermarks.$g$
),
(
  'produto-cena', ARRAY['lifestyle', 'produtoemcena', 'cenaproduto'],
  'Produto em cena', 'Seu produto num lugar bonito', 'produtos', '🪴', 610, false,
  1, 1, NULL, 7, 'Opcional: onde? Ex.: numa bancada de mármore, na praia', 'a stylish light marble countertop with soft morning window light and a few blurred plants in the background',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Create a premium lifestyle advertising photo of this product placed on {{pedido}}. Keep the product exactly the same: the same shape, proportions, colors, materials, label, printed text and logo on the product itself. Light the product so it matches the scene, with realistic reflections and a natural contact shadow, a shallow depth of field and the product as the sharp focal point.$p$,
  $g$Photorealistic. Keep the product's own label exactly as in the original; do not add any other text, prices, logos or watermarks.$g$
),
(
  'anuncio', ARRAY['propaganda', 'ad', 'post', 'divulgacao', 'promocao', 'banner'],
  'Criar anúncio', 'Post de divulgação com texto', 'produtos', '📣', 620, true,
  1, 1, NULL, 7, 'Escreva o texto do anúncio. Ex.: Promoção 20% off só hoje', '"OFERTA ESPECIAL"',
  '{"disable_pup": true, "safety_tolerance": 2, "notes_as_text": true, "width": 1088, "height": 1360}',
  $p$Create a modern, eye-catching social media advertisement poster featuring the product or person from this photo as the hero, with a clean, attractive composition, a harmonious color palette taken from the photo, soft studio lighting and a stylish background. Include the headline text {{pedido}}, written exactly as given, in Portuguese, in large, bold, perfectly spelled, highly legible typography, with plenty of contrast and empty space around it. Keep the product or person exactly the same: the same shape, colors, label and logo on the product, or the same face, facial features, hair and clothing of the person.$p$,
  $g$Professional graphic design quality. The only text in the image is the requested text, spelled exactly; no other words, fake prices, website addresses, phone numbers, extra logos or watermarks.$g$
),
(
  'comida', ARRAY['cardapio', 'prato', 'gastronomia', 'fotocomida', 'delivery'],
  'Foto de comida', 'Prato com cara de cardápio', 'produtos', '🍝', 630, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this into a professional, appetizing food photo for a menu or delivery app. Keep the same dish exactly: the same food, ingredients, portion, arrangement and plate or container. Make it look fresh and delicious with warm, soft natural side light, gentle highlights on sauces, rich but natural colors, a clean, styled table surface and a softly blurred background. Remove crumbs, stains and clutter around it.$p$,
  $g$Photorealistic food photography, not artificial. Do not add any text, prices, logos or watermarks. Do not change or add food items.$g$
),
(
  'mockup-camiseta', ARRAY['camiseta', 'estampa', 'blusa', 'estampar'],
  'Estampar numa camiseta', 'A imagem vira estampa', 'produtos', '👕', 640, false,
  1, 1, NULL, 7, 'Opcional: cor da camiseta. Ex.: preta', 'white',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Create a realistic product mockup of a plain {{pedido}} cotton t-shirt worn by a model, photographed from the chest down in soft studio light, with this image printed as a large graphic in the center of the chest. Reproduce the image faithfully on the shirt, following the fabric folds, texture and lighting so it looks like real screen printing.$p$,
  $g$Photorealistic. Do not add any other text, brand names, logos or watermarks. Do not show the model's face.$g$
),
(
  'mockup-caneca', ARRAY['caneca', 'xicara', 'brinde'],
  'Estampar numa caneca', 'Caneca personalizada', 'produtos', '☕', 650, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Create a realistic product mockup of a glossy white ceramic coffee mug on a cozy wooden table with soft morning light, with this image printed around the visible side of the mug. Reproduce the image faithfully, curving naturally with the mug's surface, with realistic gloss and reflections.$p$,
  $g$Photorealistic. Do not add any other text, brand names, logos or watermarks.$g$
),
(
  'embalagem', ARRAY['caixa', 'packaging', 'rotulo'],
  'Criar embalagem', 'Caixa ou pote para o produto', 'produtos', '📦', 660, false,
  1, 1, NULL, 7, 'Opcional: nome da marca. Ex.: Doces da Ana', 'none (use no text on the package)',
  '{"disable_pup": true, "safety_tolerance": 2, "notes_as_text": true}',
  $p$Design attractive, modern retail packaging for the product in this photo, and show it as a realistic studio photo with the product standing next to its box or package. Use a clean, premium design with colors that match the product. Keep the product exactly the same: the same shape, colors and details. Brand name: {{pedido}}.$p$,
  $g$Photorealistic packaging photo. The only text on the package is the brand name, spelled exactly; if none was given, use no text at all. No fake logos, barcodes with numbers or watermarks.$g$
),

-- ============================ Criativos ============================
(
  'bonequinho', ARRAY['boneco', 'colecionavel', 'figura', 'figurine', 'estatueta'],
  'Bonequinho colecionável', 'Você como boneco na mesa', 'criativos', '🗿', 700, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn the person (or people) in this photo into a highly detailed 1/7 scale collectible figure, standing on a round clear acrylic base on a computer desk, photographed in a realistic indoor setting with soft natural light. Next to it is a computer monitor showing the 3D modeling of the figure, and behind it a colorful collectible box with an illustration of the same figure and no text. The figure must keep the person's exact likeness: the same face, facial features, skin tone, hairstyle, hair color, glasses, clothing, accessories and pose, in painted PVC with realistic material texture.$p$,
  $g$Realistic product photo of a figure. Do not add any text, letters, brand names, logos or watermarks.$g$
),
(
  'boneco-caixa', ARRAY['actionfigure', 'caixabrinquedo', 'blister', 'brinquedo'],
  'Boneco na caixa', 'Action figure com acessórios', 'criativos', '🎁', 710, false,
  1, 1, NULL, 7, 'Opcional: quais acessórios? Ex.: livros e um apito', 'small accessories that match the person''s clothing, hobbies and style',
  '{"disable_pup": true, "safety_tolerance": 2, "width": 1088, "height": 1360}',
  $p$Turn the person in this photo into a realistic toy action figure sealed in a retail blister pack: a colorful cardboard backing with a clear plastic bubble, the figure standing in the center and small accessories in their own compartments beside it. The accessories are {{pedido}}. The figure keeps the person's exact likeness: the same face, facial features, skin tone, hairstyle, hair color, glasses and clothing, in glossy painted plastic.$p$,
  $g$Realistic toy packaging photo. Do not add any text, letters, names, real toy brand names, logos or watermarks.$g$
),
(
  'chibi', ARRAY['fofinho', 'fofo', 'kawaii'],
  'Versão fofinha', 'Cabeção e corpinho pequeno', 'criativos', '🥰', 720, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn the person (or people) in this photo into adorable chibi-style 3D characters with a big head, a small cute body and large expressive eyes, in a soft pastel scene. Keep each person recognizable: the same face shape, skin tone, hairstyle, hair color, glasses, facial hair, clothing colors and pose, simplified in a cute style. Keep the same number of people.$p$,
  $g$Original character design, not a copy of any existing character. Do not add any text, logos or watermarks.$g$
),
(
  'figurinha', ARRAY['sticker', 'adesivo', 'figurinhazap', 'whatsapp'],
  'Virar figurinha', 'Adesivo com borda branca', 'criativos', '💬', 730, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2, "width": 1024, "height": 1024}',
  $p$Turn the main subject of this photo (the person, pet or object) into a cute die-cut sticker illustration: a clean cartoon version with bold outlines and vibrant flat colors, surrounded by a thick white sticker border with a subtle drop shadow, centered on a plain light-gray background. Keep it recognizable: the same face shape, skin tone, hairstyle, hair color, expression, clothing colors and accessories.$p$,
  $g$Do not add any text, speech bubbles, logos or watermarks. Only one sticker.$g$
),
(
  'caricatura', ARRAY['caricato', 'cabecao'],
  'Caricatura', 'Desenho engraçado e carinhoso', 'criativos', '😜', 740, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn the person (or people) in this photo into a friendly, flattering caricature illustration in colorful digital painting style: a larger head and slightly exaggerated smile and most distinctive features, on a small body, with a simple colorful background. Keep each person clearly recognizable: the same face, skin tone, hairstyle, hair color, glasses, facial hair and clothing. The tone is affectionate and fun, never mocking.$p$,
  $g$Do not add any text, signatures, logos or watermarks. Keep the same number of people.$g$
),
(
  'desenho-colorir', ARRAY['paracolorir', 'livrodecolorir', 'pintar', 'colorirdesenho'],
  'Desenho para colorir', 'Para imprimir e pintar', 'criativos', '🖍️', 750, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this photo into a coloring book page for children: clean, smooth black outlines on a pure white background, with no shading, no gray tones and no color fill, with simple, clearly closed shapes that are easy to color. Keep the same people, animals, objects, poses and composition, with each person recognizable by their hairstyle, clothing and expression.$p$,
  $g$Only black lines on white. Do not add any text, letters, logos, watermarks or page borders.$g$
),
(
  'miniatura', ARRAY['diorama', 'maquete', 'tiltshift', 'mundominiatura'],
  'Mundo em miniatura', 'Cena vira maquete', 'criativos', '🏘️', 760, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this scene into a highly detailed miniature diorama, as if it were a handcrafted tabletop model photographed with a tilt-shift macro lens: tiny model buildings, trees, cars and figures with toy-like materials, a strong shallow depth of field with blurred top and bottom, and bright, slightly saturated colors. Keep the same layout, buildings, landscape and composition as the original photo.$p$,
  $g$Do not add any text, letters, logos or watermarks.$g$
),
(
  'poster-filme', ARRAY['cartaz', 'filme', 'cinema', 'cartazfilme'],
  'Cartaz de filme', 'Você como estrela do cinema', 'criativos', '🎬', 770, false,
  1, 1, NULL, 7, 'Opcional: nome do filme. Ex.: A Grande Viagem', 'none (use no text on the poster)',
  '{"disable_pup": true, "safety_tolerance": 2, "notes_as_text": true, "width": 896, "height": 1344}',
  $p$Create a dramatic, cinematic movie poster starring the person (or people) from this photo, with epic lighting, an atmospheric background, film color grading and a heroic composition. Keep each person exactly the same: the same face, facial features, skin tone, age, hairstyle and hair color. Movie title: {{pedido}}.$p$,
  $g$If a movie title was given, write only that title, spelled exactly, in large cinematic letters; otherwise use no text at all. No credits block, studio names, real movie titles, logos or watermarks.$g$
),
(
  'capa-revista', ARRAY['revista', 'capa', 'famoso'],
  'Capa de revista', 'Foto de capa com título', 'criativos', '📰', 780, false,
  1, 1, NULL, 7, 'Opcional: título da revista. Ex.: ESTILO', 'none (use no text on the cover)',
  '{"disable_pup": true, "safety_tolerance": 2, "notes_as_text": true, "width": 912, "height": 1216}',
  $p$Turn this photo into a glossy fashion magazine cover photo with professional studio lighting, an elegant pose and a clean, stylish background. Keep the person exactly the same: the same face, facial features, skin tone, age, hairstyle, hair color and clothing. Magazine title: {{pedido}}.$p$,
  $g$If a magazine title was given, write only that title, spelled exactly, large at the top; otherwise use no text at all. Do not use real magazine names, barcodes, logos or watermarks.$g$
),
(
  'polaroid', ARRAY['instantanea', 'fotoinstantanea'],
  'Foto polaroid', 'Foto instantânea com moldura', 'criativos', '📷', 790, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Show this photo as a real instant film photo print with a white frame and a wider bottom border, lying slightly tilted on a wooden table in soft natural light. Inside the frame, the photo has authentic instant-film colors, soft contrast and a light vintage glow, and shows the same people, faces, poses, clothing and scene as the original.$p$,
  $g$Do not add any text, handwriting, logos or watermarks on the frame or the photo.$g$
),
(
  'anos-2000', ARRAY['2000', 'camcorder', 'filmadora', 'y2k', 'vhs'],
  'Foto anos 2000', 'Câmera digital antiga com flash', 'criativos', '📹', 800, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Make this photo look like it was taken in the early 2000s with a cheap compact digital camera: direct on-camera flash with bright highlights on faces, slightly washed-out colors, a light digital noise, mild blur and a nostalgic casual feel. Keep the same people, faces, facial features, expressions, hair, clothing, poses and scene.$p$,
  $g$Do not add any date stamp, text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'desenho-para-foto', ARRAY['desenhoreal', 'rabisco', 'rabiscoreal', 'desenhovirafoto'],
  'Desenho vira foto', 'Um rabisco vira imagem real', 'criativos', '✏️', 810, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this drawing or sketch into a realistic photograph of the same thing. Keep the exact composition, shapes, proportions, positions, poses and colors suggested by the drawing, and render realistic materials, textures, lighting and a natural environment that fits it, as if it had been photographed in real life.$p$,
  $g$Photorealistic. Do not add any text, letters, logos or watermarks.$g$
),

-- ============================ Estilos (mais) ============================
(
  'quadrinhos', ARRAY['gibi', 'hq', 'comic', 'historiaemquadrinhos'],
  'Estilo quadrinhos', 'Traço de revista em quadrinhos', 'estilos', '💥', 350, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Redraw this photo as a comic book illustration with bold black ink outlines, cel shading, halftone dot textures and vibrant colors. Keep each person recognizable: the same face, facial features, skin tone, hairstyle, hair color, glasses, clothing and pose, and keep the same composition and background.$p$,
  $g$Original artwork, not a copy of any existing character. Do not add any text, speech balloons, sound effects, logos or watermarks.$g$
),
(
  'pop-art', ARRAY['popart', 'warhol', 'pop'],
  'Pop art', 'Cores fortes, estilo anos 60', 'estilos', '🟨', 360, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this portrait into a 1960s pop art print with bold flat colors, strong black outlines, Ben-Day dots and a bright, contrasting solid background. Keep the person recognizable: the same face shape, facial features, hairstyle, glasses, expression and clothing.$p$,
  $g$Do not add any text, letters, logos or watermarks.$g$
),
(
  'pixel-art', ARRAY['pixel', '8bit', 'videogame', 'joguinho'],
  'Pixel art', 'Como videogame antigo', 'estilos', '👾', 370, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this photo into detailed retro 16-bit pixel art, like a classic video game scene, with a limited color palette, crisp square pixels and no anti-aliasing. Keep the same people, poses, clothing colors, hairstyles and composition, with each person recognizable by their hair, skin tone and clothing.$p$,
  $g$Original artwork, not a copy of any existing game. Do not add any text, score, interface, logos or watermarks.$g$
),
(
  'massinha', ARRAY['clay', 'claymation', 'massinhademodelar'],
  'Boneco de massinha', 'Como animação de massinha', 'estilos', '🟠', 380, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this photo into a handmade clay stop-motion scene: the people and objects sculpted from modeling clay with visible fingerprints and soft, rounded shapes, in a miniature handcrafted set with warm, soft lighting. Keep each person recognizable: the same face shape, skin tone, hairstyle, hair color, glasses, clothing colors and pose, and the same composition.$p$,
  $g$Original characters, not copies of existing ones. Do not add any text, logos or watermarks.$g$
),
(
  'neon', ARRAY['cyberpunk', 'futurista', 'luzneon'],
  'Neon futurista', 'Luzes de cidade à noite', 'estilos', '🌃', 390, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Transform this photo into a cinematic futuristic night scene lit by vivid pink, purple and cyan neon lights, with glowing reflections, light haze and a rainy city atmosphere in the background. Keep the person (or people) exactly the same: the same face, facial features, skin tone, age, expression, hairstyle, clothing and pose, lit by the colored neon light.$p$,
  $g$Photorealistic. Do not add any readable text, signs with words, logos or watermarks. Keep the original framing.$g$
),

-- ============================ Retratos (mais) ============================
(
  'trocar-roupa', ARRAY['roupa', 'vestir', 'look', 'outfit'],
  'Trocar a roupa', 'Experimente outro look', 'retratos', '👗', 240, true,
  1, 1, NULL, 7, 'Opcional: qual roupa? Ex.: vestido de festa azul', 'an elegant, well-fitted navy blue suit with a white shirt',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Change the person's clothing to {{pedido}}, fitted naturally to their body and pose, with realistic fabric, folds, texture and lighting that match the photo. Keep everything else exactly the same: the same face, facial features, skin tone, age, expression, hairstyle, hair color, body shape, pose, background and framing.$p$,
  $g$Photorealistic with natural skin texture. Clothing must be modest and appropriate. Do not add any text, brand logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'provador', ARRAY['provadorvirtual', 'experimentar', 'vestirpeca', 'provarroupa'],
  'Provador virtual', 'Vista a roupa de outra foto', 'retratos', '🛍️', 245, false,
  2, 2, 'Foto 1: a pessoa. Foto 2: a roupa ou peça (pode ser foto da loja)', 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Dress the person from image 1 in the clothing item shown in image 2. Reproduce the garment from image 2 faithfully: the same type, cut, color, pattern, print, fabric and details, fitted naturally to the person's body and pose with realistic folds and lighting. Keep the person from image 1 exactly the same: the same face, facial features, skin tone, age, expression, hairstyle, body shape, pose, background and framing. Ignore any other person or mannequin in image 2.$p$,
  $g$Photorealistic. Do not add any text, brand logos or watermarks. Show only the person from image 1.$g$
),
(
  'cor-cabelo', ARRAY['cabelo', 'pintarcabelo', 'tintura', 'corcabelo'],
  'Cor do cabelo', 'Teste uma cor nova', 'retratos', '💇', 250, false,
  1, 1, NULL, 7, 'Opcional: qual cor? Ex.: ruivo, loiro mel, preto', 'a warm honey blonde',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Change only the hair color to {{pedido}}, natural and salon-quality, with realistic shine, highlights, roots and individual strands. Keep the same haircut, length, volume and style, and keep everything else exactly the same: the same face, facial features, eyebrows, skin tone, age, expression, clothing, pose and background.$p$,
  $g$Photorealistic. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'corte-cabelo', ARRAY['cortecabelo', 'penteado', 'novocorte'],
  'Novo corte de cabelo', 'Veja como ficaria', 'retratos', '💈', 255, false,
  1, 1, NULL, 7, 'Opcional: qual corte? Ex.: chanel, curto, cacheado', 'a modern, flattering shoulder-length layered haircut',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Change only the hairstyle to {{pedido}}, natural and realistic, with the person's current hair color and texture, fitting the shape of their head. Keep everything else exactly the same: the same face, facial features, eyebrows, skin tone, age, expression, clothing, pose and background.$p$,
  $g$Photorealistic. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'maquiagem', ARRAY['make', 'makeup', 'maquiar'],
  'Maquiagem', 'Make bonita e natural', 'retratos', '💄', 260, false,
  1, 1, NULL, 7, 'Opcional: qual make? Ex.: batom vermelho, make de festa', 'soft, elegant natural makeup with a light foundation, subtle eyeshadow, defined lashes and a rosy lipstick',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Apply {{pedido}} to the person's face, professionally done and realistic, with real skin texture visible underneath. Keep the person exactly the same: the same face shape, eyes, nose, lips shape, eyebrows, skin tone, age, expression, hairstyle, clothing, pose and background.$p$,
  $g$Photorealistic and natural. Do not reshape the face. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'barba', ARRAY['barbudo', 'bigode', 'tirarbarba'],
  'Barba', 'Testar barba ou tirar', 'retratos', '🧔', 265, false,
  1, 1, NULL, 7, 'Opcional: qual? Ex.: barba cheia, cavanhaque, sem barba', 'a neat, well-groomed short full beard',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Change only the facial hair to {{pedido}}, realistic and well groomed, matching the person's natural hair color and skin. Keep everything else exactly the same: the same face shape, facial features, skin tone, age, expression, hairstyle, clothing, pose and background.$p$,
  $g$Photorealistic. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'oculos', ARRAY['oculosdesol', 'tiraroculos', 'armacao'],
  'Óculos', 'Experimentar ou tirar óculos', 'retratos', '🕶️', 270, false,
  1, 1, NULL, 7, 'Opcional: qual? Ex.: óculos de sol, armação redonda, sem óculos', 'stylish modern black-framed eyeglasses',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Change only the eyewear: {{pedido}}, fitted naturally to the face with correct perspective, reflections and shadows. If the request is to remove glasses, show the eyes naturally with no marks. Keep everything else exactly the same: the same face, eyes, facial features, skin tone, age, expression, hairstyle, clothing, pose and background.$p$,
  $g$Photorealistic. Do not add any text, brand logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'tatuagem', ARRAY['tattoo', 'tatoo', 'tatuar'],
  'Ver a tatuagem', 'Teste antes de fazer', 'retratos', '🖋️', 275, false,
  1, 1, NULL, 7, 'Diga o desenho e onde. Ex.: uma rosa fina no braço', 'a small, delicate fine-line flower tattoo on the forearm',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Add {{pedido}}, as a real healed tattoo in the skin, following the body's curves, skin texture and lighting. Keep everything else exactly the same: the same face, facial features, skin tone, body, clothing, pose and background.$p$,
  $g$Photorealistic. No words or letters in the tattoo unless the user asked for them. No logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'envelhecer', ARRAY['velhinho', 'idoso', 'futuro', 'maisvelho'],
  'Como vou ficar mais velho', 'Você daqui a uns 30 anos', 'retratos', '👴', 280, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Show how this person would naturally look about 30 years older, aging realistically and gracefully: natural wrinkles and expression lines, slightly thinner and partly gray or white hair, and mature skin texture. Keep the person clearly recognizable as the same individual: the same face shape, eye color, nose, lips, skin tone, expression, clothing, pose and background.$p$,
  $g$Photorealistic and respectful. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'rejuvenescer', ARRAY['maisnovo', 'jovem', 'juventude'],
  'Mais jovem', 'Você uns 20 anos mais novo', 'retratos', '🧒', 285, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Show how this adult would have looked about 20 years younger, as a young adult, with smoother skin, fewer wrinkles and fuller, darker hair of the same natural color. Keep the person clearly recognizable as the same individual: the same face shape, eye color, nose, lips, skin tone, expression, clothing, pose and background. Never make the person look younger than 18.$p$,
  $g$Photorealistic with natural skin texture. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'foto-3x4', ARRAY['3x4', 'documento', 'fotodocumento', 'cracha'],
  'Foto estilo 3x4', 'De frente, fundo branco', 'retratos', '🪪', 290, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2, "width": 912, "height": 1216}',
  $p$Turn this into an ID-style head-and-shoulders portrait: the person facing the camera straight on, centered, eyes open looking at the camera, with a neutral, relaxed expression, on a plain, evenly lit white background with soft, even front lighting and no shadows. Keep the person exactly the same: the same face, facial features, skin tone, age, hairstyle, hair color, glasses and clothing.$p$,
  $g$Photorealistic with natural skin texture, no beautification. Do not add any text, logos, borders or watermarks.$g$
),

-- ============================ Pets ============================
(
  'pet-humano', ARRAY['pethumano', 'petpessoa', 'cachorrohumano', 'gatohumano'],
  'Pet em versão humana', 'Como seu pet seria gente', 'pets', '🐶', 900, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Imagine the pet in this photo as a human adult and create a realistic portrait of that person, sitting in the same place with the same pose and mood. Translate the pet's look into human features: hair color and texture inspired by the fur color and pattern, eye color like the pet's eyes, and a personality and expression that match the pet. Dress them in casual clothes in the pet's main colors, and if the pet wears a collar or accessory, turn it into a matching human accessory. Keep the same background and lighting.$p$,
  $g$Photorealistic adult human, friendly and wholesome. Do not add any text, logos or watermarks.$g$
),
(
  'pet-realeza', ARRAY['petrei', 'petquadro', 'petrainha', 'petnobre'],
  'Pet da realeza', 'Retrato de quadro antigo', 'pets', '🐱', 910, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this pet into a regal Renaissance oil painting portrait: the same animal wearing an ornate royal cape with gold embroidery and a jeweled collar, sitting proudly on a velvet cushion in a dark, classic painted background with dramatic soft light. Keep the pet exactly recognizable: the same breed, face, fur colors, markings, eye color and ear shape.$p$,
  $g$Classic oil painting style. Do not add any text, signatures, logos or watermarks.$g$
),
(
  'pet-fantasia', ARRAY['petfantasia', 'fantasiapet', 'petfantasiado'],
  'Pet fantasiado', 'Seu pet de fantasia', 'pets', '🐝', 920, false,
  1, 1, NULL, 7, 'Opcional: qual fantasia? Ex.: de abelha, de super-herói', 'a cute superhero costume with a red cape',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Dress the pet in this photo in {{pedido}}, well fitted to its body and pose, cute and comfortable looking. Keep the pet exactly the same: the same breed, face, fur colors, markings, eye color, expression and pose, and the same background and lighting.$p$,
  $g$Photorealistic. No logos or emblems of existing characters. Do not add any text or watermarks. Keep the original framing.$g$
),
(
  'pet-natal', ARRAY['petnatal', 'natalpet', 'cachorronatal', 'gatonatal'],
  'Pet no Natal', 'Gorrinho e árvore de Natal', 'natal', '🐾', 145, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Put a small red Santa hat on the pet in this photo, fitted naturally to its head, and place it in a cozy Christmas living room with a decorated tree, warm string lights and wrapped presents softly blurred behind it. Keep the pet exactly the same: the same breed, face, fur colors, markings, eye color, expression and pose.$p$,
  $g$Photorealistic. Do not add any text, logos or watermarks. Keep the original framing.$g$
),

-- ============================ Casa e lugares ============================
(
  'decorar', ARRAY['decoracao', 'redecorar', 'decorarsala', 'designinteriores'],
  'Redecorar ambiente', 'Novo estilo para o cômodo', 'casa', '🛋️', 1000, true,
  1, 1, NULL, 7, 'Opcional: qual estilo? Ex.: moderno, rústico, praiano', 'a cozy modern Scandinavian style with light wood, white walls, soft textiles and green plants',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Redecorate this room in {{pedido}}. Replace the furniture, rugs, curtains, lamps and decoration with a harmonious, realistic interior design. Keep the room's architecture exactly the same: the same walls, windows, doors, ceiling, floor area, room size, camera position and perspective. Use natural, realistic lighting from the existing windows.$p$,
  $g$Photorealistic interior photography. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'mobiliar', ARRAY['comodovazio', 'moveis', 'mobiliarsala', 'casavazia'],
  'Mobiliar cômodo vazio', 'Coloca móveis no espaço', 'casa', '🪑', 1010, false,
  1, 1, NULL, 7, 'Opcional: que cômodo e estilo? Ex.: quarto de casal moderno', 'a comfortable, modern living room with a sofa, coffee table, rug, plants and lamps',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Furnish this empty room as {{pedido}}, with realistically sized furniture placed sensibly on the floor with correct perspective and natural shadows. Keep the architecture exactly the same: the same walls, wall colors, windows, doors, floor, ceiling, room size, camera position and perspective.$p$,
  $g$Photorealistic interior photography. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'pintar-parede', ARRAY['parede', 'corparede', 'pintura', 'pintarcasa', 'fachada'],
  'Trocar cor da parede', 'Parede ou fachada de outra cor', 'casa', '🧱', 1020, false,
  1, 1, NULL, 7, 'Diga a cor. Ex.: verde-sálvia, azul-claro', 'a soft sage green',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Repaint the walls (or the house facade) in {{pedido}}, with a realistic fresh matte paint finish that keeps the wall texture, shadows and lighting. Keep everything else exactly the same: windows, doors, frames, trims, floor, furniture, plants, objects, camera position and composition.$p$,
  $g$Photorealistic. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'foto-imovel', ARRAY['imovel', 'corretor', 'imobiliaria', 'aluguel', 'anunciocasa'],
  'Foto de imóvel', 'Pronta para anunciar', 'casa', '🏠', 1030, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this into a bright, professional real estate photo. Straighten vertical lines, balance the exposure so both the interior and the view through the windows are visible, make it bright with clean, natural daylight and true white walls, and remove small clutter such as cables, papers and loose objects. Keep the property exactly as it is: the same architecture, rooms, furniture, materials, finishes, colors and layout.$p$,
  $g$Photorealistic and honest; do not add rooms, furniture, views or features that are not there. Do not add any text, logos or watermarks.$g$
),
(
  'jardim', ARRAY['paisagismo', 'quintal', 'plantas'],
  'Jardim bonito', 'Quintal com paisagismo', 'casa', '🌷', 1040, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Transform the outdoor area in this photo into a beautiful, well-kept garden with professional landscaping: healthy green lawn, colorful flower beds, shrubs, a few small trees and stone paths, suited to a tropical climate. Keep the house, walls, fences, structures, camera position and perspective exactly the same.$p$,
  $g$Photorealistic. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'noite', ARRAY['diaparanoite', 'anoitecer', 'noturno'],
  'Dia vira noite', 'A mesma foto à noite', 'casa', '🌙', 1050, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this daytime photo into the same scene at night: a deep blue night sky, warm lights glowing from windows, street lamps and signs, and realistic night lighting on every surface. Keep everything exactly the same: the same people, faces, poses, clothing, buildings, objects and composition, lit naturally by the night lights.$p$,
  $g$Photorealistic. Do not add any text, logos or watermarks. Do not add or remove people or objects. Keep the original framing and aspect ratio.$g$
),
(
  'por-do-sol', ARRAY['entardecer', 'goldenhour', 'pordosol', 'horadourada'],
  'Pôr do sol', 'Luz dourada de fim de tarde', 'casa', '🌅', 1060, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Change the light in this photo to a beautiful golden-hour sunset: a warm orange and pink sky, soft golden sunlight coming from low on the horizon, long gentle shadows and a warm glow on faces and surfaces. Keep everything exactly the same: the same people, faces, poses, clothing, buildings, landscape, objects and composition.$p$,
  $g$Photorealistic. Do not add any text, logos or watermarks. Do not add or remove people or objects. Keep the original framing and aspect ratio.$g$
),
(
  'trocar-ceu', ARRAY['ceu', 'ceuazul', 'nuvens'],
  'Céu bonito', 'Troca céu cinza por azul', 'casa', '☁️', 1070, false,
  1, 1, NULL, 7, 'Opcional: que céu? Ex.: estrelado, com nuvens dramáticas', 'a clear, bright blue sky with a few soft white clouds',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Replace only the sky with {{pedido}}, and adjust the light, colors and reflections of the scene so they match the new sky naturally. Keep everything below the horizon exactly the same: the same people, faces, poses, buildings, trees, landscape, objects and composition, with clean, natural edges around trees, hair and rooftops.$p$,
  $g$Photorealistic. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),
(
  'estacao', ARRAY['trocarestacao', 'outono', 'primavera', 'verao'],
  'Trocar a estação', 'Outono, primavera, verão…', 'casa', '🍂', 1080, false,
  1, 1, NULL, 7, 'Opcional: qual estação? Ex.: outono, primavera florida', 'autumn, with golden and red leaves on the trees and on the ground',
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Transform this scene into {{pedido}}, changing the vegetation, ground, sky and light to match that season realistically. Keep everything else exactly the same: the same people, faces, poses, clothing, buildings, objects, landscape shape and composition.$p$,
  $g$Photorealistic. Do not add any text, logos or watermarks. Keep the original framing and aspect ratio.$g$
),

-- ============================ Datas especiais (Brasil) ============================
(
  'carnaval', ARRAY['folia', 'bloco', 'fantasiacarnaval'],
  'Carnaval', 'Fantasia, confete e serpentina', 'datas', '🎭', 1100, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Put the person (or people) in a joyful Brazilian street carnival scene, with colorful confetti and streamers in the air, festive decorations and a happy crowd softly blurred behind. Add a colorful, family-friendly carnival costume accessory to each person, such as a glittery headband or a colorful necklace, over their own clothes. Keep each person exactly the same: the same face, facial features, skin tone, age, expression, hairstyle and pose.$p$,
  $g$Photorealistic and family-friendly. Do not add any text, logos or watermarks. Keep the original framing.$g$
),
(
  'pascoa', ARRAY['coelho', 'coelhinho', 'ovodepascoa'],
  'Páscoa', 'Orelhinhas e ovos de chocolate', 'datas', '🐰', 1110, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this into a sweet Easter photo: add soft white bunny ears headbands on the person (or people), and decorate the scene with colorful chocolate Easter eggs, a basket and spring flowers, in warm, soft light. Keep each person exactly the same: the same face, facial features, skin tone, age, expression, hairstyle, clothing and pose.$p$,
  $g$Photorealistic. Do not add any text, logos or watermarks. Keep the original framing.$g$
),
(
  'dia-das-maes', ARRAY['maes', 'mae', 'diadasmaes'],
  'Dia das Mães', 'Cartão com flores', 'datas', '💐', 1120, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2, "width": 1088, "height": 1360}',
  $p$Create an elegant Mother's Day card featuring this photo framed in the center, surrounded by delicate pink and white flowers, soft watercolor textures and a warm, loving style. Write "Feliz Dia das Mães" in beautiful, perfectly spelled script lettering. Keep everyone in the photo exactly the same: the same faces, facial features, skin tones, ages, expressions, hair, clothing and poses.$p$,
  $g$The only text is "Feliz Dia das Mães", spelled exactly. No other words, logos or watermarks.$g$
),
(
  'dia-dos-pais', ARRAY['pais', 'pai', 'diadospais'],
  'Dia dos Pais', 'Cartão especial para o pai', 'datas', '👔', 1130, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2, "width": 1088, "height": 1360}',
  $p$Create a stylish Father's Day card featuring this photo framed in the center, with a classic, warm design in navy blue, wood and gold tones. Write "Feliz Dia dos Pais" in elegant, perfectly spelled lettering. Keep everyone in the photo exactly the same: the same faces, facial features, skin tones, ages, expressions, hair, clothing and poses.$p$,
  $g$The only text is "Feliz Dia dos Pais", spelled exactly. No other words, logos or watermarks.$g$
),
(
  'namorados', ARRAY['diadosnamorados', 'casal', 'romantico', 'amor'],
  'Dia dos Namorados', 'Clima romântico para o casal', 'datas', '❤️', 1140, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this into a romantic photo: place the people in a charming candlelit setting with warm string lights, red roses and soft bokeh hearts in the background, in warm, golden light. Keep each person exactly the same: the same face, facial features, skin tone, age, expression, hairstyle, clothing and pose.$p$,
  $g$Photorealistic and tasteful. Do not add any text, logos or watermarks. Keep the original framing.$g$
),
(
  'festa-junina', ARRAY['junina', 'saojoao', 'arraia', 'caipira', 'quadrilha'],
  'Festa Junina', 'Roupa caipira e bandeirinhas', 'datas', '🌽', 1150, true,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this into a Brazilian Festa Junina photo: dress each person in a traditional festive outfit (colorful checkered shirt or patterned dress with patches and a straw hat), and place them at a lively arraial at night with colorful paper bunting flags overhead, a bonfire glow, warm string lights and decorated stalls softly blurred behind. Keep each person exactly the same: the same face, facial features, skin tone, age, expression, hairstyle and pose.$p$,
  $g$Photorealistic. Do not draw fake freckles, missing teeth or face paint. Do not add any text, logos or watermarks. Keep the original framing.$g$
),
(
  'aniversario', ARRAY['parabens', 'festa', 'niver', 'bolo'],
  'Aniversário', 'Bolo, balões e festa', 'datas', '🎂', 1160, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this into a happy birthday party photo: add colorful balloons, festive decorations, confetti and a beautiful birthday cake with lit candles in front of the person (or people), in a warm, joyful atmosphere. Keep each person exactly the same: the same face, facial features, skin tone, age, expression, hairstyle, clothing and pose.$p$,
  $g$Photorealistic. Do not add any text, numbers, logos or watermarks, including on the cake and balloons. Keep the original framing.$g$
),
(
  'torcida', ARRAY['brasil', 'copa', 'torcedor', 'selecao', 'futebol'],
  'Torcida do Brasil', 'Verde e amarelo no estádio', 'datas', '🇧🇷', 1170, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this into a photo of a passionate Brazil football fan: dress each person in a plain yellow fan jersey with green trim, add a small Brazilian flag painted on the cheek, and place them in a cheering stadium crowd waving green and yellow flags, with bright stadium lights. Keep each person exactly the same: the same face, facial features, skin tone, age, expression, hairstyle and pose.$p$,
  $g$Photorealistic. No team crests, federation logos, sponsor logos, numbers or text on the jersey. No watermarks. Keep the original framing.$g$
),
(
  'formatura', ARRAY['formando', 'beca', 'diploma', 'graduacao'],
  'Formatura', 'Beca, capelo e diploma', 'datas', '🎓', 1180, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Dress the person in a black graduation gown and square graduation cap with a tassel, holding a rolled diploma tied with a ribbon, in an elegant graduation ceremony setting with a softly blurred background and flattering light. Keep the person exactly the same: the same face, facial features, skin tone, age, expression, hairstyle and pose.$p$,
  $g$Photorealistic. Do not add any text, university names, logos or watermarks. Keep the original framing.$g$
),
(
  'halloween', ARRAY['diadasbruxas', 'bruxa', 'assustador', 'diadobruxas'],
  'Halloween', 'Fantasia e abóboras', 'datas', '🎃', 1190, false,
  1, 1, NULL, 7, NULL, NULL,
  '{"disable_pup": true, "safety_tolerance": 2}',
  $p$Turn this into a fun, family-friendly Halloween photo: add a witch or wizard hat on each person and place them in a cozy spooky night scene with glowing carved pumpkins, soft purple and orange lights and light fog. Keep each person exactly the same: the same face, facial features, skin tone, age, expression, hairstyle, clothing and pose.$p$,
  $g$Photorealistic and not scary for children; no blood or gore. Do not add any text, logos or watermarks. Keep the original framing.$g$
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

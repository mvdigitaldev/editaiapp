-- Prompts v2 das edições prontas (revisão com o guia de edição da BFL).
--
-- Problema da v1: prompts como "Transform the setting around the person…" e
-- "Keep the person exactly the same" supunham que havia gente na foto. Numa foto
-- sem pessoa (ex.: a TV da sala), a FLUX inventava uma pessoa e trocava o cenário.
--
-- Regras da v2 (docs.bfl.ai, guias de edição):
-- 1. Começa pelo que muda, com o alvo nomeado ("Decorate this room…", "Change the
--    hair color…"), em vez de descrever uma cena nova.
-- 2. Diz que essa é a única mudança ("The only change is…", "Change nothing else").
-- 3. Lista o que fica igual pelo nome (lugar, móveis, câmera, enquadramento), sem
--    citar pessoa quando o atalho serve para qualquer foto.
-- 4. Quem só faz sentido com pessoa, pet, objeto, cômodo ou desenho tem
--    `requires_subject`; o servidor confere a foto antes de cobrar e recusa com
--    uma mensagem clara (não deixa a FLUX inventar o que falta).
-- 5. Texto na imagem só entre aspas e só quando o atalho é de texto.

ALTER TABLE public.atalhos_ia
  ADD COLUMN IF NOT EXISTS requires_subject text
  CHECK (requires_subject IS NULL OR requires_subject IN ('person', 'pet', 'person_or_pet', 'object', 'room', 'drawing'));

COMMENT ON COLUMN public.atalhos_ia.requires_subject IS
  'O que a foto precisa ter (conferido por visão no servidor antes de cobrar): person, pet, person_or_pet, object, room, drawing. Nulo = qualquer foto.';

-- Fica fora do GRANT por coluna do app (é regra do servidor).

UPDATE public.atalhos_ia AS a
SET prompt = v.prompt,
    guard_prompt = v.guard,
    default_request = v.def,
    requires_subject = v.req,
    updated_at = now()
FROM (VALUES

-- ============================ Essenciais ============================
('restaurar', NULL, NULL,
 $p$Restore this old photograph into a clean, sharp, full-color photo that fills the whole frame. Repair every scratch, crack, tear, crease, dust spot, stain and faded area, recover natural detail, and colorize black-and-white or sepia with natural, period-appropriate colors. Show only the picture itself, without the old paper border or paper texture. Keep the same people, faces, expressions, ages, hair, clothing, poses, background and composition, with nothing added or removed.$p$,
 $g$Photorealistic, like the same moment photographed with a good modern camera. No text, logos, watermarks or frames.$g$),

('remover', NULL, 'the people walking or standing in the background, the trash bins, the traffic cones and any litter',
 $p$Remove {{pedido}} while keeping the rest of the image unchanged. Where they were, show the background that was behind them, continuing the same ground, walls, buildings, vegetation, sky, light and perspective, with no smears or empty patches. The main subject in the foreground and every fixed part of the place stay exactly as they are.$p$,
 $g$Photorealistic with the original colors, sharpness and grain. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('trocar-cenario', NULL, 'a beautiful tropical beach at golden hour, with soft sand, gentle turquoise waves, palm trees and a warm sky',
 $p$Replace the background behind the main subject with {{pedido}}. The main subject stays exactly the same: same shape, colors, details, pose, size and position in the frame, and for people the same face, skin tone, expression, hair and clothing. Match the light, shadows and perspective of the new background to the subject so it looks photographed there.$p$,
 $g$Photorealistic. No text, logos or watermarks. Same framing and aspect ratio; no crop or zoom. No extra people or animals.$g$),

('melhorar-cores', NULL, NULL,
 $p$Enhance the color and light of this photo like a professional photo editor: correct the white balance, recover detail in shadows and highlights, add natural contrast and clarity, and make the colors richer but realistic. If the sky is gray, make it a pleasant blue sky with soft clouds. The only change is color, light and clarity; every person, object and part of the scene stays the same.$p$,
 $g$Photorealistic, not oversaturated or HDR. No text, logos or watermarks. Nothing added or removed. Same framing and aspect ratio.$g$),

('montagem', 'person', 'sitting close together and hugging on a wooden bench in a sunny garden with flowers',
 $p$Create one natural photo of the people from {{imagens}} together, {{pedido}}. Each person keeps exactly their own face, facial features, age, skin tone, hairstyle, hair color and body proportions from their own image; faces are never mixed between people. Each person appears once, relaxed and smiling, with realistic relative heights and the same soft daylight on everyone, like a real photo taken at eye level. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic with natural skin texture. No text, logos, watermarks, borders or collage frames. Only the people from the images.$g$),

('realcar-beleza', 'person', NULL,
 $p$Give the person (or people) a subtle, natural professional retouch: even out the skin tone, gently soften blemishes, redness, shine and dark circles while keeping real skin texture, and add soft flattering light on the face. The only change is this light retouch: same face shape, eyes, nose, lips, eyebrows, age, expression, hair, makeup, clothing, pose and background.$p$,
 $g$Photorealistic and natural, not plastic or airbrushed. No reshaping of face or body. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('nitidez', NULL, NULL,
 $p$Make this photo sharp and high-resolution: remove blur, camera shake, noise and compression artifacts, and recover crisp natural detail in every surface, face, text and texture. The only change is sharpness and quality; every person, object, color, light and the composition stay exactly the same.$p$,
 $g$Photorealistic, not over-sharpened or plastic. Nothing added or removed. No new text, logos or watermarks. Same framing and aspect ratio.$g$),

('colorir-foto', NULL, NULL,
 $p$Colorize this black-and-white or sepia photo with natural, realistic, period-appropriate colors: true-to-life skin tones, natural hair colors, believable fabrics, green vegetation, a natural sky and realistic materials. The only change is the color; every detail, person, object and the composition stay exactly the same.$p$,
 $g$Photorealistic and subtle, not oversaturated. Nothing added or removed. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('remover-fundo', NULL, NULL,
 $p$Replace the entire background with a pure, solid, evenly lit white background (#FFFFFF), keeping clean, precise edges around the main subject, including fine hair. The main subject stays exactly the same: same shape, colors, details, pose, size and position in the frame. Add only a very soft contact shadow where it touches the ground.$p$,
 $g$Photorealistic. Nothing else added. No text, logos, watermarks or borders. Same framing and aspect ratio.$g$),

('trocar-cor', NULL, 'the main object to a vibrant red',
 $p$Change the color of {{pedido}}. Keep its exact shape, material, texture, folds, reflections and shading so the new color looks real. Change nothing else: every other person, object, color and the background stay exactly the same.$p$,
 $g$Photorealistic. Nothing added or removed. No text, logos or watermarks. Same framing and aspect ratio.$g$),

-- ============================ Natal e Réveillon ============================
('papainoel', 'person', NULL,
 $p$Add one new person to this photo: a friendly, realistic Santa Claus in a red velvet suit with white fur trim, a black belt and a full white beard, standing just behind or beside the people, at the same scale and lit by the same light. The people already in the photo stay exactly as they are, in their own clothes, with the same faces, expressions, hair and poses; the place, camera angle and framing stay the same.$p$,
 $g$Photorealistic. Exactly one Santa Claus, who is a new person; nobody already in the photo wears a Santa outfit. No other new people. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('roupa-noel', 'person', NULL,
 $p$Change only the clothing of the person (or people) into a festive Santa Claus outfit: a red velvet jacket with white fur trim, a black belt and a red Santa hat, fitted naturally to each body and pose. The only change is the outfit: same faces, facial features, skin tones, ages, expressions, hair, poses, background and framing.$p$,
 $g$Photorealistic with natural fabric texture. No fake beards. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('natal', NULL, NULL,
 $p$Decorate this exact place for Christmas: add a decorated Christmas tree with warm golden lights and red and gold ornaments where there is free space, pine garlands, warm string lights and a few wrapped presents, with a warm, festive glow. The only change is the Christmas decoration: the same room or place, walls, furniture, objects, screens, people (if any), camera angle and framing stay exactly as they are, in the same position.$p$,
 $g$Photorealistic. The only additions are Christmas decorations; no new people or animals. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('gorro-natal', 'person_or_pet', NULL,
 $p$Put a soft red Santa hat with white fur trim and a white pom-pom on the head of each person and pet in this photo, fitted naturally to the head shape and hair, with matching light and shadows. The only change is the hats: same faces, expressions, hair, clothing, poses, background and framing.$p$,
 $g$Photorealistic. No new people or animals. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('neve', NULL, NULL,
 $p$Change this scene to a snowy winter day: a layer of fresh white snow on the ground, roofs, trees and surfaces, soft snowflakes falling and cool, soft winter light. The only change is the snow and winter weather: every person, object, building and the composition stay the same; people keep their own clothing.$p$,
 $g$Photorealistic. No new people or animals. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('cartao-natal', NULL, NULL,
 $p$Turn this photo into an elegant Christmas card: the photo, unchanged, framed in the center of a festive card with pine branches, red berries, golden ornaments and soft bokeh lights around it, with "Feliz Natal" written above it in elegant gold script lettering. The photo itself keeps the same people, faces, objects and scene with nothing changed.$p$,
 $g$The only text is "Feliz Natal", spelled exactly. No other words, logos or watermarks.$g$),

('reveillon', 'person', NULL,
 $p$Turn this into a New Year's Eve photo at the beach at night: change only the clothing of the person (or people) to elegant white outfits, and replace the background with a beach at night with colorful fireworks in the sky reflected on the sea. The person (or people) keep the same faces, facial features, skin tones, ages, expressions, hair, poses, size and position, lit by the warm glow of the fireworks.$p$,
 $g$Photorealistic. No new people in the foreground. No text, numbers, logos or watermarks. Same framing and aspect ratio.$g$),

('pet-natal', 'pet', NULL,
 $p$Put a small red Santa hat on the pet in this photo, fitted naturally to its head, and decorate the place around it for Christmas with warm string lights, a few wrapped presents and a decorated tree in the background. The pet keeps the same breed, face, fur colors, markings, eyes, expression and pose; the place, camera angle and framing stay the same.$p$,
 $g$Photorealistic. No new people or animals. No text, logos or watermarks. Same framing.$g$),

-- ============================ Retratos ============================
('foto-profissional', 'person', NULL,
 $p$Turn this into a professional corporate headshot of the same person: change only the clothing to a well-fitted dark blazer over a plain shirt, replace the background with a softly blurred neutral gray office backdrop, and use soft, flattering studio light. The person keeps the same face, facial features, skin tone, age, expression, hairstyle and hair color. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic with natural skin texture. One person only. No text, logos or watermarks.$g$),

('fundo-estudio', 'person', 'a smooth light-gray seamless paper backdrop',
 $p$Replace only the background with {{pedido}}, lit with soft, even studio light. The person (or people) stay exactly the same: same face, facial features, skin tone, age, expression, hair, clothing, pose, size and position in the frame.$p$,
 $g$Photorealistic. No new people. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('desfocar-fundo', NULL, NULL,
 $p$Make the background strongly blurred, like a professional portrait taken with an 85mm lens at f/1.4: everything behind the main subject becomes a soft, creamy, out-of-focus bokeh. The main subject stays perfectly sharp and exactly the same; the background keeps its colors and light, only heavily blurred.$p$,
 $g$Photorealistic with natural depth of field. Nothing added or removed. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('preto-e-branco', NULL, NULL,
 $p$Convert this photo to an artistic black-and-white image with rich contrast, deep blacks, clean whites and smooth gray tones, like a classic fine-art print. The only change is the black-and-white conversion; every person, object and the composition stay the same.$p$,
 $g$Photorealistic. Nothing added or removed. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('trocar-roupa', 'person', 'an elegant, well-fitted navy blue suit with a white shirt',
 $p$Change only the clothing of the person to {{pedido}}, fitted naturally to their body and pose, with realistic fabric, folds and light. Change nothing else: same face, facial features, skin tone, age, expression, hair, body shape, pose, background and framing.$p$,
 $g$Photorealistic with natural skin texture. Modest, appropriate clothing. No text, brand logos or watermarks. Same framing and aspect ratio.$g$),

('provador', 'person', NULL,
 $p$Dress the person from image 1 in the clothing item shown in image 2, reproducing the garment faithfully (same type, cut, color, pattern, print, fabric and details), fitted naturally to the body and pose of the person in image 1. Everything else comes from image 1 unchanged: the same face, facial features, skin tone, age, expression, hair, body shape, pose, background and framing.$p$,
 $g$Photorealistic. Only the person from image 1. No text, brand logos or watermarks.$g$),

('cor-cabelo', 'person', 'a warm honey blonde',
 $p$Change only the hair color to {{pedido}}, natural and salon-quality, with realistic shine and individual strands. Keep the same haircut, length and volume. Change nothing else: same face, facial features, eyebrows, skin tone, age, expression, clothing, pose and background.$p$,
 $g$Photorealistic. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('corte-cabelo', 'person', 'a modern, flattering shoulder-length layered haircut',
 $p$Change only the hairstyle to {{pedido}}, natural and realistic, with the person's current hair color and texture. Change nothing else: same face, facial features, eyebrows, skin tone, age, expression, clothing, pose and background.$p$,
 $g$Photorealistic. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('maquiagem', 'person', 'soft, elegant natural makeup with a light foundation, subtle eyeshadow, defined lashes and a rosy lipstick',
 $p$Apply {{pedido}} to the person's face, professionally done, with real skin texture visible underneath. Change nothing else: same face shape, eyes, nose, lip shape, eyebrows, skin tone, age, expression, hair, clothing, pose and background.$p$,
 $g$Photorealistic and natural. No reshaping of the face. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('barba', 'person', 'a neat, well-groomed short full beard',
 $p$Change only the facial hair to {{pedido}}, realistic and matching the person's natural hair color. Change nothing else: same face shape, facial features, skin tone, age, expression, hair, clothing, pose and background.$p$,
 $g$Photorealistic. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('oculos', 'person', 'stylish modern black-framed eyeglasses',
 $p$Change only the eyewear: {{pedido}}, fitted to the face with correct perspective, reflections and shadows (if asked to remove glasses, show the eyes naturally with no marks). Change nothing else: same eyes, face, facial features, skin tone, age, expression, hair, clothing, pose and background.$p$,
 $g$Photorealistic. No text, brand logos or watermarks. Same framing and aspect ratio.$g$),

('tatuagem', 'person', 'a small, delicate fine-line flower tattoo on the forearm',
 $p$Add {{pedido}} as a real healed tattoo in the skin, following the body's curves, skin texture and light. Change nothing else: same face, body, skin tone, clothing, pose and background.$p$,
 $g$Photorealistic. No words or letters in the tattoo unless asked. No logos or watermarks. Same framing and aspect ratio.$g$),

('envelhecer', 'person', NULL,
 $p$Age the person (or people) by about 30 years, realistically and gracefully: natural wrinkles and expression lines, partly gray or white hair and mature skin texture. Each person stays clearly the same individual: same face shape, eye color, nose, lips, skin tone and expression; the clothing, pose, background and framing stay the same.$p$,
 $g$Photorealistic and respectful. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('rejuvenescer', 'person', NULL,
 $p$Make the adult (or adults) in this photo look about 20 years younger (never younger than 18), with smoother skin, fewer wrinkles and fuller hair of the same natural color. It must be clearly the same individual at a younger age: the same ethnicity, skin tone, face shape, bone structure, eye shape and color, nose, lips and smile. The clothing, pose, background and framing stay the same.$p$,
 $g$Photorealistic with natural skin texture. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('foto-3x4', 'person', NULL,
 $p$Turn this into an ID-style head-and-shoulders portrait of the same person: facing the camera straight on, centered, eyes open, with a neutral relaxed expression, on a plain, evenly lit white background with soft front light. The person keeps the same face, facial features, skin tone, age, hairstyle, hair color and clothing. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic, no beautification. One person only. No text, logos, borders or watermarks.$g$),

-- ============================ Ângulo e câmera ============================
('mudar-angulo', NULL, 'a three-quarter view, with the camera moved about 45 degrees to the left around the main subject',
 $p$Show this same scene and moment photographed from a different camera position: {{pedido}}. Everything in the scene stays identical (the same subjects, faces, clothing, colors, materials, objects, place, light and time of day); only the viewpoint changes. Fill in the newly visible parts consistently with the original and with correct perspective.$p$,
 $g$Photorealistic. Nothing added or removed; no new people or animals. No text, logos or watermarks.$g$),

('vista-de-cima', NULL, NULL,
 $p$Show this same scene and moment from a high overhead camera angle, looking down from above like a drone photo. Everything in the scene stays identical (the same subjects, faces, clothing, colors, objects, place, light and time of day); only the viewpoint changes, with correct top-down perspective and the newly visible areas consistent with the original.$p$,
 $g$Photorealistic. Nothing added or removed; no new people or animals. No text, logos or watermarks.$g$),

('vista-de-baixo', NULL, NULL,
 $p$Show this same scene and moment from a low camera angle near the ground, looking up at the main subject so it appears tall and impressive. Everything in the scene stays identical (the same subjects, faces, clothing, colors, objects, place, light and time of day); only the viewpoint changes, with correct perspective.$p$,
 $g$Photorealistic. Nothing added or removed; no new people or animals. No text, logos or watermarks.$g$),

('close', NULL, 'the main subject''s most important detail (the face, if there is a person)',
 $p$Show a close-up of this same scene, with the camera moved closer so that {{pedido}} fills most of the frame, rendered with fine realistic detail and a softly blurred background. Everything stays identical to the original: same faces, colors, materials, details and light.$p$,
 $g$Photorealistic. Nothing added; no new people or animals. No text, logos or watermarks.$g$),

('afastar', NULL, NULL,
 $p$Zoom out: show a wider view of this same scene, as if the camera stepped back, with the whole original photo unchanged and smaller in the center. Extend the surroundings naturally on every side, continuing the same ground, walls, sky, landscape, perspective, colors and light with no visible seams.$p$,
 $g$Photorealistic. No new people or animals. No text, logos, watermarks or frames.$g$),

('varios-angulos', NULL, NULL,
 $p$Create a clean 2x2 grid showing the main subject of this photo from four camera angles: front (top left), three-quarter (top right), side profile (bottom left) and back (bottom right). In all four views the subject is identical to the original (same shape, colors, materials, details, and for a person the same face, hair and clothing), on the same plain light-gray studio background with the same soft light.$p$,
 $g$Photorealistic and consistent across views. Only the main subject, once per view. No text, numbers, labels, logos or watermarks.$g$),

('vista-explodida', 'object', NULL,
 $p$Create an exploded-view product render of the main object in this photo: its realistic internal components and layers floating apart in order along one axis, evenly spaced and aligned as if pulled out of the assembled object. The outer parts keep the original object's exact shape, colors, materials and finish; the internal parts are plausible and finely detailed. Clean, softly lit neutral background.$p$,
 $g$Clean, realistic product render. Only the object's parts. No text, labels, arrows, numbers, brand names, logos or watermarks.$g$),

('raio-x', 'object', NULL,
 $p$Make the outer shell of the main object in this photo semi-transparent, like clear glass, revealing its real internal components in fine detail (for electronics: circuit boards, chips, battery, cables, camera modules and speakers). The object keeps the same shape, size, position, colors and silhouette; the background, other objects and light stay the same.$p$,
 $g$High-detail, realistic render. No people's bodies shown see-through. No text, labels, arrows, logos or watermarks.$g$),

('planta-tecnica', 'object', NULL,
 $p$Turn the main object in this photo into a technical blueprint drawing: precise white and light-blue line art on deep blue blueprint paper with a faint grid, showing a front view and a side view with thin dimension lines. Keep the object's exact shape, proportions and details.$p$,
 $g$Clean technical drawing. Absolutely no numbers, measurements, words or letters anywhere; dimension lines are plain lines with arrows only. No logos or watermarks.$g$),

-- ============================ Produtos e anúncios ============================
('foto-produto', 'object', NULL,
 $p$Turn this into a professional e-commerce photo of the main product: the product alone, centered on a seamless pure white background (#FFFFFF), with soft, even studio light, a subtle natural shadow and crisp detail. The product stays exactly the same as in the photo, including its surface: same shape, proportions, colors, materials and any label it already has, with no new label or text added. Remove hands, clutter and the original background.$p$,
 $g$Photorealistic studio photo. The product's own label stays exactly as in the original; no new text, prices, badges, logos or watermarks.$g$),

('produto-cena', 'object', 'a stylish light marble countertop with soft morning window light and a few blurred plants in the background',
 $p$Place the main product from this photo on {{pedido}}, as a premium lifestyle advertising photo. The product stays exactly the same as in the photo, including its surface: same shape, proportions, colors, materials and any label it already has, with no new label or text added. Light it to match the scene, with realistic reflections, a natural contact shadow and the product as the sharp focal point.$p$,
 $g$Photorealistic. The product's own label stays as in the original; no other text, prices, logos or watermarks. No people.$g$),

('anuncio', NULL, '"OFERTA ESPECIAL"',
 $p$Create a modern social media advertisement poster with the main subject of this photo as the hero, unchanged (same product shape, colors, label and logo; or the same person's face, hair and clothing), on a stylish background with a color palette taken from the photo and soft studio light. Write the headline text {{pedido}} exactly as given, in large, bold, highly legible Portuguese typography with plenty of contrast.$p$,
 $g$Professional graphic design. The only text is the given headline, spelled exactly; no other words, prices, websites, phone numbers, extra logos or watermarks.$g$),

('comida', 'object', NULL,
 $p$Turn this into a professional, appetizing food photo for a menu: the same dish, ingredients, portion, arrangement and plate, looking fresh, with warm soft side light, gentle highlights on sauces, rich natural colors, a clean styled table and a softly blurred background. Remove crumbs, stains and clutter around it.$p$,
 $g$Photorealistic food photography. No food items added or changed. No text, prices, logos or watermarks.$g$),

('mockup-camiseta', NULL, 'white',
 $p$Create a realistic product mockup of a plain {{pedido}} cotton t-shirt on a model, photographed from the chest down in soft studio light, with this image printed as a large graphic in the center of the chest. Reproduce the image faithfully on the shirt, following the fabric folds, texture and light like real screen printing.$p$,
 $g$Photorealistic. The model's face is not shown. No other text, brand names, logos or watermarks.$g$),

('mockup-caneca', NULL, NULL,
 $p$Create a realistic product mockup of a glossy white ceramic coffee mug on a cozy wooden table in soft morning light, with this image printed on the visible side of the mug, reproduced faithfully and curving naturally with the surface, with realistic gloss.$p$,
 $g$Photorealistic. No other text, brand names, logos or watermarks. No people.$g$),

('embalagem', 'object', 'none (use no text on the package)',
 $p$Design attractive, modern retail packaging (a box) for the main product in this photo and show it in a realistic studio photo, with the product standing next to its box. Use a clean, premium design with colors that match the product. The product itself stays exactly as in the photo, with no new label or text on it. Brand name for the box: {{pedido}}.$p$,
 $g$Photorealistic. The only text is the brand name on the box, spelled exactly and fully visible; if none was given, no text at all. No fake logos, numbers or watermarks. No people.$g$),

-- ============================ Criativos ============================
('bonequinho', 'person', NULL,
 $p$Turn the person (or people) in this photo into a highly detailed 1/7 scale collectible figure on a round clear acrylic base, standing on a computer desk in a realistic room with soft natural light, with a colorful collectible box with an illustration of the same figure behind it. The figure keeps the person's exact likeness: same face, facial features, skin tone, hairstyle, hair color, clothing, accessories and pose, in painted PVC. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Realistic product photo of a figure. No real people in the scene. No text, letters, brand names, logos or watermarks.$g$),

('boneco-caixa', 'person', 'small accessories that match the person''s clothing, hobbies and style',
 $p$Turn the person in this photo into a realistic toy action figure sealed in a retail blister pack: a colorful cardboard backing with a clear plastic bubble, the figure standing in the center and {{pedido}} in compartments beside it. The figure keeps the person's exact likeness: same face, facial features, skin tone, hairstyle, hair color and clothing, in glossy painted plastic. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Realistic toy packaging photo. No text, letters, names, real brand names, logos or watermarks.$g$),

('chibi', 'person', NULL,
 $p$Redraw the person (or people) in this photo as adorable chibi-style 3D characters with big heads, small cute bodies and large expressive eyes, in a soft pastel version of the same scene. Each one stays recognizable: same face shape, skin tone, hairstyle, hair color, clothing colors and pose. Same number of people. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Original character design, not a copy of any existing character. No text, logos or watermarks.$g$),

('figurinha', NULL, NULL,
 $p$Turn the main subject of this photo into a cute die-cut sticker: a clean cartoon version with bold outlines and vibrant flat colors, surrounded by a thick white sticker border with a subtle drop shadow, centered on a plain light-gray background. It stays recognizable: same shape, colors, details, and for a person or pet the same face, hair or fur, expression and clothing.$p$,
 $g$Only one sticker, of the main subject. No text, speech bubbles, logos or watermarks.$g$),

('caricatura', 'person', NULL,
 $p$Redraw this exact photo as a friendly, flattering caricature in colorful digital painting style, with a bigger head, a slightly exaggerated smile and the most distinctive features, on a small body, over a simple colorful background. Draw exactly the same people as in the photo and no one else: if there is one person, the caricature shows only that one person. Each one stays clearly recognizable: same face, skin tone, hairstyle, hair color and clothing. Affectionate, never mocking. Add nothing to the faces: no glasses or beards that are not in the photo.$p$,
 $g$Only the people from the photo; no extra people, children or characters. No text, signatures, logos or watermarks.$g$),

('desenho-colorir', NULL, NULL,
 $p$Turn this photo into a children's coloring book page: clean, smooth black outlines on a pure white background, with no shading, gray or color fill, and simple closed shapes that are easy to color. Keep the same subjects, poses and composition as the photo, each one recognizable by its shape, hair and clothing.$p$,
 $g$Only black lines on white. Nothing added. No text, letters, logos, watermarks or page borders.$g$),

('miniatura', NULL, NULL,
 $p$Turn this scene into a miniature toy model world: everything (buildings, trees, vehicles, people) looks like a tiny handcrafted tabletop diorama with plastic and painted materials, photographed with a tilt-shift lens, so the top and bottom of the image are strongly blurred and only a band in the middle is sharp, with bright, saturated, toy-like colors. Keep the same layout, buildings, landscape and composition.$p$,
 $g$No text, letters, logos or watermarks.$g$),

('poster-filme', 'person', 'none (use no text on the poster)',
 $p$Turn this photo into a dramatic, cinematic movie poster starring the person (or people) in it, with epic lighting, an atmospheric background and film color grading. Each person keeps the same face, facial features, skin tone, age, hairstyle and hair color. Movie title: {{pedido}}. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$If a movie title was given, it is the only text, spelled exactly, in large cinematic letters; otherwise no text at all. No credits, studio names, real movie titles, logos or watermarks.$g$),

('capa-revista', 'person', 'none (use no text on the cover)',
 $p$Turn this photo into a glossy fashion magazine cover photo of the same person, with professional studio light, an elegant pose and a clean, stylish background. The person keeps the same face, facial features, skin tone, age, hairstyle, hair color and clothing. Magazine title: {{pedido}}. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$If a magazine title was given, it is the only text, spelled exactly, large at the top; otherwise no text at all. No real magazine names, barcodes, logos or watermarks.$g$),

('polaroid', NULL, NULL,
 $p$Show this exact photo as a real instant film print with a white frame and a wider bottom border, lying slightly tilted on a wooden table in soft natural light. Inside the frame is the same photo, unchanged in content, with authentic instant-film colors, soft contrast and a light vintage glow.$p$,
 $g$No text, handwriting, logos or watermarks on the frame or the photo.$g$),

('anos-2000', NULL, NULL,
 $p$Make this photo look like it was taken in the early 2000s with a cheap compact digital camera: direct on-camera flash, slightly washed-out colors, light digital noise and mild blur. The only change is the look of the photo; every person, object and the scene stay the same.$p$,
 $g$Nothing added or removed. No date stamp, text, logos or watermarks. Same framing and aspect ratio.$g$),

('desenho-para-foto', 'drawing', NULL,
 $p$Transform this drawing into a real photograph taken with a camera. Use the drawing only as a guide for what is in the scene and where: each drawn thing becomes a real, physical, life-size version of itself in a real place with natural daylight (a drawn house becomes a real house on a real street, a drawn tree a real tree, a drawn dog a real dog, a drawn sun becomes real bright sunlight in a real sky, with no drawn sun shape). The photo fills the whole frame; there is no paper, table, crayon, drawing or illustration anywhere in it.$p$,
 $g$Photorealistic. Only what is in the drawing. No text, letters, logos or watermarks.$g$),

-- ============================ Estilos ============================
('animacao-3d', NULL, NULL,
 $p$Redraw this photo as a high-quality 3D animated movie still, with soft rounded shapes, expressive eyes, subsurface-scattered skin and warm cinematic light. Everything stays recognizable and in the same place: same subjects, faces, skin tones, hairstyles, clothing colors, poses, objects, background and composition. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Original character design, not a copy of any existing character or studio. Nothing added. No text, logos or watermarks.$g$),

('anime', NULL, NULL,
 $p$Redraw this photo as a Japanese anime illustration with clean line art, cel shading, vivid colors and a soft painted background. Everything stays recognizable and in the same place: same subjects, faces, skin tones, hairstyles, hair colors, clothing, poses, objects and composition.$p$,
 $g$Original artwork, not a copy of any existing character. Nothing added. No text, logos or watermarks.$g$),

('aquarela', NULL, NULL,
 $p$Turn this photo into a delicate watercolor painting on textured paper, with soft washes, gentle color bleeding and fine pencil details. Keep the same subjects, faces, poses, objects and composition, each one recognizable.$p$,
 $g$Nothing added. No text, signatures, logos or watermarks.$g$),

('pintura-oleo', NULL, NULL,
 $p$Turn this photo into a classic oil painting on canvas, with thick, textured brushstrokes, rich colors and soft museum-style light. Keep the same subjects, faces, poses, objects and composition, each one recognizable.$p$,
 $g$Nothing added. No text, signatures, frames, logos or watermarks.$g$),

('desenho-lapis', NULL, NULL,
 $p$Turn this photo into a detailed graphite pencil drawing on white paper, with fine hatching, soft shading and expressive lines. Keep the same subjects, faces, poses, objects and composition, each one recognizable.$p$,
 $g$Black-and-white pencil only. Nothing added. No text, signatures, logos or watermarks.$g$),

('quadrinhos', NULL, NULL,
 $p$Redraw this photo as a comic book illustration with bold black ink outlines, cel shading, halftone dot textures and vibrant colors. Keep the same subjects, faces, skin tones, hairstyles, clothing, poses, objects and composition, each one recognizable.$p$,
 $g$Original artwork. Nothing added. No text, speech balloons, sound effects, logos or watermarks.$g$),

('pop-art', NULL, NULL,
 $p$Turn this photo into a 1960s pop art print with bold flat colors, strong black outlines, Ben-Day dots and a bright contrasting background. Keep the same subjects, faces, hair, clothing, poses and composition, each one recognizable.$p$,
 $g$Nothing added. No text, letters, logos or watermarks.$g$),

('pixel-art', NULL, NULL,
 $p$Turn this photo into detailed retro 16-bit pixel art, like a classic video game scene, with a limited color palette and crisp square pixels. Keep the same subjects, poses, colors and composition, each one recognizable by its shape, hair and clothing. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Original artwork. Nothing added. No text, score, interface, logos or watermarks.$g$),

('massinha', NULL, NULL,
 $p$Turn this photo into a handmade clay stop-motion scene: the same subjects and objects sculpted from modeling clay with visible fingerprints and soft rounded shapes, in a handcrafted miniature version of the same setting with warm, soft light. Keep the same poses, colors and composition, each one recognizable. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Original characters. Nothing added. No text, logos or watermarks.$g$),

('neon', NULL, NULL,
 $p$Relight this photo as a cinematic futuristic night scene with vivid pink, purple and cyan neon light, glowing reflections and light haze. The only change is the lighting, colors and night atmosphere; every subject, face, object and the composition stay the same.$p$,
 $g$Photorealistic. Nothing added; no new people. No readable signs, text, logos or watermarks. Same framing.$g$),

-- ============================ Personagens ============================
('super-heroi', 'person', NULL,
 $p$Turn the person (or people) in this photo into superheroes: change only their clothing to a sleek original superhero suit in deep blue and silver with a smooth, plain chest and a flowing cape, and replace the background with an epic city skyline at sunset. Each person keeps the same face, facial features, skin tone, age, expression, hairstyle, pose, size and position, with matching dramatic light. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic. The suit has no emblem, symbol, letter or logo of any kind, especially not on the chest. No new people. No text or watermarks.$g$),

('astronauta', 'person', NULL,
 $p$Turn the person (or people) in this photo into astronauts: change only their clothing to a detailed, plain white space suit with no flags or patches, with the helmet visor open so the face is fully visible, and replace the background with outer space with Earth glowing behind. Each person keeps the same face, facial features, skin tone, age, expression, hairstyle, pose, size and position. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic. The suit has no flags, patches, agency logos, names or text. No new people. No watermarks.$g$),

('realeza', 'person', NULL,
 $p$Turn the person (or people) in this photo into royalty: change only their clothing to elegant royal attire with a velvet cape, gold embroidery and a jeweled crown, and replace the background with a grand palace hall with warm light. Each person keeps the same face, facial features, skin tone, age, expression, hairstyle, pose, size and position. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic. No new people. No text, logos or watermarks.$g$),

('anos-80', 'person', NULL,
 $p$Turn this into a 1980s photo of the same person (or people): change only their clothing and hairstyle to authentic 1980s fashion, and give the photo the look of 1980s film with warm faded colors and soft grain. Each person keeps the same face, facial features, skin tone, age, expression, pose, size and position; the place stays the same. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic. No new people. No date stamp, text, logos or watermarks. Same framing.$g$),

-- ============================ Pets ============================
('pet-humano', 'pet', NULL,
 $p$Reimagine the pet in this photo as a human adult in the same place, pose and mood: hair color and texture inspired by the fur, eye color like the pet's eyes, an expression that matches its personality, and casual clothes in the pet's main colors (a collar becomes a matching accessory). The background, light and framing stay the same.$p$,
 $g$Photorealistic adult, friendly and wholesome. Only one person per pet. No text, logos or watermarks.$g$),

('pet-realeza', 'pet', NULL,
 $p$Turn this pet into a regal Renaissance oil painting portrait: the same animal wearing an ornate royal cape with gold embroidery and a jeweled collar, sitting proudly on a velvet cushion against a dark classic painted background. The pet keeps the same breed, face, fur colors, markings, eye color and ear shape.$p$,
 $g$Classic oil painting. No people. No text, signatures, logos or watermarks.$g$),

('pet-fantasia', 'pet', 'a cute bee costume with little wings and antennae',
 $p$Dress the pet in this photo in {{pedido}}, well fitted to its body and pose. Change nothing else: same breed, face, fur colors, markings, eyes, expression and pose, and the same background, light and framing.$p$,
 $g$Photorealistic. No emblems of existing characters. No new people or animals. No text, logos or watermarks.$g$),

-- ============================ Casa e lugares ============================
('decorar', 'room', 'a cozy modern Scandinavian style with light wood, white walls, soft textiles and green plants',
 $p$Redecorate this room in {{pedido}}: replace the furniture, rugs, curtains, lamps and decor with a harmonious, realistic interior design. The architecture stays exactly the same: the same walls, windows, doors, ceiling, floor area, room size, camera position and perspective.$p$,
 $g$Photorealistic interior photography. No people or animals. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('mobiliar', 'room', 'a comfortable, modern living room with a sofa, coffee table, rug, plants and lamps',
 $p$Furnish this room as {{pedido}}, with realistically sized furniture placed sensibly on the floor with correct perspective and natural shadows. The architecture stays exactly the same: the same walls, wall colors, windows, doors, floor, ceiling, room size, camera position and perspective.$p$,
 $g$Photorealistic interior photography. No people or animals. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('pintar-parede', NULL, 'a soft sage green',
 $p$Repaint the main walls (or the house facade) in {{pedido}}, with a realistic matte paint finish that keeps the wall texture, shadows and light. Change nothing else: windows, doors, trims, floor, furniture, plants, objects, people (if any), camera position and composition stay the same.$p$,
 $g$Photorealistic. Nothing added. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('foto-imovel', NULL, NULL,
 $p$Turn this into a bright, professional real estate photo: straighten vertical lines, balance the exposure so the interior and the window view are both visible, brighten with clean natural daylight and true white walls, and remove small clutter such as cables and papers. The property stays exactly as it is: same architecture, rooms, furniture, materials, colors and layout.$p$,
 $g$Photorealistic and honest; no added rooms, furniture, views or features. No people. No text, logos or watermarks.$g$),

('jardim', NULL, NULL,
 $p$Turn the outdoor area in this photo into a beautiful, well-kept garden: a healthy green lawn, colorful flower beds, shrubs, a few small trees and stone paths, suited to a tropical climate. The house, walls, fences, structures, people (if any), camera position and perspective stay exactly the same.$p$,
 $g$Photorealistic. No new people or animals. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('noite', NULL, NULL,
 $p$Change this scene to night: a deep blue night sky, warm light glowing from windows and lamps, and realistic night lighting on every surface. The only change is the time of day; every person, object, building and the composition stay exactly the same.$p$,
 $g$Photorealistic. Nothing added; no new people. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('por-do-sol', NULL, NULL,
 $p$Change the light in this photo to a golden-hour sunset: a warm orange and pink sky, soft golden sunlight from low on the horizon, long gentle shadows and a warm glow on surfaces. The only change is the light and sky; every person, object, building and the composition stay exactly the same.$p$,
 $g$Photorealistic. Nothing added; no new people. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('trocar-ceu', NULL, 'a clear, bright blue sky with a few soft white clouds',
 $p$Replace only the sky with {{pedido}}, adjusting the light and reflections of the scene to match it naturally, with clean edges around trees, hair and rooftops. Everything below the sky stays exactly the same.$p$,
 $g$Photorealistic. Nothing added. No text, logos or watermarks. Same framing and aspect ratio.$g$),

('estacao', NULL, 'autumn, with golden and red leaves on the trees and on the ground',
 $p$Change the season of this scene to {{pedido}}, changing only the vegetation, ground, sky and light to match. Every person, object, building and the composition stay exactly the same.$p$,
 $g$Photorealistic. Nothing added; no new people. No text, logos or watermarks. Same framing and aspect ratio.$g$),

-- ============================ Datas especiais ============================
('carnaval', 'person', NULL,
 $p$Turn this into a Brazilian street carnival photo: add colorful confetti and streamers in the air, a glittery headband or colorful necklace on each person over their own clothes, and festive carnival decorations in the background. Each person keeps the same face, facial features, skin tone, age, expression, hairstyle, pose, size and position.$p$,
 $g$Photorealistic and family-friendly. No new people in the foreground. No text, logos or watermarks. Same framing.$g$),

('pascoa', 'person', NULL,
 $p$Turn this into an Easter photo: add soft white bunny-ear headbands on each person and a few colorful chocolate Easter eggs, a basket and spring flowers in the scene, in warm soft light. Each person keeps the same face, facial features, skin tone, age, expression, hairstyle, clothing and pose; the place and framing stay the same.$p$,
 $g$Photorealistic. No new people or animals. No text, logos or watermarks. Same framing.$g$),

('dia-das-maes', NULL, NULL,
 $p$Turn this photo into an elegant Mother's Day card: the photo, unchanged, framed in the center, surrounded by delicate pink and white flowers and soft watercolor textures, with "Feliz Dia das Mães" written above it in beautiful script lettering. The photo itself keeps the same people, faces and scene with nothing changed.$p$,
 $g$The only text is "Feliz Dia das Mães", spelled exactly. No other words, logos or watermarks.$g$),

('dia-dos-pais', NULL, NULL,
 $p$Turn this photo into a stylish Father's Day card: the photo, unchanged, framed in the center, with a classic design in navy blue, wood and gold tones, and "Feliz Dia dos Pais" written above it in elegant lettering. The photo itself keeps the same people, faces and scene with nothing changed.$p$,
 $g$The only text is "Feliz Dia dos Pais", spelled exactly. No other words, logos or watermarks.$g$),

('namorados', 'person', NULL,
 $p$Turn this into a romantic photo: add warm candlelight, soft string lights, a few red roses and a gentle bokeh of light in the background, with a warm golden glow. The people keep the same faces, facial features, skin tones, ages, expressions, hair, clothing and poses; the camera angle and framing stay the same.$p$,
 $g$Photorealistic and tasteful. No new people. No text, logos or watermarks. Same framing.$g$),

('festa-junina', 'person', NULL,
 $p$Turn this into a Brazilian Festa Junina photo: change only the clothing of each person to a traditional festive outfit (colorful checkered shirt or patterned dress with patches, and a straw hat), and replace the background with a lively arraial at night with colorful paper bunting flags, warm string lights and a bonfire glow. Each person keeps the same face, facial features, skin tone, age, expression, hairstyle, pose, size and position. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic. No fake freckles, missing teeth or face paint. No new people in the foreground. No text, logos or watermarks. Same framing.$g$),

('aniversario', 'person', NULL,
 $p$Turn this into a birthday party photo: add colorful balloons, festive decorations, confetti and a birthday cake with lit candles in front of the person (or people), in a warm, joyful light. Each person keeps the same face, facial features, skin tone, age, expression, hairstyle, clothing and pose; the place and framing stay the same.$p$,
 $g$Photorealistic. No new people. No text, numbers, logos or watermarks, including on the cake and balloons. Same framing.$g$),

('torcida', 'person', NULL,
 $p$Turn this into a Brazil football fan photo: change only the clothing of each person to a plain yellow fan jersey with green trim, add a small Brazilian flag painted on one cheek, and replace the background with a cheering stadium waving green and yellow flags under bright lights. Each person keeps the same face, facial features, skin tone, age, expression, hairstyle, pose, size and position. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic. No crests, federation or sponsor logos, numbers or text on the jersey. No new people in the foreground. No watermarks. Same framing.$g$),

('formatura', 'person', NULL,
 $p$Change only the clothing of the person to a black graduation gown and a square graduation cap with a tassel, holding a rolled diploma tied with a ribbon, and replace the background with a softly blurred, elegant graduation ceremony. The person keeps the same face, facial features, skin tone, age, expression, hairstyle, pose, size and position. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic. Plain cap and gown with no numbers, letters, names or logos. No new people in the foreground. No watermarks. Same framing.$g$),

('halloween', 'person', NULL,
 $p$Turn this into a fun, family-friendly Halloween photo: add a witch or wizard hat on each person, glowing carved pumpkins, soft purple and orange lights and light fog in the scene. Each person keeps the same face, facial features, skin tone, age, expression, hairstyle, clothing and pose; the place and framing stay the same.$p$,
 $g$Photorealistic and not scary for children; no blood or gore. No new people. No text, logos or watermarks. Same framing.$g$)

) AS v(slug, req, def, prompt, guard)
WHERE a.slug = v.slug;

-- Prompts v3: rosto igual ao da foto.
--
-- Problema: nas edições com gente, a FLUX.2 redesenhava o rosto (cabelo, maquiagem,
-- super-herói, formatura), e a pessoa saía parecida mas não igual. Nos testes, isso
-- acontecia quando (1) a preservação do rosto vinha no fim do prompt (o guia da BFL:
-- "FLUX.2 pays more attention to what comes first"), (2) o prompt pedia nova luz
-- ("dramatic light", "studio light") e (3) a imagem era reenquadrada.
--
-- Regras da v3: o rosto vem primeiro e por partes; o enquadramento e a luz do rosto
-- ficam travados; chapéus ficam acima da testa; estilos (anime, chibi...) pedem a
-- semelhança mais forte que o estilo permitir.

UPDATE public.atalhos_ia AS a
SET prompt = v.prompt,
    guard_prompt = v.guard,
    updated_at = now()
FROM (VALUES
('trocar-cenario',
 $p$Replace only the background behind the main subject with {{pedido}}. The main subject stays exactly as in the photo, untouched: same shape, colors, details, pose, size and position, and for people the exact same face, skin tone, expression, hair and clothing, with the face keeping its original light. Keep the same framing, camera distance and zoom. Blend the edges and add matching ground shadows so it looks photographed there.$p$,
 $g$Photorealistic. No text, logos or watermarks. Same framing and aspect ratio; no crop or zoom. No extra people or animals. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('montagem',
 $p$Each person keeps exactly the face from their own image, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age, expression, hairstyle and hair color; faces are never mixed or averaged between people. Create one natural photo of the people from {{imagens}} together, {{pedido}}. Each person appears once, with realistic relative heights and faces large and clearly visible, in the same soft daylight on everyone, like a real photo taken at eye level. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic with natural skin texture. No text, logos, watermarks, borders or collage frames. Only the people from the images. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('realcar-beleza',
 $p$Keep the person's identity exactly as in the photo: same face shape, eyes, nose, lips, eyebrows, age, expression and proportions. Apply only a subtle professional skin retouch: gently reduce blemishes, redness, shine and dark circles and even out the skin tone, keeping real skin texture and pores. The hair, makeup, clothing, pose, light, background and framing stay the same.$p$,
 $g$Photorealistic and natural, not plastic or airbrushed. No reshaping of face or body. No text, logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('papainoel',
 $p$The people already in this photo stay exactly as they are: the same faces, expressions, hair, clothes, poses, size and position, and the place, camera angle and framing stay the same. Add one new person to the photo: a friendly, realistic Santa Claus in a red velvet suit with white fur trim, a black belt and a full white beard, standing just behind or beside them, at the same scale and lit by the same light.$p$,
 $g$Photorealistic. Exactly one Santa Claus, who is a new person; nobody already in the photo wears a Santa outfit. No other new people. No text, logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('roupa-noel',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Change only the clothing of each person into a festive Santa Claus outfit: a red velvet jacket with white fur trim, a black belt and a red Santa hat sitting above the forehead, fitted naturally to each body and pose. The hair, poses and background stay the same.$p$,
 $g$Photorealistic with natural fabric texture. No fake beards. No text, logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('gorro-natal',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Put a soft red Santa hat with white fur trim and a white pom-pom on top of the head of each person and pet, sitting above the forehead without covering the eyes or eyebrows, fitted to the head shape and hair, with matching shadows. Change nothing else.$p$,
 $g$Photorealistic. No new people or animals. No text, logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('reveillon',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Change only the clothing of each person to elegant white outfits and replace the background with a beach at night with colorful fireworks in the sky reflected on the sea. The poses, hair, size and position stay the same.$p$,
 $g$Photorealistic. No new people in the foreground. No text, numbers, logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('foto-profissional',
 $p$Keep the person's face exactly as in the photo, so it is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance and head position, so the face stays the same size and angle. Change only the clothing to a well-fitted dark blazer over a plain shirt, and replace the background with a softly blurred neutral gray office backdrop. The hairstyle, hair color and pose stay the same. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic with natural skin texture. One person only. No text, logos or watermarks. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('fundo-estudio',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Replace only the background with {{pedido}}, softly and evenly lit. The people stay untouched: same hair, clothing, pose, size, position and the light on their faces, with the same framing.$p$,
 $g$Photorealistic. No new people. No text, logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('trocar-roupa',
 $p$Keep the person's face exactly as in the photo, so it is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Change only the clothing to {{pedido}}, fitted naturally to the body and pose, with realistic fabric, folds and light. The hair, body shape, pose, background and framing stay the same.$p$,
 $g$Photorealistic with natural skin texture. Modest, appropriate clothing. No text, brand logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('provador',
 $p$The person from image 1 keeps their exact face, so they are clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Dress the person from image 1 in the clothing item shown in image 2, reproducing the garment faithfully (same type, cut, color, pattern, print, fabric and details), fitted naturally to their body and pose. Everything else comes from image 1 unchanged: hair, body shape, pose, background and framing.$p$,
 $g$Photorealistic. Only the person from image 1. No text, brand logos or watermarks. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('cor-cabelo',
 $p$Keep the face exactly as in the photo, untouched: same face shape, eyes, nose, lips, eyebrows (with their original color), skin tone, skin texture, age and expression. Change only the color of the hair strands to {{pedido}}, natural and salon-quality, with realistic shine. The haircut, length, volume, hairline, clothing, pose, background and framing stay the same.$p$,
 $g$Photorealistic. No text, logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('corte-cabelo',
 $p$Keep the face exactly as in the photo, untouched: same face shape, eyes, nose, lips, eyebrows, ears, skin tone, skin texture, age and expression. Change only the hairstyle to {{pedido}}, natural and realistic, in the person's current hair color and texture. The clothing, pose, background and framing stay the same.$p$,
 $g$Photorealistic. No text, logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('maquiagem',
 $p$Keep the person's face exactly as in the photo: same face shape, eyes, nose, lip shape, eyebrow shape, skin tone, age and the same expression, with the mouth and smile unchanged. Apply {{pedido}} on top of this face like real, professionally applied makeup, with natural skin texture visible underneath. The hair, clothing, pose, light, background and framing stay the same.$p$,
 $g$Photorealistic and natural. No reshaping of the face. No text, logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('barba',
 $p$Keep the person's face exactly as in the photo: same face shape, jawline, eyes, nose, lips, eyebrows, skin tone, age and expression. Change only the facial hair to {{pedido}}, realistic and matching the person's natural hair color. The hair, clothing, pose, background and framing stay the same.$p$,
 $g$Photorealistic. No text, logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('oculos',
 $p$Keep the person's face exactly as in the photo: same face shape, eyes, eye color, nose, lips, eyebrows, skin tone, age and expression. Change only the eyewear: {{pedido}}, fitted to the face with correct perspective, reflections and shadows (if asked to remove glasses, show the same eyes naturally with no marks). The hair, clothing, pose, background and framing stay the same.$p$,
 $g$Photorealistic. No text, brand logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('tatuagem',
 $p$Keep the person's face exactly as in the photo, so it is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Add {{pedido}} as a real healed tattoo in the skin, following the body's curves, skin texture and light. The body, skin tone, clothing, pose, background and framing stay the same.$p$,
 $g$Photorealistic. No words or letters in the tattoo unless asked. No logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('envelhecer',
 $p$Each person must stay clearly recognizable as the same individual: same face shape, bone structure, eye shape and color, nose, lips, skin tone and expression. Age them by about 30 years, realistically and gracefully: natural wrinkles and expression lines, partly gray or white hair and mature skin texture. The clothing, pose, background and framing stay the same.$p$,
 $g$Photorealistic and respectful. No text, logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('rejuvenescer',
 $p$Each adult must stay clearly recognizable as the same individual: same ethnicity, skin tone, face shape, bone structure, eye shape and color, nose, lips and smile. Make them look about 20 years younger (never younger than 18), with smoother skin, fewer wrinkles and fuller hair of the same natural color. The clothing, pose, background and framing stay the same.$p$,
 $g$Photorealistic with natural skin texture. No text, logos or watermarks. Same framing and aspect ratio. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('foto-3x4',
 $p$Keep the person's face exactly as in the photo, so it is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Turn this into an ID-style head-and-shoulders portrait of this same person, facing the camera, centered, eyes open, with a calm expression close to the original, on a plain, evenly lit white background. The hairstyle, hair color and clothing stay the same. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic, no beautification. One person only. No text, logos, borders or watermarks. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('capa-revista',
 $p$Keep the person's face exactly as in the photo, so it is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Turn this photo into a glossy fashion magazine cover photo of this same person, with a clean, stylish background and elegant color grading, keeping the pose and framing close to the original. The hairstyle, hair color and clothing stay the same. Magazine title: {{pedido}}. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$If a magazine title was given, it is the only text, spelled exactly, large at the top; otherwise no text at all. No real magazine names, barcodes, logos or watermarks. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('poster-filme',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Turn this photo into a dramatic, cinematic movie poster starring these same people, with an atmospheric background and film color grading, keeping their poses and the framing close to the original. The hairstyles and hair colors stay the same. Movie title: {{pedido}}. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$If a movie title was given, it is the only text, spelled exactly, in large cinematic letters; otherwise no text at all. No credits, studio names, real movie titles, logos or watermarks. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('super-heroi',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Change only the clothing of each person to a sleek original superhero suit in deep blue and silver with a smooth, plain chest and a flowing cape, and replace the background with an epic city skyline at sunset. The hairstyle, pose, size and position stay the same. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic. The suit has no emblem, symbol, letter or logo of any kind, especially not on the chest. No new people. No text or watermarks. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('astronauta',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Change only the clothing of each person to a detailed, plain white space suit with no flags or patches and no helmet on the head, and replace the background with outer space with Earth glowing behind. The hairstyle, pose, size and position stay the same. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic. The suit has no flags, patches, agency logos, names or text. No new people. No watermarks. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('realeza',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Change only the clothing of each person to elegant royal attire with a velvet cape and gold embroidery, add a jeweled crown on top of the head, and replace the background with a grand palace hall with warm light. The hairstyle, pose, size and position stay the same. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic. No new people. No text, logos or watermarks. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('anos-80',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Change only the clothing and hairstyle of each person to authentic 1980s fashion, and give the photo the look of 1980s film with warm faded colors and soft grain. The pose, size, position and the place stay the same. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic. No new people. No date stamp, text, logos or watermarks. Same framing. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('carnaval',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Turn this into a Brazilian street carnival photo: add colorful confetti and streamers in the air, a glittery headband or colorful necklace on each person over their own clothes, and festive carnival decorations in the background. The hair, poses, size and position stay the same.$p$,
 $g$Photorealistic and family-friendly. No new people in the foreground. No text, logos or watermarks. Same framing. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('pascoa',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Turn this into an Easter photo: add soft white bunny-ear headbands on each person and a few colorful chocolate Easter eggs, a basket and spring flowers in the scene. The hair, clothing, poses and place stay the same.$p$,
 $g$Photorealistic. No new people or animals. No text, logos or watermarks. Same framing. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('namorados',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Turn this into a romantic photo: add warm candlelight, soft string lights, a few red roses and a gentle bokeh of light in the background. The hair, clothing, poses and camera angle stay the same.$p$,
 $g$Photorealistic and tasteful. No new people. No text, logos or watermarks. Same framing. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('festa-junina',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Change only the clothing of each person to a traditional Festa Junina outfit (colorful checkered shirt or patterned dress with patches, and a straw hat), and replace the background with a lively arraial at night with colorful paper bunting flags and warm string lights. The hairstyle, pose, size and position stay the same. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic. No fake freckles, missing teeth or face paint. No new people in the foreground. No text, logos or watermarks. Same framing. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('aniversario',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Turn this into a birthday party photo: add colorful balloons, festive decorations, confetti and a birthday cake with lit candles in front of the people. The hair, clothing, poses and place stay the same.$p$,
 $g$Photorealistic. No new people. No text, numbers, logos or watermarks, including on the cake and balloons. Same framing. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('torcida',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Change only the clothing of each person to a plain yellow fan jersey with green trim, and replace the background with a cheering stadium waving green and yellow flags under bright lights. The hairstyle, pose, size and position stay the same. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic. No crests, federation or sponsor logos, numbers or text on the jersey. No new people in the foreground. No watermarks. Same framing. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('formatura',
 $p$Keep the person's face exactly as in the photo, so it is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Change only the clothing to a black graduation gown, add a square graduation cap with a tassel on top of the head and a rolled diploma tied with a ribbon in the hands, and replace the background with a softly blurred, elegant graduation ceremony. The hairstyle, pose, size and position stay the same. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Photorealistic. Plain cap and gown with no numbers, letters, names or logos. No new people in the foreground. No watermarks. Same framing. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('halloween',
 $p$Keep every person's face exactly as in the photo, so each one is clearly the same real individual: same face shape, eyes, nose, lips, eyebrows, skin tone, skin texture, age and expression. Keep the same framing, camera distance, zoom and head position, so each face stays the same size and angle and keeps its original light. Turn this into a fun, family-friendly Halloween photo: add a witch or wizard hat on top of each person's head, glowing carved pumpkins, soft purple and orange lights in the background and light fog. The hair, clothing, poses and place stay the same.$p$,
 $g$Photorealistic and not scary for children; no blood or gore. No new people. No text, logos or watermarks. Same framing. Faces are not redrawn, slimmed, smoothed or beautified; natural skin texture stays.$g$),

('neon',
 $p$Relight this photo as a cinematic futuristic night scene with vivid pink, purple and cyan neon light, glowing reflections and light haze. The only change is the lighting, colors and night atmosphere: every face keeps its exact identity, features and expression, and every subject, object and the composition stay the same.$p$,
 $g$Photorealistic. Nothing added; no new people. No readable signs, text, logos or watermarks. Same framing.$g$),

('chibi',
 $p$Keep each person's likeness as close to the photo as the style allows, so friends would recognize them instantly: same face shape, eye shape, nose, lips, skin tone, hairstyle and hair color. Redraw the person (or people) in this photo as adorable chibi-style 3D characters with big heads, small cute bodies and large expressive eyes, in a soft pastel version of the same scene. Each one stays recognizable: same face shape, skin tone, hairstyle, hair color, clothing colors and pose. Same number of people. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Original character design, not a copy of any existing character. No text, logos or watermarks.$g$),

('caricatura',
 $p$Keep each person's likeness as close to the photo as the style allows, so friends would recognize them instantly: same face shape, eye shape, nose, lips, skin tone, hairstyle and hair color. Redraw this exact photo as a friendly, flattering caricature in colorful digital painting style, with a bigger head, a slightly exaggerated smile and the most distinctive features, on a small body, over a simple colorful background. Draw exactly the same people as in the photo and no one else: if there is one person, the caricature shows only that one person. Each one stays clearly recognizable: same face, skin tone, hairstyle, hair color and clothing. Affectionate, never mocking. Add nothing to the faces: no glasses or beards that are not in the photo.$p$,
 $g$Only the people from the photo; no extra people, children or characters. No text, signatures, logos or watermarks.$g$),

('bonequinho',
 $p$Keep each person's likeness as close to the photo as the style allows, so friends would recognize them instantly: same face shape, eye shape, nose, lips, skin tone, hairstyle and hair color. Turn the person (or people) in this photo into a highly detailed 1/7 scale collectible figure on a round clear acrylic base, standing on a computer desk in a realistic room with soft natural light, with a colorful collectible box with an illustration of the same figure behind it. The figure keeps the person's exact likeness: same face, facial features, skin tone, hairstyle, hair color, clothing, accessories and pose, in painted PVC. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Realistic product photo of a figure. No real people in the scene. No text, letters, brand names, logos or watermarks.$g$),

('boneco-caixa',
 $p$Keep each person's likeness as close to the photo as the style allows, so friends would recognize them instantly: same face shape, eye shape, nose, lips, skin tone, hairstyle and hair color. Turn the person in this photo into a realistic toy action figure sealed in a retail blister pack: a colorful cardboard backing with a clear plastic bubble, the figure standing in the center and {{pedido}} in compartments beside it. The figure keeps the person's exact likeness: same face, facial features, skin tone, hairstyle, hair color and clothing, in glossy painted plastic. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Realistic toy packaging photo. No text, letters, names, real brand names, logos or watermarks.$g$),

('animacao-3d',
 $p$Keep each person's likeness as close to the photo as the style allows, so friends would recognize them instantly: same face shape, eye shape, nose, lips, skin tone, hairstyle and hair color. Redraw this photo as a high-quality 3D animated movie still, with soft rounded shapes, expressive eyes, subsurface-scattered skin and warm cinematic light. Everything stays recognizable and in the same place: same subjects, faces, skin tones, hairstyles, clothing colors, poses, objects, background and composition. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Original character design, not a copy of any existing character or studio. Nothing added. No text, logos or watermarks.$g$),

('anime',
 $p$Keep each person's likeness as close to the photo as the style allows, so friends would recognize them instantly: same face shape, eye shape, nose, lips, skin tone, hairstyle and hair color. Redraw this photo as a Japanese anime illustration with clean line art, cel shading, vivid colors and a soft painted background. Everything stays recognizable and in the same place: same subjects, faces, skin tones, hairstyles, hair colors, clothing, poses, objects and composition.$p$,
 $g$Original artwork, not a copy of any existing character. Nothing added. No text, logos or watermarks.$g$),

('aquarela',
 $p$Keep each person's likeness as close to the photo as the style allows, so friends would recognize them instantly: same face shape, eye shape, nose, lips, skin tone, hairstyle and hair color. Turn this photo into a delicate watercolor painting on textured paper, with soft washes, gentle color bleeding and fine pencil details. Keep the same subjects, faces, poses, objects and composition, each one recognizable.$p$,
 $g$Nothing added. No text, signatures, logos or watermarks.$g$),

('pintura-oleo',
 $p$Keep each person's likeness as close to the photo as the style allows, so friends would recognize them instantly: same face shape, eye shape, nose, lips, skin tone, hairstyle and hair color. Turn this photo into a classic oil painting on canvas, with thick, textured brushstrokes, rich colors and soft museum-style light. Keep the same subjects, faces, poses, objects and composition, each one recognizable.$p$,
 $g$Nothing added. No text, signatures, frames, logos or watermarks.$g$),

('desenho-lapis',
 $p$Keep each person's likeness as close to the photo as the style allows, so friends would recognize them instantly: same face shape, eye shape, nose, lips, skin tone, hairstyle and hair color. Turn this photo into a detailed graphite pencil drawing on white paper, with fine hatching, soft shading and expressive lines. Keep the same subjects, faces, poses, objects and composition, each one recognizable.$p$,
 $g$Black-and-white pencil only. Nothing added. No text, signatures, logos or watermarks.$g$),

('quadrinhos',
 $p$Keep each person's likeness as close to the photo as the style allows, so friends would recognize them instantly: same face shape, eye shape, nose, lips, skin tone, hairstyle and hair color. Redraw this photo as a comic book illustration with bold black ink outlines, cel shading, halftone dot textures and vibrant colors. Keep the same subjects, faces, skin tones, hairstyles, clothing, poses, objects and composition, each one recognizable.$p$,
 $g$Original artwork. Nothing added. No text, speech balloons, sound effects, logos or watermarks.$g$),

('pop-art',
 $p$Keep each person's likeness as close to the photo as the style allows, so friends would recognize them instantly: same face shape, eye shape, nose, lips, skin tone, hairstyle and hair color. Turn this photo into a 1960s pop art print with bold flat colors, strong black outlines, Ben-Day dots and a bright contrasting background. Keep the same subjects, faces, hair, clothing, poses and composition, each one recognizable.$p$,
 $g$Nothing added. No text, letters, logos or watermarks.$g$),

('pixel-art',
 $p$Keep each person's likeness as close to the photo as the style allows, so friends would recognize them instantly: same face shape, eye shape, nose, lips, skin tone, hairstyle and hair color. Turn this photo into detailed retro 16-bit pixel art, like a classic video game scene, with a limited color palette and crisp square pixels. Keep the same subjects, poses, colors and composition, each one recognizable by its shape, hair and clothing. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Original artwork. Nothing added. No text, score, interface, logos or watermarks.$g$),

('massinha',
 $p$Keep each person's likeness as close to the photo as the style allows, so friends would recognize them instantly: same face shape, eye shape, nose, lips, skin tone, hairstyle and hair color. Turn this photo into a handmade clay stop-motion scene: the same subjects and objects sculpted from modeling clay with visible fingerprints and soft rounded shapes, in a handcrafted miniature version of the same setting with warm, soft light. Keep the same poses, colors and composition, each one recognizable. Add nothing to the face: no glasses, beard or makeup that are not already in the photo.$p$,
 $g$Original characters. Nothing added. No text, logos or watermarks.$g$)
) AS v(slug, prompt, guard)
WHERE a.slug = v.slug;

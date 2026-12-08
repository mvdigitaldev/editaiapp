-- Dicas da câmera com as frases do Fabiano (fotógrafo do Editaí).
-- O app tem áudio gravado com a voz dele para exatamente estes textos;
-- se o texto mudar aqui, o app volta para a voz do celular naquela dica.
UPDATE public.camera_tips SET message = 'Apoie o celular em uma superfície firme ao fotografar à noite.', updated_at = now() WHERE trigger_key = 'too_dark';
UPDATE public.camera_tips SET message = 'Vire de frente para a luz para iluminar melhor seu rosto.', updated_at = now() WHERE trigger_key = 'face_dark';
UPDATE public.camera_tips SET message = 'Posicione a pessoa de frente para a luz.', updated_at = now() WHERE trigger_key = 'backlit';
UPDATE public.camera_tips SET message = 'Segure o celular com as duas mãos para evitar fotos tremidas.', updated_at = now() WHERE trigger_key = 'shaky';
UPDATE public.camera_tips SET message = 'Mantenha a linha do horizonte reta.', updated_at = now() WHERE trigger_key = 'horizon_tilted';

INSERT INTO public.camera_tips (trigger_key, title, message, sort_order) VALUES
  ('selfie_too_close', 'Celular muito perto', 'Afaste o celular do rosto para evitar distorções.', 45),
  ('zoom_high', 'Muito zoom', 'Evite exagerar no zoom digital para não perder qualidade.', 75)
ON CONFLICT (trigger_key) DO NOTHING;

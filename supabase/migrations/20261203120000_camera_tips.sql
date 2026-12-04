-- Câmera do Editaí: textos das dicas (editáveis pelo admin) e chave do módulo.

CREATE TABLE IF NOT EXISTS public.camera_tips (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  -- Situação que dispara a dica. Valores conhecidos pelo app:
  -- tilted, too_dark, face_dark, backlit, shaky
  trigger_key text NOT NULL UNIQUE,
  title text NOT NULL,
  message text NOT NULL,
  -- Explicação longa para a aba "Aprenda" (fase 3).
  detail text,
  sort_order int NOT NULL DEFAULT 0,
  active boolean NOT NULL DEFAULT true,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.camera_tips ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "camera_tips_select_public" ON public.camera_tips;
CREATE POLICY "camera_tips_select_public" ON public.camera_tips
  FOR SELECT
  TO anon, authenticated
  USING (active);

DROP POLICY IF EXISTS "camera_tips_admin_all" ON public.camera_tips;
CREATE POLICY "camera_tips_admin_all" ON public.camera_tips
  FOR ALL
  TO authenticated
  USING (public.is_admin_user())
  WITH CHECK (public.is_admin_user());

INSERT INTO public.camera_tips (trigger_key, title, message, sort_order) VALUES
  ('tilted',    'Deixe o celular reto',   'Alinhe a linha do meio com o horizonte.',          10),
  ('too_dark',  'Está escuro',            'Procure um lugar com mais luz ou ligue o flash.',  20),
  ('face_dark', 'Seu rosto está escuro',  'Vire o rosto para a janela ou para a luz.',        30),
  ('backlit',   'A luz está atrás',       'Mude de lado para a luz bater de frente.',         40),
  ('shaky',     'Segure firme',           'Use as duas mãos e respire antes de tirar.',       50)
ON CONFLICT (trigger_key) DO NOTHING;

INSERT INTO public.app_settings (setting_key, setting_value) VALUES
  ('module_camera_enabled', 'true')
ON CONFLICT (setting_key) DO NOTHING;

-- Filtros da câmera criados pelo Fabiano no estúdio de filtros (admin).
-- Todos os usuários leem os ativos; só admin cria, edita, esconde e apaga.
-- params: valores do "Filtro Editaí" (ver lib/features/camera/domain/editai_grade.dart),
-- só as chaves diferentes de zero, ex.: {"exposure": 0.1, "hslBlueSat": 0.4}.

CREATE TABLE IF NOT EXISTS public.camera_filters (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (char_length(btrim(name)) BETWEEN 1 AND 40),
  params jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(params) = 'object'),
  sort_order int NOT NULL DEFAULT 0,
  active boolean NOT NULL DEFAULT true,
  created_by uuid REFERENCES public.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS camera_filters_active_order_idx
  ON public.camera_filters (active, sort_order);

ALTER TABLE public.camera_filters ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "camera_filters_select" ON public.camera_filters;
CREATE POLICY "camera_filters_select" ON public.camera_filters
  FOR SELECT
  TO anon, authenticated
  USING (active OR public.is_admin_user());

DROP POLICY IF EXISTS "camera_filters_admin_insert" ON public.camera_filters;
CREATE POLICY "camera_filters_admin_insert" ON public.camera_filters
  FOR INSERT
  TO authenticated
  WITH CHECK (public.is_admin_user());

DROP POLICY IF EXISTS "camera_filters_admin_update" ON public.camera_filters;
CREATE POLICY "camera_filters_admin_update" ON public.camera_filters
  FOR UPDATE
  TO authenticated
  USING (public.is_admin_user())
  WITH CHECK (public.is_admin_user());

DROP POLICY IF EXISTS "camera_filters_admin_delete" ON public.camera_filters;
CREATE POLICY "camera_filters_admin_delete" ON public.camera_filters
  FOR DELETE
  TO authenticated
  USING (public.is_admin_user());

GRANT SELECT ON public.camera_filters TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.camera_filters TO authenticated;

-- Os 10 filtros iniciais (tirados das fotos de exemplo do Fabiano).
INSERT INTO public.camera_filters (id, name, params, sort_order) VALUES
  ('c0a1f1a0-0001-4c5e-9a10-000000000001', 'Rosé', '{"exposure": -0.101, "contrast": 0.998, "highlights": -0.048, "shadows": 0.313, "whites": -0.09, "blacks": -0.263, "tint": 0.122, "saturation": 0.404, "vibrance": -0.287, "fade": 0.642, "hslRedHue": 0.08, "hslRedSat": -0.053, "hslRedLum": -0.242, "hslOrangeHue": -0.293, "hslOrangeSat": -0.081, "hslOrangeLum": -0.345, "hslYellowHue": -0.519, "hslYellowSat": -0.535, "hslGreenHue": 0.141, "hslGreenSat": -0.623, "hslGreenLum": -1, "hslAquaHue": 0.071, "hslAquaSat": -0.872, "hslAquaLum": 0.742, "hslBlueHue": -0.512, "hslBlueSat": -0.302, "hslBlueLum": -0.335, "hslPurpleHue": -0.842, "hslPurpleSat": -0.496, "hslPurpleLum": -0.59, "hslMagentaHue": 0.687, "hslMagentaSat": -0.381, "hslMagentaLum": -0.038, "highlightsHue": 0.926, "highlightsSat": 0.197}'::jsonb, 10),
  ('c0a1f1a0-0002-4c5e-9a10-000000000002', 'Dourado', '{"contrast": 0.509, "highlights": 0.136, "shadows": 0.257, "whites": -0.176, "temperature": 0.104, "tint": -0.068, "saturation": 1, "vibrance": -0.053, "fade": 0.465, "hslRedHue": 0.208, "hslRedSat": -0.155, "hslRedLum": -0.603, "hslOrangeHue": -0.134, "hslOrangeSat": -0.146, "hslOrangeLum": -0.257, "hslYellowHue": -0.495, "hslYellowLum": 0.148, "hslGreenHue": 0.196, "hslGreenSat": -0.529, "hslGreenLum": -1, "hslAquaHue": 0.567, "hslAquaSat": 0.378, "hslAquaLum": 0.148, "hslBlueHue": -0.653, "hslBlueSat": -0.127, "hslBlueLum": -0.919, "hslPurpleHue": 0.999, "hslPurpleSat": -0.613, "hslPurpleLum": -1, "hslMagentaHue": 1, "hslMagentaLum": 0.687, "shadowsHue": 0.532, "shadowsSat": 0.11, "highlightsHue": 0.076, "highlightsSat": 0.063}'::jsonb, 20),
  ('c0a1f1a0-0003-4c5e-9a10-000000000003', 'P&B Clássico', '{"contrast": 0.429, "highlights": -0.357, "shadows": -0.1, "blacks": -0.324, "saturation": -1.0, "vignette": 0.69}'::jsonb, 30),
  ('c0a1f1a0-0004-4c5e-9a10-000000000004', 'Viagem', '{"exposure": 0.046, "contrast": 0.691, "highlights": -0.411, "shadows": 0.776, "whites": -0.235, "blacks": -0.631, "temperature": 0.29, "tint": 0.076, "saturation": 0.771, "vibrance": 0.994, "fade": 0.895, "hslRedHue": 0.232, "hslRedSat": -0.263, "hslRedLum": -0.423, "hslOrangeHue": -0.316, "hslOrangeSat": -0.436, "hslOrangeLum": 0.205, "hslYellowHue": -0.976, "hslYellowSat": -0.601, "hslYellowLum": 0.866, "hslGreenHue": -0.538, "hslGreenSat": -0.951, "hslGreenLum": -0.28, "hslAquaHue": 0.299, "hslAquaSat": -0.658, "hslAquaLum": -0.417, "hslBlueHue": -0.784, "hslBlueSat": 1, "hslBlueLum": -1, "hslPurpleHue": -1, "hslPurpleLum": -1, "hslMagentaHue": 0.758, "hslMagentaSat": -0.741, "hslMagentaLum": -1, "sharpness": 0.224, "clarity": 0.208, "shadowsSat": 0.672, "highlightsHue": 0.618, "highlightsSat": 0.226}'::jsonb, 40),
  ('c0a1f1a0-0005-4c5e-9a10-000000000005', 'Dramático', '{"exposure": -0.062, "contrast": -0.387, "highlights": -0.261, "shadows": 0.205, "whites": 0.585, "blacks": 0.181, "temperature": 0.367, "tint": 0.057, "saturation": 0.189, "vibrance": 0.91, "vignette": 0.146, "hslRedHue": -0.051, "hslRedLum": 0.536, "hslOrangeHue": -0.088, "hslOrangeLum": 0.758, "hslYellowSat": -0.058, "hslYellowLum": 0.117, "hslGreenHue": -0.345, "hslGreenLum": 0.829, "hslAquaHue": 0.45, "hslAquaSat": 0.359, "hslAquaLum": 0.073, "hslBlueHue": -0.136, "hslBlueSat": 0.633, "hslBlueLum": -1, "hslPurpleHue": -1, "hslPurpleSat": 0.988, "hslPurpleLum": 0.405, "hslMagentaHue": -0.142, "hslMagentaSat": 0.334, "hslMagentaLum": 0.125, "sharpness": 0.332, "clarity": 0.242, "shadowsHue": 0.064, "shadowsSat": 0.557, "highlightsHue": 0.575, "highlightsSat": 0.786}'::jsonb, 50),
  ('c0a1f1a0-0006-4c5e-9a10-000000000006', 'Verão', '{"contrast": 0.479, "highlights": 0.118, "shadows": 0.428, "whites": 0.035, "blacks": -0.979, "temperature": 0.136, "tint": -0.046, "saturation": 0.303, "vibrance": 0.189, "fade": 0.62, "vignette": 0.034, "hslRedHue": 0.107, "hslRedSat": 0.072, "hslRedLum": -0.58, "hslOrangeHue": -0.218, "hslOrangeSat": 0.071, "hslOrangeLum": -0.116, "hslYellowHue": -0.046, "hslYellowSat": 0.245, "hslYellowLum": -0.236, "hslGreenHue": -0.644, "hslGreenSat": -0.951, "hslGreenLum": -0.495, "hslAquaHue": -0.073, "hslAquaSat": -0.415, "hslAquaLum": -0.732, "hslBlueHue": -0.441, "hslBlueSat": 0.203, "hslBlueLum": -0.997, "hslPurpleHue": 0.484, "hslPurpleSat": -0.106, "hslPurpleLum": -0.35, "hslMagentaHue": 0.301, "hslMagentaSat": -0.488, "hslMagentaLum": -0.147, "sharpness": 0.046, "clarity": 0.033, "shadowsHue": 0.535, "shadowsSat": 0.318, "highlightsHue": 0.082, "highlightsSat": 0.057}'::jsonb, 60),
  ('c0a1f1a0-0007-4c5e-9a10-000000000007', 'Gourmet', '{"exposure": 0.232, "contrast": 0.132, "highlights": -0.07, "shadows": 0.29, "whites": -0.094, "blacks": -0.182, "temperature": 0.203, "saturation": 0.357, "vibrance": 0.386, "fade": 0.108, "vignette": 0.139, "hslRedHue": 0.118, "hslRedSat": 0.164, "hslRedLum": -0.645, "hslOrangeHue": -0.135, "hslOrangeSat": 0.071, "hslOrangeLum": 0.293, "hslYellowHue": 0.093, "hslYellowSat": 0.116, "hslYellowLum": -0.087, "hslGreenHue": 0.458, "hslGreenSat": -0.708, "hslGreenLum": -0.34, "hslBlueHue": 0.07, "hslBlueSat": 0.051, "hslBlueLum": -0.031, "hslPurpleHue": 0.355, "hslPurpleSat": -0.103, "hslPurpleLum": 0.124, "hslMagentaHue": 0.7, "hslMagentaSat": -0.367, "hslMagentaLum": 0.33, "sharpness": 0.137, "clarity": 0.175, "shadowsHue": 0.576, "shadowsSat": 0.354, "highlightsHue": 0.148, "highlightsSat": 0.136}'::jsonb, 70),
  ('c0a1f1a0-0008-4c5e-9a10-000000000008', 'Pôr do sol', '{"exposure": 0.083, "highlights": -0.31, "shadows": 0.265, "whites": -0.188, "blacks": 0.031, "temperature": 0.348, "tint": 0.33, "saturation": 0.542, "vibrance": 0.95, "fade": 0.039, "hslRedHue": 0.248, "hslRedSat": -0.206, "hslRedLum": -0.402, "hslOrangeHue": 0.076, "hslOrangeLum": -0.039, "hslYellowHue": -0.042, "hslYellowSat": -0.102, "hslYellowLum": 1, "hslGreenSat": 0.14, "hslGreenLum": -0.098, "hslBlueHue": -0.111, "hslBlueSat": 0.526, "hslBlueLum": -0.432, "hslPurpleSat": 0.424, "hslPurpleLum": -0.25, "hslMagentaHue": 1, "hslMagentaSat": 0.106, "hslMagentaLum": 1, "sharpness": 0.263, "clarity": 0.239, "highlightsHue": 0.988, "highlightsSat": 0.417}'::jsonb, 80),
  ('c0a1f1a0-0009-4c5e-9a10-000000000009', 'Cinema', '{"exposure": 0.206, "highlights": 0.151, "shadows": -0.318, "whites": 0.137, "blacks": 0.804, "temperature": -0.044, "tint": -0.079, "saturation": 0.31, "vibrance": 0.096, "vignette": 0.475, "hslRedHue": 0.473, "hslRedSat": 0.117, "hslOrangeHue": -0.36, "hslOrangeSat": 0.033, "hslOrangeLum": 0.587, "hslYellowHue": -0.818, "hslYellowLum": 0.57, "hslGreenHue": 0.689, "hslGreenSat": -0.18, "hslGreenLum": -0.792, "hslAquaHue": -0.344, "hslAquaSat": 0.359, "hslAquaLum": 0.113, "hslBlueHue": -0.999, "hslBlueSat": 0.676, "hslBlueLum": -0.091, "hslPurpleHue": -0.998, "hslPurpleSat": -0.191, "hslPurpleLum": -0.569, "hslMagentaHue": 0.882, "hslMagentaSat": -0.776, "hslMagentaLum": -0.709, "shadowsHue": 0.827, "shadowsSat": 0.119, "highlightsHue": 0.84, "highlightsSat": 0.248}'::jsonb, 90),
  ('c0a1f1a0-0010-4c5e-9a10-000000000010', 'Roma', '{"exposure": -0.071, "contrast": 0.803, "highlights": 0.081, "shadows": 0.413, "whites": -0.185, "blacks": -0.417, "tint": -0.081, "saturation": 0.308, "vibrance": -0.045, "fade": 0.874, "vignette": 0.438, "hslRedHue": 0.176, "hslRedSat": -0.061, "hslRedLum": -0.105, "hslOrangeHue": -0.411, "hslOrangeSat": -0.079, "hslOrangeLum": -0.379, "hslYellowHue": -0.661, "hslYellowSat": -0.318, "hslYellowLum": 0.117, "hslGreenHue": 0.571, "hslGreenSat": -0.462, "hslGreenLum": 0.35, "hslAquaHue": 0.547, "hslAquaSat": -0.259, "hslAquaLum": 1, "hslBlueHue": -0.708, "hslBlueSat": -0.075, "hslBlueLum": -0.473, "hslPurpleHue": -1, "hslPurpleSat": -0.541, "hslPurpleLum": -0.953, "hslMagentaHue": 0.18, "hslMagentaSat": 0.534, "hslMagentaLum": -1, "shadowsHue": 0.796, "shadowsSat": 0.11, "highlightsSat": 0.369}'::jsonb, 100)
ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name, params = EXCLUDED.params, sort_order = EXCLUDED.sort_order, updated_at = now();

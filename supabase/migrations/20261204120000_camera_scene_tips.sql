-- Câmera do Editaí — Fase B: dicas por cena (IA do aparelho) e novos alertas.
-- Textos editáveis pelo admin; o app usa os padrões se a linha não existir.

INSERT INTO public.camera_tips (trigger_key, title, message, sort_order) VALUES
  ('horizon_tilted',  'O horizonte está inclinado',   'Gire o celular de leve até o mar ou o chão ficar reto.',      15),
  ('eyes_closed',     'Alguém fechou os olhos',       'Espere um instante e tire de novo.',                          45),
  ('scene_child',     'Fique na altura da criança',   'Abaixe-se até os olhos dela. A foto fica muito mais bonita.', 100),
  ('scene_pet',       'Abaixe-se até o bichinho',     'Na altura dos olhos dele a foto fica mais viva.',             110),
  ('scene_food',      'Comida fica linda com janela', 'Fotografe de cima ou de lado, perto da luz natural.',         120),
  ('scene_sunset',    'Pôr do sol',                   'Toque no céu para as cores ficarem mais fortes.',             130),
  ('scene_landscape', 'Paisagem',                     'Deixe o horizonte numa linha da grade, não no meio.',         140),
  ('scene_document',  'Documento',                    'Fique bem em cima do papel e cuidado com a sua sombra.',      150),
  ('scene_flower',    'Flor',                         'Chegue pertinho e toque na flor para focar.',                 160),
  ('scene_portrait',  'Retrato',                      'Deixe um pouco de espaço acima da cabeça da pessoa.',         170),
  ('scene_selfie',    'Selfie mais bonita',           'Segure o celular um pouco acima dos olhos.',                  180)
ON CONFLICT (trigger_key) DO NOTHING;

import 'dart:math' as math;

/// "Filtro Editaí": a receita de um filtro da câmera.
///
/// A mesma conta roda em três lugares e precisa dar o mesmo resultado:
/// - prévia ao vivo: `shaders/editai_grade.frag` (GPU, Flutter);
/// - foto no iPhone: `GradeRenderer.swift` (Core Image);
/// - foto no Android: `Grade.kt`.
/// Ao mudar uma fórmula, mude nos três (e em `test/camera/editai_grade_test.dart`).
///
/// Todos os valores vão de -1 a 1 (ou 0 a 1), 0 = sem efeito.
class EditaiGrade {
  const EditaiGrade([this.values = const {}]);

  final Map<String, double> values;

  double operator [](String key) => values[key] ?? 0;

  bool get isIdentity => values.values.every((v) => v.abs() < 1e-4);

  EditaiGrade copyWith(String key, double value) =>
      EditaiGrade({...values, key: value});

  /// Só os valores diferentes de zero (para salvar no banco).
  Map<String, double> toJson() => {
        for (final e in values.entries)
          if (e.value.abs() >= 1e-4)
            e.key: double.parse(e.value.toStringAsFixed(3)),
      };

  factory EditaiGrade.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const EditaiGrade();
    return EditaiGrade({
      for (final e in json.entries)
        if (e.value is num && gradeParamByKey.containsKey(e.key))
          e.key: (e.value as num).toDouble().clamp(
                gradeParamByKey[e.key]!.min,
                gradeParamByKey[e.key]!.max,
              ),
    });
  }

  /// Valores na ordem dos uniforms do shader e dos argumentos nativos.
  List<double> get packed => [for (final k in gradeUniformOrder) this[k]];

  /// Aproximação só com matriz de cor (Android sem GPU para o shader,
  /// miniaturas). Cobre exposição, temperatura, contraste e saturação.
  List<double> approxColorMatrix() {
    final e = math.pow(2, this['exposure']).toDouble();
    final t = this['temperature'], ti = this['tint'];
    final r = e * (1 + 0.18 * t + 0.06 * ti);
    final g = e * (1 - 0.12 * ti);
    final b = e * (1 - 0.18 * t + 0.06 * ti);
    final c = 1 + 0.6 * this['contrast'];
    final off = 128 * (1 - c) + 255 * 0.12 * this['fade'];
    final s = ((1 + this['saturation']) * (1 + 0.5 * this['vibrance']))
        .clamp(0.0, 3.0);
    const lr = 0.2126, lg = 0.7152, lb = 0.0722;
    final sr = (1 - s) * lr, sg = (1 - s) * lg, sb = (1 - s) * lb;
    return [
      c * (sr + s) * r, c * sg * g, c * sb * b, 0, off, //
      c * sr * r, c * (sg + s) * g, c * sb * b, 0, off,
      c * sr * r, c * sg * g, c * (sb + s) * b, 0, off,
      0, 0, 0, 1, 0,
    ];
  }
}

/// Grupos de ferramentas no editor (como no CapCut / Lightroom).
enum GradeGroup {
  light('Luz'),
  color('Cor'),
  hsl('HSL'),
  toning('Tons'),
  effects('Efeitos');

  const GradeGroup(this.label);
  final String label;
}

class GradeParam {
  const GradeParam(this.key, this.label, this.group,
      {this.min = -1, this.max = 1});

  final String key;
  final String label;
  final GradeGroup group;
  final double min;
  final double max;
}

/// As 8 cores do HSL, na ordem do shader.
const List<(String, String, int)> hslColors = [
  ('Red', 'Vermelho', 0xFFE53935),
  ('Orange', 'Laranja', 0xFFFB8C00),
  ('Yellow', 'Amarelo', 0xFFFDD835),
  ('Green', 'Verde', 0xFF43A047),
  ('Aqua', 'Ciano', 0xFF00ACC1),
  ('Blue', 'Azul', 0xFF1E88E5),
  ('Purple', 'Roxo', 0xFF8E24AA),
  ('Magenta', 'Magenta', 0xFFD81B60),
];

final List<GradeParam> gradeParams = [
  GradeParam('exposure', 'Exposição', GradeGroup.light),
  GradeParam('contrast', 'Contraste', GradeGroup.light),
  GradeParam('highlights', 'Realces', GradeGroup.light),
  GradeParam('shadows', 'Sombras', GradeGroup.light),
  GradeParam('whites', 'Brancos', GradeGroup.light),
  GradeParam('blacks', 'Pretos', GradeGroup.light),
  GradeParam('temperature', 'Temperatura', GradeGroup.color),
  GradeParam('tint', 'Matiz', GradeGroup.color),
  GradeParam('saturation', 'Saturação', GradeGroup.color),
  GradeParam('vibrance', 'Vibração', GradeGroup.color),
  GradeParam('shadowsHue', 'Cor das sombras', GradeGroup.toning, min: 0),
  GradeParam('shadowsSat', 'Força nas sombras', GradeGroup.toning, min: 0),
  GradeParam('highlightsHue', 'Cor dos realces', GradeGroup.toning, min: 0),
  GradeParam('highlightsSat', 'Força nos realces', GradeGroup.toning,
      min: 0, max: 1.5),
  GradeParam('fade', 'Desbotado', GradeGroup.effects, min: 0),
  GradeParam('vignette', 'Vinheta', GradeGroup.effects, min: 0),
  GradeParam('grain', 'Granulado', GradeGroup.effects, min: 0),
  GradeParam('sharpness', 'Nitidez', GradeGroup.effects, min: 0),
  GradeParam('clarity', 'Clareza', GradeGroup.effects, min: 0),
  for (final (key, _, _) in hslColors) ...[
    GradeParam('hsl${key}Hue', 'Matiz', GradeGroup.hsl),
    GradeParam('hsl${key}Sat', 'Saturação', GradeGroup.hsl),
    GradeParam('hsl${key}Lum', 'Luminância', GradeGroup.hsl),
  ],
];

final Map<String, GradeParam> gradeParamByKey = {
  for (final p in gradeParams) p.key: p,
};

/// Ordem fixa dos valores enviados ao shader e ao código nativo.
/// NÃO mude a ordem sem mudar `editai_grade.frag`, `GradeRenderer.swift`
/// e `Grade.kt`.
const List<String> gradeUniformOrder = [
  'exposure', 'contrast', 'highlights', 'shadows', //
  'whites', 'blacks', 'temperature', 'tint',
  'saturation', 'vibrance', 'fade', 'vignette',
  'shadowsHue', 'shadowsSat', 'highlightsHue', 'highlightsSat',
  'grain', 'sharpness', 'clarity', '_pad',
  'hslRedHue', 'hslOrangeHue', 'hslYellowHue', 'hslGreenHue',
  'hslAquaHue', 'hslBlueHue', 'hslPurpleHue', 'hslMagentaHue',
  'hslRedSat', 'hslOrangeSat', 'hslYellowSat', 'hslGreenSat',
  'hslAquaSat', 'hslBlueSat', 'hslPurpleSat', 'hslMagentaSat',
  'hslRedLum', 'hslOrangeLum', 'hslYellowLum', 'hslGreenLum',
  'hslAquaLum', 'hslBlueLum', 'hslPurpleLum', 'hslMagentaLum',
];

import 'dart:math' as math;

import 'scene_kind.dart';

/// Leitura instantânea da cena, calculada a partir dos sensores e da imagem.
class SceneSignals {
  const SceneSignals({
    this.tiltDegrees,
    this.meanLuma,
    this.centerLuma,
    this.edgeLuma,
    this.shakiness = 0,
    this.isFrontCamera = false,
    this.scene,
    this.eyesClosed = false,
    this.horizonDegrees,
    this.faces = 0,
    this.faceArea,
    this.zoom = 1,
    this.recentShots = 0,
    this.feetCut = false,
    this.visualClutter = false,
    this.highlights,
    this.faceLuma,
    this.macro = false,
  });

  /// Quanto o celular está fora do nível, em graus (0 = reto).
  /// `null` quando o celular está apontado para baixo/cima (mesa, teto)
  /// e o nível não faz sentido.
  final double? tiltDegrees;

  /// Brilho médio da imagem inteira (0–255).
  final double? meanLuma;

  /// Brilho médio do centro da imagem (onde costuma estar o rosto/assunto).
  final double? centerLuma;

  /// Brilho médio da borda da imagem.
  final double? edgeLuma;

  /// Rotação média do giroscópio (rad/s). Acima de ~0.35 = mão tremendo.
  final double shakiness;

  final bool isFrontCamera;

  /// O que a IA acha que está sendo fotografado.
  final SceneKind? scene;

  /// Alguém de olhos fechados.
  final bool eyesClosed;

  /// Inclinação do horizonte na imagem (Vision, iOS).
  final double? horizonDegrees;

  /// Quantos rostos a IA encontrou.
  final int faces;

  /// Parte da imagem ocupada pelo maior rosto (0–1).
  final double? faceArea;

  /// Zoom atual (1 = normal).
  final double zoom;

  /// Fotos tiradas nos últimos minutos (para a dica de "tente outro ângulo").
  final int recentShots;

  /// Pessoa de corpo inteiro com os pés fora da foto.
  final bool feetCut;

  /// Poste, placa, semáforo… atrapalhando a foto.
  final bool visualClutter;

  /// Parte da imagem quase estourada (0–1): janela, céu, lâmpada.
  final double? highlights;

  /// Brilho médio (0–255) dentro do maior rosto.
  final double? faceLuma;

  /// Câmera focando bem de perto (foto macro).
  final bool macro;
}

/// Converte a gravidade do acelerômetro no desvio do nível, em graus.
///
/// Funciona com o celular em pé ou deitado (paisagem): o ângulo é comparado
/// com o múltiplo de 90° mais próximo. Retorna `null` se o celular está
/// quase na horizontal (apontado para mesa/teto).
double? tiltFromGravity(double x, double y, double z) {
  final planar = math.sqrt(x * x + y * y);
  final total = math.sqrt(x * x + y * y + z * z);
  if (total == 0 || planar / total < 0.55) return null;

  // sensors_plus usa a convenção do Android nas duas plataformas:
  // em pé, y ≈ +9.8. Então atan2(x, y) = 0 com o celular reto.
  final angle = math.atan2(x, y) * 180 / math.pi;
  final nearest = (angle / 90).round() * 90.0;
  return angle - nearest;
}

/// Rotação total do celular em graus (0 = em pé, 90 = deitado para a
/// esquerda, -90 = para a direita). Usada para desenhar o horizonte.
double rollFromGravity(double x, double y) => math.atan2(x, y) * 180 / math.pi;

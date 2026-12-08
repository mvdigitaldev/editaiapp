import 'package:flutter/material.dart';

/// Grade de terços sobre o preview.
class ThirdsGrid extends StatelessWidget {
  const ThirdsGrid({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(painter: _GridPainter(), size: Size.infinite),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..strokeWidth = 0.8;
    for (var i = 1; i < 3; i++) {
      final x = size.width * i / 3;
      final y = size.height * i / 3;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Nível no meio da tela: uma linha fixa (referência) e uma que gira com o
/// celular. Amarela quando torto, verde quando reto.
class LevelIndicator extends StatelessWidget {
  const LevelIndicator({
    super.key,
    required this.tiltDegrees,
    required this.rollDegrees,
    required this.isLevel,
  });

  /// Desvio do nível em graus; `null` esconde o nível (celular deitado).
  final double? tiltDegrees;

  /// Rotação total do celular (inclui os 90° quando está em paisagem).
  /// A tela da câmera fica travada em retrato, então o nível gira junto.
  final double rollDegrees;
  final bool isLevel;

  @override
  Widget build(BuildContext context) {
    final tilt = tiltDegrees;
    if (tilt == null) return const SizedBox.shrink();

    final color = isLevel ? const Color(0xFF22C55E) : const Color(0xFFFFC83D);
    return IgnorePointer(
      child: Semantics(
        label: isLevel
            ? 'Celular reto'
            : 'Celular torto ${tilt.abs().toStringAsFixed(0)} graus',
        child: Center(
          child: AnimatedRotation(
            // Em paisagem o "chão" do celular é a lateral: gira o nível 90°.
            turns: -(rollDegrees - tilt) / 360,
            duration: const Duration(milliseconds: 200),
            child: SizedBox(
              width: 260,
              height: 60,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Referência fixa (horizonte ideal), tracejada.
                  Row(
                    children: [
                      _dash(color.withValues(alpha: 0.7), 44),
                      const Spacer(),
                      _dash(color.withValues(alpha: 0.7), 44),
                    ],
                  ),
                  // Linha que acompanha a inclinação do celular.
                  AnimatedRotation(
                    turns: -tilt / 360,
                    duration: const Duration(milliseconds: 120),
                    child: Container(
                      width: 150,
                      height: isLevel ? 4 : 3,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(2),
                        boxShadow: const [
                          BoxShadow(color: Colors.black38, blurRadius: 4),
                        ],
                      ),
                    ),
                  ),
                  if (!isLevel && tilt.abs() >= 1)
                    Positioned(
                      bottom: 0,
                      child: Text(
                        '${tilt.abs().toStringAsFixed(0)}°',
                        style: TextStyle(
                          color: color,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          shadows: const [
                            Shadow(color: Colors.black54, blurRadius: 4),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dash(Color color, double width) => Container(
        width: width,
        height: 3,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      );
}

/// Indicador de foco: anel que aparece onde a pessoa tocou.
class FocusRing extends StatelessWidget {
  const FocusRing({super.key, required this.position});

  final Offset position;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: position.dx - 36,
      top: position.dy - 36,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 1.4, end: 1),
          duration: const Duration(milliseconds: 220),
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFFFC83D), width: 2),
            ),
          ),
        ),
      ),
    );
  }
}

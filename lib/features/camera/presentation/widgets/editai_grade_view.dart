import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../domain/editai_grade.dart';

/// Shader do "Filtro Editaí" carregado uma vez.
class EditaiGradeShader {
  EditaiGradeShader._();

  static ui.FragmentProgram? _program;
  static Future<ui.FragmentProgram?>? _loading;

  /// A prévia com shader só funciona com o Impeller (iPhone sempre; no
  /// Android ele está desligado no app por causa do MediaPipe).
  static bool get supported => ui.ImageFilter.isShaderFilterSupported;

  static Future<ui.FragmentProgram?> load() {
    if (!supported) return Future.value(null);
    return _loading ??= () async {
      try {
        return _program = await ui.FragmentProgram.fromAsset(
          'lib/features/camera/shaders/editai_grade.frag',
        );
      } catch (_) {
        return null;
      }
    }();
  }

  static ui.FragmentProgram? get program => _program;
}

/// Aplica o filtro em [child] ao vivo. Sem shader disponível, usa uma
/// aproximação por matriz de cor.
class EditaiGradeView extends StatefulWidget {
  const EditaiGradeView({super.key, required this.grade, required this.child});

  final EditaiGrade grade;
  final Widget child;

  @override
  State<EditaiGradeView> createState() => _EditaiGradeViewState();
}

class _EditaiGradeViewState extends State<EditaiGradeView> {
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    final program = EditaiGradeShader.program;
    if (program != null) {
      _shader = program.fragmentShader();
    } else {
      EditaiGradeShader.load().then((p) {
        if (p != null && mounted) setState(() => _shader = p.fragmentShader());
      });
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final grade = widget.grade;
    if (grade.isIdentity) return widget.child;
    final shader = _shader;
    if (shader == null) {
      return ColorFiltered(
        colorFilter: ColorFilter.matrix(grade.approxColorMatrix()),
        child: widget.child,
      );
    }
    final values = grade.packed;
    for (var i = 0; i < values.length; i++) {
      // 0 e 1 são o tamanho da imagem (o motor preenche).
      shader.setFloat(2 + i, values[i]);
    }
    return ImageFiltered(
      // Um filtro novo a cada mudança faz o Flutter redesenhar.
      imageFilter: ui.ImageFilter.shader(shader),
      child: widget.child,
    );
  }
}

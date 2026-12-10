import 'dart:async';
import 'dart:io';

import 'package:editai_camera/editai_camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/brand_visual.dart';
import '../../domain/camera_filter_def.dart';
import '../../domain/editai_grade.dart';
import '../providers/camera_providers.dart';
import '../widgets/editai_grade_view.dart';

const _gold = Color(0xFFFFC83D);
const _panel = Color(0xFF15171C);

/// Estúdio de filtros (só admin): a câmera ao vivo com os ajustes por cima,
/// como no CapCut / Lightroom. O que é salvo aparece na câmera de todos.
class FilterStudioPage extends ConsumerStatefulWidget {
  const FilterStudioPage({super.key});

  @override
  ConsumerState<FilterStudioPage> createState() => _FilterStudioPageState();
}

class _FilterStudioPageState extends ConsumerState<FilterStudioPage>
    with WidgetsBindingObserver {
  EditaiCameraPreview? _preview;
  String? _cameraError;
  bool _front = false;
  bool _opening = false;

  // Filtro em edição.
  String? _editingId;
  String _name = 'Novo filtro';
  bool _active = true;
  EditaiGrade _grade = const EditaiGrade();
  EditaiGrade _savedGrade = const EditaiGrade();
  String _savedName = 'Novo filtro';

  GradeGroup _group = GradeGroup.light;
  String _tool = 'exposure';
  int _hslColor = 0;
  bool _comparing = false;
  bool _saving = false;
  bool _shooting = false;

  bool get _dirty =>
      _name != _savedName ||
      _grade.toJson().toString() != _savedGrade.toJson().toString();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    EditaiGradeShader.load();
    _open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    EditaiCamera.close().catchError((_) {});
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      EditaiCamera.close().catchError((_) {});
      setState(() => _preview = null);
    } else if (state == AppLifecycleState.resumed && _preview == null) {
      _open();
    }
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    try {
      final p = await EditaiCamera.open(front: _front);
      if (mounted) {
        setState(() {
          _preview = p;
          _cameraError = null;
        });
      }
    } on EditaiCameraException catch (e) {
      if (mounted) setState(() => _cameraError = e.message ?? e.code);
    } finally {
      _opening = false;
    }
  }

  Future<void> _flip() async {
    HapticFeedback.selectionClick();
    await EditaiCamera.close().catchError((_) {});
    setState(() {
      _front = !_front;
      _preview = null;
    });
    await _open();
  }

  // ------------------------------------------------------------ edição

  void _set(String key, double value) {
    setState(() => _grade = _grade.copyWith(key, value));
  }

  void _load(CameraFilterDef? def) {
    setState(() {
      _editingId = def?.id;
      _name = def?.name ?? 'Novo filtro';
      _active = def?.active ?? true;
      _grade = def?.grade ?? const EditaiGrade();
      _savedGrade = _grade;
      _savedName = _name;
    });
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Descartar as mudanças?'),
        content: const Text('Os ajustes deste filtro ainda não foram salvos.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Continuar editando'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _pick(CameraFilterDef? def) async {
    if (def?.id == _editingId && def != null) return;
    if (!await _confirmDiscard()) return;
    _load(def);
  }

  Future<void> _rename() async {
    final ctrl = TextEditingController(text: _name);
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Nome do filtro'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 24,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Ex.: Pôr do sol'),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, ctrl.text),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      setState(() => _name = name.trim());
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_name.trim().isEmpty || _name == 'Novo filtro') {
      await _rename();
      if (_name == 'Novo filtro') return;
    }
    setState(() => _saving = true);
    try {
      final ds = ref.read(cameraFiltersDataSourceProvider);
      final list = ref.read(adminCameraFiltersProvider).valueOrNull ?? const [];
      final saved = await ds.save(
        id: _editingId,
        name: _name,
        grade: _grade,
        active: _active,
        sortOrder: _editingId == null
            ? (list.isEmpty
                ? 10
                : list.map((f) => f.sortOrder).reduce((a, b) => a > b ? a : b) +
                    10)
            : null,
      );
      ref.invalidate(adminCameraFiltersProvider);
      ref.invalidate(cameraFiltersProvider);
      if (!mounted) return;
      _load(saved);
      _toast('Filtro "${saved.name}" salvo. Já aparece para os alunos.');
    } catch (e) {
      _toast('Não deu para salvar. Confira a internet e tente de novo.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleActive() async {
    final id = _editingId;
    if (id == null) {
      setState(() => _active = !_active);
      return;
    }
    try {
      final saved = await ref.read(cameraFiltersDataSourceProvider).save(
            id: id,
            name: _savedName,
            grade: _savedGrade,
            active: !_active,
          );
      ref.invalidate(adminCameraFiltersProvider);
      ref.invalidate(cameraFiltersProvider);
      setState(() => _active = saved.active);
      _toast(saved.active
          ? 'Filtro visível para os alunos'
          : 'Filtro escondido dos alunos');
    } catch (_) {
      _toast('Não deu para mudar agora.');
    }
  }

  Future<void> _delete() async {
    final id = _editingId;
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Apagar "$_savedName"?'),
        content: const Text(
          'O filtro some da câmera de todos os alunos. Não dá para desfazer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Apagar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(cameraFiltersDataSourceProvider).delete(id);
      ref.invalidate(adminCameraFiltersProvider);
      ref.invalidate(cameraFiltersProvider);
      _load(null);
      _toast('Filtro apagado');
    } catch (_) {
      _toast('Não deu para apagar agora.');
    }
  }

  void _duplicate() {
    setState(() {
      _editingId = null;
      _name = '$_name (cópia)';
      _savedName = '';
      _active = true;
    });
    _toast('Cópia criada. Ajuste e salve.');
  }

  Future<void> _testPhoto() async {
    if (_shooting || _preview == null) return;
    setState(() => _shooting = true);
    HapticFeedback.mediumImpact();
    try {
      final photo = await EditaiCamera.takePicture(
        cropAspect: 9 / 16,
        editaiGrade: _grade.isIdentity ? null : _grade.packed,
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _TestPhotoPage(path: photo.path, name: _name),
        ),
      );
    } catch (_) {
      _toast('Não deu para tirar a foto de teste.');
    } finally {
      if (mounted) setState(() => _shooting = false);
    }
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(adminCameraFiltersProvider);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Column(
              children: [
                _buildTopBar(),
                Expanded(child: _buildPreview()),
                const SizedBox(height: 8),
                SizedBox(
                  height: 78,
                  child: filters.when(
                    data: _buildFilterStrip,
                    loading: () => const Center(
                      child: CircularProgressIndicator(color: _gold),
                    ),
                    error: (_, __) => Center(
                      child: TextButton(
                        onPressed: () =>
                            ref.invalidate(adminCameraFiltersProvider),
                        child: const Text('Não carregou. Tocar para tentar.'),
                      ),
                    ),
                  ),
                ),
                _buildEditor(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Fechar',
            icon:
                const Icon(Icons.close_rounded, color: Colors.white, size: 28),
            onPressed: () async {
              if (await _confirmDiscard() && mounted)
                Navigator.of(context).pop();
            },
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: _rename,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        _name,
                        overflow: TextOverflow.ellipsis,
                        style: BrandVisual.title(size: 20, color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.edit_rounded,
                        color: Colors.white54, size: 18),
                    if (!_active) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.visibility_off_rounded,
                          color: Colors.white54, size: 18),
                    ],
                  ],
                ),
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Mais opções',
            icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
            onSelected: (v) {
              switch (v) {
                case 'reset':
                  setState(() => _grade = const EditaiGrade());
                case 'undo':
                  setState(() => _grade = _savedGrade);
                case 'dup':
                  _duplicate();
                case 'hide':
                  _toggleActive();
                case 'del':
                  _delete();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                  value: 'reset', child: Text('Zerar todos os ajustes')),
              if (_editingId != null)
                const PopupMenuItem(
                    value: 'undo', child: Text('Voltar ao salvo')),
              const PopupMenuItem(value: 'dup', child: Text('Duplicar')),
              PopupMenuItem(
                value: 'hide',
                child: Text(
                    _active ? 'Esconder dos alunos' : 'Mostrar aos alunos'),
              ),
              if (_editingId != null)
                const PopupMenuItem(
                  value: 'del',
                  child: Text('Apagar', style: TextStyle(color: Colors.red)),
                ),
            ],
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _gold,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 18),
            ),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_dirty || _editingId == null ? 'Salvar' : 'Salvo',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  Widget _buildPreview() {
    final preview = _preview;
    Widget content;
    if (preview == null) {
      content = Center(
        child: _cameraError == null
            ? const CircularProgressIndicator(color: Colors.white)
            : Text('A câmera não abriu: $_cameraError',
                style: const TextStyle(color: Colors.white70)),
      );
    } else {
      content = Stack(
        fit: StackFit.expand,
        children: [
          EditaiGradeView(
            grade: _comparing ? const EditaiGrade() : _grade,
            child: ClipRect(child: _Cover(preview: preview)),
          ),
          if (_comparing)
            const Positioned(
              top: 12,
              left: 0,
              right: 0,
              child: Center(child: _Chip(text: 'ORIGINAL')),
            ),
          Positioned(
            right: 10,
            bottom: 10,
            child: Column(
              children: [
                _RoundButton(
                  icon: Icons.cameraswitch_rounded,
                  tooltip: 'Virar câmera',
                  onTap: _flip,
                ),
                const SizedBox(height: 10),
                _RoundButton(
                  icon: _shooting
                      ? Icons.hourglass_top_rounded
                      : Icons.camera_rounded,
                  tooltip: 'Tirar foto de teste',
                  onTap: _testPhoto,
                ),
              ],
            ),
          ),
          const Positioned(
            left: 10,
            bottom: 10,
            child: _Chip(text: 'Segure para comparar'),
          ),
        ],
      );
    }
    return Center(
      child: AspectRatio(
        aspectRatio: 9 / 16,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: GestureDetector(
            onLongPressStart: (_) {
              HapticFeedback.selectionClick();
              setState(() => _comparing = true);
            },
            onLongPressEnd: (_) => setState(() => _comparing = false),
            child: ColoredBox(color: const Color(0xFF0B0C0F), child: content),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterStrip(List<CameraFilterDef> filters) {
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [
        _FilterThumb(
          label: 'Novo',
          selected: _editingId == null,
          onTap: () => _pick(null),
          child: const ColoredBox(
            color: Color(0xFF23262E),
            child: Icon(Icons.add_rounded, color: _gold, size: 30),
          ),
        ),
        for (final f in filters)
          _FilterThumb(
            label: f.name,
            selected: f.id == _editingId,
            hidden: !f.active,
            onTap: () => _pick(f),
            child: EditaiGradeView(
              grade: f.grade,
              child: Image.asset(
                'assets/home/home_preview_edit.png',
                fit: BoxFit.cover,
                cacheWidth: 160,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildEditor() {
    return Container(
      color: _panel,
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 40,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final g in GradeGroup.values)
                  _TabLabel(
                    text: g.label,
                    selected: g == _group,
                    onTap: () => setState(() {
                      _group = g;
                      final first = gradeParams.firstWhere((p) => p.group == g);
                      _tool = first.key;
                    }),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 170,
            child: switch (_group) {
              GradeGroup.hsl => _buildHsl(),
              GradeGroup.toning => _buildToning(),
              _ => _buildTools(_group),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTools(GradeGroup group) {
    final tools = gradeParams.where((p) => p.group == group).toList();
    final tool = gradeParamByKey[_tool] ?? tools.first;
    return Column(
      children: [
        SizedBox(
          height: 82,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            children: [
              for (final p in tools)
                _ToolButton(
                  param: p,
                  value: _grade[p.key],
                  selected: p.key == tool.key,
                  onTap: () => setState(() => _tool = p.key),
                ),
            ],
          ),
        ),
        _ParamSlider(
          param: tool,
          value: _grade[tool.key],
          onChanged: (v) => _set(tool.key, v),
        ),
      ],
    );
  }

  Widget _buildHsl() {
    final (key, label, argb) = hslColors[_hslColor];
    return Column(
      children: [
        SizedBox(
          height: 44,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (var i = 0; i < hslColors.length; i++)
                GestureDetector(
                  onTap: () => setState(() => _hslColor = i),
                  child: Semantics(
                    button: true,
                    selected: i == _hslColor,
                    label: hslColors[i].$2,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: i == _hslColor ? 34 : 26,
                      height: i == _hslColor ? 34 : 26,
                      decoration: BoxDecoration(
                        color: Color(hslColors[i].$3),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: i == _hslColor
                              ? Colors.white
                              : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: _hslTouched(hslColors[i].$1)
                          ? const Icon(Icons.circle,
                              size: 7, color: Colors.white)
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Text(label,
            style: const TextStyle(color: Colors.white70, fontSize: 13)),
        for (final suffix in ['Hue', 'Sat', 'Lum'])
          _CompactSlider(
            label: gradeParamByKey['hsl$key$suffix']!.label,
            value: _grade['hsl$key$suffix'],
            color: Color(argb),
            onChanged: (v) => _set('hsl$key$suffix', v),
          ),
      ],
    );
  }

  bool _hslTouched(String key) =>
      ['Hue', 'Sat', 'Lum'].any((s) => _grade['hsl$key$s'].abs() > 1e-3);

  Widget _buildToning() {
    Widget row(String title, String hueKey, String satKey) {
      final hue = _grade[hueKey];
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w700)),
            _HueSlider(value: hue, onChanged: (v) => _set(hueKey, v)),
            _CompactSlider(
              label: 'Força',
              value: _grade[satKey],
              min: 0,
              max: gradeParamByKey[satKey]!.max,
              color: HSVColor.fromAHSV(1, hue * 360, 0.8, 1).toColor(),
              onChanged: (v) => _set(satKey, v),
            ),
          ],
        ),
      );
    }

    return ListView(
      children: [
        row('Sombras', 'shadowsHue', 'shadowsSat'),
        row('Realces', 'highlightsHue', 'highlightsSat'),
      ],
    );
  }
}

// ---------------------------------------------------------------- widgets

class _Cover extends StatelessWidget {
  const _Cover({required this.preview});

  final EditaiCameraPreview preview;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final ar = preview.aspectRatio;
        var w = box.maxWidth;
        var h = w / ar;
        if (h < box.maxHeight) {
          h = box.maxHeight;
          w = h * ar;
        }
        return OverflowBox(
          minWidth: w,
          maxWidth: w,
          minHeight: h,
          maxHeight: h,
          child: EditaiCameraView(preview: preview),
        );
      },
    );
  }
}

IconData _iconFor(String key) => switch (key) {
      'exposure' => Icons.exposure_rounded,
      'contrast' => Icons.contrast_rounded,
      'highlights' => Icons.wb_sunny_rounded,
      'shadows' => Icons.nights_stay_rounded,
      'whites' => Icons.brightness_high_rounded,
      'blacks' => Icons.brightness_low_rounded,
      'temperature' => Icons.thermostat_rounded,
      'tint' => Icons.palette_rounded,
      'saturation' => Icons.water_drop_rounded,
      'vibrance' => Icons.auto_awesome_rounded,
      'fade' => Icons.blur_on_rounded,
      'vignette' => Icons.vignette_rounded,
      'grain' => Icons.grain_rounded,
      'sharpness' => Icons.details_rounded,
      'clarity' => Icons.hdr_strong_rounded,
      _ => Icons.tune_rounded,
    };

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.param,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final GradeParam param;
  final double value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final changed = value.abs() > 1e-3;
    final range = param.max - param.min;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 72,
        child: Column(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 46,
                  height: 46,
                  child: CircularProgressIndicator(
                    value: changed
                        ? (param.min < 0
                            ? value.abs() / param.max
                            : (value - param.min) / range)
                        : 0,
                    strokeWidth: 2.5,
                    backgroundColor: Colors.white12,
                    color: _gold,
                  ),
                ),
                Icon(_iconFor(param.key),
                    color: selected ? _gold : Colors.white, size: 22),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              param.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? _gold : Colors.white70,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
            Text(
              changed ? (value * 100).round().toString() : '',
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

class _ParamSlider extends StatelessWidget {
  const _ParamSlider({
    required this.param,
    required this.value,
    required this.onChanged,
  });

  final GradeParam param;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: GestureDetector(
              onDoubleTap: () => onChanged(0),
              child: Text(
                param.label,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: _gold,
                inactiveTrackColor: Colors.white24,
                thumbColor: Colors.white,
                overlayColor: _gold.withValues(alpha: 0.2),
                trackHeight: 3,
              ),
              child: Slider(
                value: value.clamp(param.min, param.max),
                min: param.min,
                max: param.max,
                // Barra a partir do zero (como no CapCut).
                secondaryTrackValue: param.min < 0 ? 0 : null,
                onChanged: (v) {
                  // "Gruda" no zero.
                  onChanged(v.abs() < 0.02 ? 0 : v);
                },
                onChangeEnd: (_) => HapticFeedback.selectionClick(),
              ),
            ),
          ),
          SizedBox(
            width: 44,
            child: GestureDetector(
              onTap: () => onChanged(0),
              child: Text(
                (value * 100).round().toString(),
                textAlign: TextAlign.end,
                style: const TextStyle(
                    color: Colors.white,
                    fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactSlider extends StatelessWidget {
  const _CompactSlider({
    required this.label,
    required this.value,
    required this.onChanged,
    this.color = _gold,
    this.min = -1,
    this.max = 1,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final Color color;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            SizedBox(
              width: 86,
              child: GestureDetector(
                onDoubleTap: () => onChanged(0),
                child: Text(label,
                    style: const TextStyle(color: Colors.white, fontSize: 13)),
              ),
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: color,
                  inactiveTrackColor: Colors.white24,
                  thumbColor: Colors.white,
                  trackHeight: 3,
                ),
                child: Slider(
                  value: value.clamp(min, max),
                  min: min,
                  max: max,
                  onChanged: (v) => onChanged(v.abs() < 0.02 ? 0 : v),
                ),
              ),
            ),
            SizedBox(
              width: 38,
              child: Text(
                (value * 100).round().toString(),
                textAlign: TextAlign.end,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Escolha de cor (matiz) num arco-íris.
class _HueSlider extends StatelessWidget {
  const _HueSlider({required this.value, required this.onChanged});

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        void update(Offset p) =>
            onChanged((p.dx / box.maxWidth).clamp(0.0, 1.0));
        return GestureDetector(
          onTapDown: (d) => update(d.localPosition),
          onHorizontalDragUpdate: (d) => update(d.localPosition),
          child: SizedBox(
            height: 26,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Container(
                  height: 10,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    gradient: LinearGradient(
                      colors: [
                        for (var i = 0; i <= 6; i++)
                          HSVColor.fromAHSV(1, i * 60.0, 0.85, 1).toColor(),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left:
                      (value * box.maxWidth - 10).clamp(0.0, box.maxWidth - 20),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color:
                          HSVColor.fromAHSV(1, value * 360, 0.85, 1).toColor(),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FilterThumb extends StatelessWidget {
  const _FilterThumb({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
    this.hidden = false,
  });

  final String label;
  final bool selected;
  final bool hidden;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: SizedBox(
          width: 62,
          child: Column(
            children: [
              Container(
                width: 62,
                height: 50,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected ? _gold : Colors.white24,
                    width: selected ? 2.5 : 1,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Opacity(
                    opacity: hidden ? 0.4 : 1,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        child,
                        if (hidden)
                          const Icon(Icons.visibility_off_rounded,
                              color: Colors.white, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? _gold : Colors.white70,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabLabel extends StatelessWidget {
  const _TabLabel(
      {required this.text, required this.selected, required this.onTap});

  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white54,
                fontSize: 15,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 3,
              width: selected ? 22 : 0,
              decoration: BoxDecoration(
                color: _gold,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton(
      {required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.45),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, color: Colors.white),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(
            color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Foto de teste com o filtro aplicado no nativo (igual à dos alunos).
class _TestPhotoPage extends StatelessWidget {
  const _TestPhotoPage({required this.path, required this.name});

  final String path;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('Teste: $name'),
      ),
      body: InteractiveViewer(
        maxScale: 6,
        child: Center(child: Image.file(File(path))),
      ),
    );
  }
}

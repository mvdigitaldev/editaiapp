import 'package:flutter/material.dart';
import 'package:pro_image_editor/pro_image_editor.dart';

import '../../../../core/theme/app_colors.dart';
import '../../filter_presets/filter_preset_mapper.dart';
import '../data/filter_presets.dart';

/// Traduções PT-BR do editor manual.
const manualEditorI18n = I18n(
  various: I18nVarious(
    loadingDialogMsg: 'Processando...',
    closeEditorWarningTitle: 'Fechar editor?',
    closeEditorWarningMessage:
        'Suas alterações não serão salvas. Deseja sair mesmo assim?',
    closeEditorWarningConfirmBtn: 'Sair',
    closeEditorWarningCancelBtn: 'Cancelar',
  ),
  tuneEditor: I18nTuneEditor(
    bottomNavigationBarText: 'Ajustes',
    back: 'Voltar',
    done: 'Concluir',
    brightness: 'Brilho',
    contrast: 'Contraste',
    saturation: 'Saturação',
    exposure: 'Exposição',
    hue: 'Matiz',
    temperature: 'Temperatura',
    sharpness: 'Nitidez',
    fade: 'Desbotar',
    luminance: 'Luminância',
    undo: 'Desfazer',
    redo: 'Refazer',
  ),
  cropRotateEditor: I18nCropRotateEditor(
    bottomNavigationBarText: 'Recortar',
    rotate: 'Girar',
    ratio: 'Proporção',
    back: 'Voltar',
    done: 'Concluir',
  ),
  filterEditor: I18nFilterEditor(
    bottomNavigationBarText: 'Filtros',
    back: 'Voltar',
    done: 'Concluir',
    filters: I18nFilters(
      none: 'Original',
      addictiveBlue: 'Azul',
      addictiveRed: 'Vermelho',
      aden: 'Aden',
      amaro: 'Amaro',
      ashby: 'Ashby',
      brannan: 'Brannan',
      brooklyn: 'Brooklyn',
      charmes: 'Charmes',
      clarendon: 'Clarendon',
      crema: 'Crema',
      dogpatch: 'Dogpatch',
      earlybird: 'Earlybird',
      f1977: '1977',
      gingham: 'Gingham',
      ginza: 'Ginza',
      hefe: 'Hefe',
      helena: 'Helena',
      hudson: 'Hudson',
      inkwell: 'P&B',
      juno: 'Juno',
      kelvin: 'Kelvin',
      lark: 'Lark',
      loFi: 'Lo-Fi',
      ludwig: 'Ludwig',
      maven: 'Maven',
      mayfair: 'Mayfair',
      moon: 'Moon',
      nashville: 'Nashville',
      perpetua: 'Perpetua',
      reyes: 'Reyes',
      rise: 'Rise',
      sierra: 'Sierra',
      skyline: 'Skyline',
      slumber: 'Slumber',
      stinson: 'Stinson',
      sutro: 'Sutro',
      toaster: 'Toaster',
      valencia: 'Valencia',
      vesper: 'Vesper',
      walden: 'Walden',
      willow: 'Willow',
      xProII: 'Pro II',
    ),
  ),
);

/// Configuração do pro_image_editor — tune, crop e filtros apenas.
ProImageEditorConfigs buildManualEditorConfigs({
  List<FilterModel> extraFilters = const [],
}) {
  final filterList = [
    ...manualEditorFilterPresets,
    ...extraFilters,
  ];

  return ProImageEditorConfigs(
    designMode: ImageEditorDesignMode.material,
    i18n: manualEditorI18n,
    helperLines: const HelperLineConfigs(
      showVerticalLine: true,
      showHorizontalLine: true,
      showRotateLine: true,
    ),
    mainEditor: const MainEditorConfigs(
      style: MainEditorStyle(
        background: AppColors.backgroundDark,
        appBarBackground: AppColors.backgroundDarkSecondary,
        appBarColor: AppColors.textLight,
        bottomBarBackground: AppColors.backgroundDarkSecondary,
      ),
      icons: MainEditorIcons(
        closeEditor: Icons.close,
        doneIcon: Icons.check,
        applyChanges: Icons.check_circle_outline,
        backButton: Icons.arrow_back,
        undoAction: Icons.undo,
        redoAction: Icons.redo,
      ),
    ),
    paintEditor: const PaintEditorConfigs(enabled: false),
    textEditor: const TextEditorConfigs(enabled: false),
    stickerEditor: const StickerEditorConfigs(enabled: false),
    blurEditor: const BlurEditorConfigs(enabled: false),
    emojiEditor: const EmojiEditorConfigs(enabled: false),
    tuneEditor: TuneEditorConfigs(
      enabled: true,
      widgets: TuneEditorWidgets(
        slider: (editorState, rebuildStream, value, onChanged, onChangeEnd) {
          final item =
              editorState.tuneAdjustmentList[editorState.selectedIndex];
          return ReactiveWidget(
            stream: rebuildStream,
            builder: (_) => _StableTuneSlider(
              key: ValueKey(item.id),
              value: value,
              min: item.min,
              max: item.max,
              divisions: item.divisions,
              onChanged: (next) => onChanged(next),
              onChangeEnd: (next) => onChangeEnd(next),
            ),
          );
        },
        bodyItems: (editor, stream) {
          return [
            ReactiveWidget(
              stream: stream,
              builder: (_) => Positioned(
                right: 12,
                bottom: 12,
                child: _TuneOriginalHold(editor: editor),
              ),
            ),
          ];
        },
      ),
      style: const TuneEditorStyle(
        appBarBackground: AppColors.backgroundDarkSecondary,
        appBarColor: AppColors.textLight,
        background: AppColors.backgroundDark,
        bottomBarBackground: AppColors.backgroundDarkSecondary,
        bottomBarActiveItemColor: AppColors.primary,
      ),
      icons: const TuneEditorIcons(
        bottomNavBar: Icons.tune,
      ),
      tuneAdjustmentOptions: [
        TuneAdjustmentItem(
          id: 'brightness',
          icon: Icons.brightness_6_outlined,
          label: 'Brilho',
          min: -1,
          max: 1,
          divisions: 200,
          toMatrix: ColorFilterAddons.brightness,
        ),
        TuneAdjustmentItem(
          id: 'contrast',
          icon: Icons.contrast_outlined,
          label: 'Contraste',
          min: -1,
          max: 1,
          divisions: 200,
          toMatrix: ColorFilterAddons.contrast,
        ),
        TuneAdjustmentItem(
          id: 'saturation',
          icon: Icons.gradient_outlined,
          label: 'Saturação',
          min: -1,
          max: 1,
          divisions: 200,
          toMatrix: ColorFilterAddons.saturation,
        ),
        TuneAdjustmentItem(
          id: 'exposure',
          icon: Icons.exposure_outlined,
          label: 'Exposição',
          min: -1,
          max: 1,
          divisions: 200,
          toMatrix: ColorFilterAddons.exposure,
        ),
        TuneAdjustmentItem(
          id: 'temperature',
          icon: Icons.thermostat_outlined,
          label: 'Temperatura',
          min: -0.5,
          max: 0.5,
          divisions: 200,
          labelMultiplier: 200,
          toMatrix: (value) {
            final warm = value > 0 ? 1.0 : 1.0 + value;
            final cool = value < 0 ? 1.0 : 1.0 - value;
            return ColorFilterAddons.rgbScale(warm, 1, cool);
          },
        ),
      ],
    ),
    cropRotateEditor: const CropRotateEditorConfigs(
      enabled: true,
      showAspectRatioButton: true,
      style: CropRotateEditorStyle(
        appBarBackground: AppColors.backgroundDarkSecondary,
        appBarColor: AppColors.textLight,
        background: AppColors.backgroundDark,
      ),
    ),
    filterEditor: FilterEditorConfigs(
      enabled: true,
      filterList: filterList,
      style: const FilterEditorStyle(
        appBarBackground: AppColors.backgroundDarkSecondary,
        appBarColor: AppColors.textLight,
        background: AppColors.backgroundDark,
        previewSelectedTextColor: AppColors.primary,
        previewTextColor: AppColors.textTertiary,
      ),
      icons: const FilterEditorIcons(
        bottomNavBar: Icons.filter_vintage_outlined,
      ),
      widgets: FilterEditorWidgets(
        filterButton: (
          filter,
          isSelected,
          scaleFactor,
          onSelectFilter,
          editorImage,
          filterKey,
        ) {
          final label = filterPresetDisplayLabel(filter.name);
          return _FilterTap(
            key: filterKey,
            onTap: onSelectFilter,
            child: Column(
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.primary
                          : const Color(0xFF242424),
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: SizedBox(
                      width: 64,
                      height: 64,
                      child: editorImage,
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 64),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: isSelected
                          ? AppColors.primary
                          : AppColors.textTertiary,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

/// O slider do pacote reescreve o valor a cada rebuild. No Android o segundo
/// arrasto volta para o primeiro ponto. Enquanto o dedo está em baixo, o
/// valor do gesto manda.
class _StableTuneSlider extends StatefulWidget {
  const _StableTuneSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  State<_StableTuneSlider> createState() => _StableTuneSliderState();
}

class _StableTuneSliderState extends State<_StableTuneSlider> {
  late double _value;
  var _dragging = false;

  @override
  void initState() {
    super.initState();
    _value = widget.value.clamp(widget.min, widget.max);
  }

  @override
  void didUpdateWidget(covariant _StableTuneSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.value.clamp(widget.min, widget.max);
    if (!_dragging && next != _value) {
      _value = next;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Slider(
      min: widget.min,
      max: widget.max,
      divisions: widget.divisions,
      value: _value.clamp(widget.min, widget.max),
      onChangeStart: (_) => _dragging = true,
      onChanged: (next) {
        setState(() => _value = next);
        widget.onChanged(next);
      },
      onChangeEnd: (next) {
        _dragging = false;
        setState(() => _value = next);
        widget.onChangeEnd(next);
      },
    );
  }
}

/// Segurar mostra a foto sem os ajustes. Soltar devolve o slider.
class _TuneOriginalHold extends StatefulWidget {
  const _TuneOriginalHold({required this.editor});

  final TuneEditorState editor;

  @override
  State<_TuneOriginalHold> createState() => _TuneOriginalHoldState();
}

class _TuneOriginalHoldState extends State<_TuneOriginalHold> {
  List<TuneAdjustmentMatrix>? _saved;

  void _setHeld(bool held) {
    final editor = widget.editor;
    if (held) {
      if (_saved != null) {
        return;
      }
      _saved = editor.tuneAdjustmentMatrix.map((item) => item.copy()).toList();
      editor.tuneAdjustmentMatrix = <TuneAdjustmentMatrix>[];
      editor.uiStream.add(null);
      return;
    }
    final saved = _saved;
    _saved = null;
    if (saved == null) {
      return;
    }
    editor.tuneAdjustmentMatrix = saved;
    editor.uiStream.add(null);
  }

  @override
  void dispose() {
    if (_saved != null) {
      _setHeld(false);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Segure para ver a original',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _setHeld(true),
        onPointerUp: (_) => _setHeld(false),
        onPointerCancel: (_) => _setHeld(false),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.compare, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

/// Toque no filtro sem entrar na arena do scroll horizontal. No Android o
/// scroll ganhava o gesto e «Original» não selecionava.
class _FilterTap extends StatefulWidget {
  const _FilterTap({super.key, required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_FilterTap> createState() => _FilterTapState();
}

class _FilterTapState extends State<_FilterTap> {
  Offset? _down;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) => _down = event.position,
      onPointerUp: (event) {
        final down = _down;
        _down = null;
        if (down != null && (event.position - down).distance < 18) {
          widget.onTap();
        }
      },
      onPointerCancel: (_) => _down = null,
      child: widget.child,
    );
  }
}

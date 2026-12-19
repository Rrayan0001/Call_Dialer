import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/models.dart';
import '../../design_system/design_system.dart';
import '../../platform/halo_bridge.dart';

// ---------------------------------------------------------------------------
// Domain model (spec §4 / §8). Positions are normalized 0..1 so posters
// survive screen-ratio changes with focal-point-aware crop.
// ---------------------------------------------------------------------------

class TextLayerData {
  String text;
  String fontFamily; // System | Serif | Condensed | Mono | Editorial
  int fontWeight;
  double sizeRatio; // font size as fraction of canvas height
  double letterSpacing;
  double lineHeight;
  double rotationDeg;
  String alignment; // left | center | right
  int color; // ARGB
  String fillType; // solid | gradient
  int gradientStart;
  int gradientEnd;
  double opacity; // 0..1
  String blendMode; // key into kBlendModes
  double x; // normalized center 0..1
  double y;
  double shadowBlur;
  double shadowOffsetY;
  int shadowColor;
  double outlineWidth;
  int outlineColor;

  TextLayerData({
    this.text = '',
    this.fontFamily = 'System',
    this.fontWeight = 800,
    this.sizeRatio = 0.11,
    this.letterSpacing = 0,
    this.lineHeight = 1.05,
    this.rotationDeg = 0,
    this.alignment = 'center',
    this.color = 0xFFFFFFFF,
    this.fillType = 'solid',
    this.gradientStart = 0xFFFFFFFF,
    this.gradientEnd = 0xFFC9C9C4,
    this.opacity = 1.0,
    this.blendMode = 'normal',
    this.x = 0.5,
    this.y = 0.55,
    this.shadowBlur = 12,
    this.shadowOffsetY = 3,
    this.shadowColor = 0x66000000,
    this.outlineWidth = 0,
    this.outlineColor = 0xFF000000,
  });

  TextLayerData copy() => TextLayerData(
    text: text,
    fontFamily: fontFamily,
    fontWeight: fontWeight,
    sizeRatio: sizeRatio,
    letterSpacing: letterSpacing,
    lineHeight: lineHeight,
    rotationDeg: rotationDeg,
    alignment: alignment,
    color: color,
    fillType: fillType,
    gradientStart: gradientStart,
    gradientEnd: gradientEnd,
    opacity: opacity,
    blendMode: blendMode,
    x: x,
    y: y,
    shadowBlur: shadowBlur,
    shadowOffsetY: shadowOffsetY,
    shadowColor: shadowColor,
    outlineWidth: outlineWidth,
    outlineColor: outlineColor,
  );

  Map<String, dynamic> toJson() => {
    'text': text,
    'fontFamily': fontFamily,
    'fontWeight': fontWeight,
    'sizeRatio': sizeRatio,
    'letterSpacing': letterSpacing,
    'lineHeight': lineHeight,
    'rotationDeg': rotationDeg,
    'alignment': alignment,
    'color': color,
    'fillType': fillType,
    'gradientStart': gradientStart,
    'gradientEnd': gradientEnd,
    'opacity': opacity,
    'blendMode': blendMode,
    'x': x,
    'y': y,
    'shadowBlur': shadowBlur,
    'shadowOffsetY': shadowOffsetY,
    'shadowColor': shadowColor,
    'outlineWidth': outlineWidth,
    'outlineColor': outlineColor,
  };

  factory TextLayerData.fromJson(Map<String, dynamic> j) => TextLayerData(
    text: j['text']?.toString() ?? '',
    fontFamily: j['fontFamily']?.toString() ?? 'System',
    fontWeight: (j['fontWeight'] as num?)?.toInt() ?? 800,
    sizeRatio: (j['sizeRatio'] as num?)?.toDouble() ?? 0.11,
    letterSpacing: (j['letterSpacing'] as num?)?.toDouble() ?? 0,
    lineHeight: (j['lineHeight'] as num?)?.toDouble() ?? 1.05,
    rotationDeg: (j['rotationDeg'] as num?)?.toDouble() ?? 0,
    alignment: j['alignment']?.toString() ?? 'center',
    color: (j['color'] as num?)?.toInt() ?? 0xFFFFFFFF,
    fillType: j['fillType']?.toString() ?? 'solid',
    gradientStart: (j['gradientStart'] as num?)?.toInt() ?? 0xFFFFFFFF,
    gradientEnd: (j['gradientEnd'] as num?)?.toInt() ?? 0xFFC9C9C4,
    opacity: (j['opacity'] as num?)?.toDouble() ?? 1.0,
    blendMode: j['blendMode']?.toString() ?? 'normal',
    x: (j['x'] as num?)?.toDouble() ?? 0.5,
    y: (j['y'] as num?)?.toDouble() ?? 0.55,
    shadowBlur: (j['shadowBlur'] as num?)?.toDouble() ?? 12,
    shadowOffsetY: (j['shadowOffsetY'] as num?)?.toDouble() ?? 3,
    shadowColor: (j['shadowColor'] as num?)?.toInt() ?? 0x66000000,
    outlineWidth: (j['outlineWidth'] as num?)?.toDouble() ?? 0,
    outlineColor: (j['outlineColor'] as num?)?.toInt() ?? 0xFF000000,
  );
}

class ImageTransformData {
  double scale;
  double offsetX; // normalized -0.5..0.5 of canvas width
  double offsetY;
  double rotationDeg;
  bool mirror;
  ImageTransformData({
    this.scale = 1.0,
    this.offsetX = 0.0,
    this.offsetY = 0.0,
    this.rotationDeg = 0.0,
    this.mirror = false,
  });
  ImageTransformData copy() => ImageTransformData(
    scale: scale,
    offsetX: offsetX,
    offsetY: offsetY,
    rotationDeg: rotationDeg,
    mirror: mirror,
  );
  Map<String, dynamic> toJson() => {
    'scale': scale,
    'offsetX': offsetX,
    'offsetY': offsetY,
    'rotationDeg': rotationDeg,
    'mirror': mirror,
  };
  factory ImageTransformData.fromJson(Map<String, dynamic> j) =>
      ImageTransformData(
        scale: (j['scale'] as num?)?.toDouble() ?? 1.0,
        offsetX: (j['offsetX'] as num?)?.toDouble() ?? 0.0,
        offsetY: (j['offsetY'] as num?)?.toDouble() ?? 0.0,
        rotationDeg: (j['rotationDeg'] as num?)?.toDouble() ?? 0.0,
        mirror: j['mirror'] == true,
      );
}

class PosterFilterData {
  double brightness; // -0.5..0.5
  double contrast; // 0.5..1.5
  double saturation; // 0..2
  double temperature; // -1..1
  double vignette; // 0..1
  double grain; // 0..1
  double blur; // 0..20 logical px at export scale
  String preset;
  PosterFilterData({
    this.brightness = 0,
    this.contrast = 1,
    this.saturation = 1,
    this.temperature = 0,
    this.vignette = 0,
    this.grain = 0,
    this.blur = 0,
    this.preset = 'original',
  });
  PosterFilterData copy() => PosterFilterData(
    brightness: brightness,
    contrast: contrast,
    saturation: saturation,
    temperature: temperature,
    vignette: vignette,
    grain: grain,
    blur: blur,
    preset: preset,
  );
  Map<String, dynamic> toJson() => {
    'brightness': brightness,
    'contrast': contrast,
    'saturation': saturation,
    'temperature': temperature,
    'vignette': vignette,
    'grain': grain,
    'blur': blur,
    'preset': preset,
  };
  factory PosterFilterData.fromJson(Map<String, dynamic> j) => PosterFilterData(
    brightness: (j['brightness'] as num?)?.toDouble() ?? 0,
    contrast: (j['contrast'] as num?)?.toDouble() ?? 1,
    saturation: (j['saturation'] as num?)?.toDouble() ?? 1,
    temperature: (j['temperature'] as num?)?.toDouble() ?? 0,
    vignette: (j['vignette'] as num?)?.toDouble() ?? 0,
    grain: (j['grain'] as num?)?.toDouble() ?? 0,
    blur: (j['blur'] as num?)?.toDouble() ?? 0,
    preset: j['preset']?.toString() ?? 'original',
  );
}

class MaskStroke {
  final String mode; // select | erase | restore
  final List<Offset> points; // normalized 0..1 in canvas space
  final double width; // normalized to canvas width
  MaskStroke({required this.mode, required this.points, required this.width});
  Map<String, dynamic> toJson() => {
    'mode': mode,
    'width': width,
    'points': points.map((p) => [p.dx, p.dy]).toList(),
  };
  factory MaskStroke.fromJson(Map<String, dynamic> j) => MaskStroke(
    mode: j['mode']?.toString() ?? 'erase',
    width: (j['width'] as num?)?.toDouble() ?? 0.06,
    points: ((j['points'] as List?) ?? const [])
        .map(
          (p) => Offset(
            ((p as List)[0] as num).toDouble(),
            ((p[1] as num).toDouble()),
          ),
        )
        .toList(),
  );
}

class PosterProjectData {
  String id;
  String contactRef; // lookup key (or number fallback)
  String name;
  String? sourcePath;
  String? maskPath;
  String bgType; // photo | blurred | color | gradient
  int bgColor;
  int bgGradientStart;
  int bgGradientEnd;
  String depthMode; // off | behind | mixed
  String mode; // avatar | poster
  double aspectRatio; // w/h
  TextLayerData mainText;
  TextLayerData frontText;
  ImageTransformData transform;
  PosterFilterData filter;
  List<MaskStroke> maskStrokes;

  PosterProjectData({
    this.id = '',
    required this.contactRef,
    required this.name,
    this.sourcePath,
    this.maskPath,
    this.bgType = 'photo',
    this.bgColor = 0xFF111110,
    this.bgGradientStart = 0xFF2B2B29,
    this.bgGradientEnd = 0xFF111110,
    this.depthMode = 'off',
    this.mode = 'poster',
    this.aspectRatio = 9 / 19.5,
    TextLayerData? mainText,
    TextLayerData? frontText,
    ImageTransformData? transform,
    PosterFilterData? filter,
    List<MaskStroke>? maskStrokes,
  }) : mainText = mainText ?? TextLayerData(text: name),
       frontText =
           frontText ??
           TextLayerData(text: '', y: 0.82, sizeRatio: 0.045, fontWeight: 600),
       transform = transform ?? ImageTransformData(),
       filter = filter ?? PosterFilterData(),
       maskStrokes = maskStrokes ?? [];

  Map<String, dynamic> toJson() => {
    'id': id,
    'contactRef': contactRef,
    'name': name,
    'sourcePath': sourcePath,
    'maskPath': maskPath,
    'bgType': bgType,
    'bgColor': bgColor,
    'bgGradientStart': bgGradientStart,
    'bgGradientEnd': bgGradientEnd,
    'depthMode': depthMode,
    'mode': mode,
    'aspectRatio': aspectRatio,
    'mainText': mainText.toJson(),
    'frontText': frontText.toJson(),
    'transform': transform.toJson(),
    'filter': filter.toJson(),
    'maskStrokes': maskStrokes.map((s) => s.toJson()).toList(),
  };

  factory PosterProjectData.fromJson(Map<String, dynamic> j) =>
      PosterProjectData(
        id: j['id']?.toString() ?? '',
        contactRef: j['contactRef']?.toString() ?? '',
        name: j['name']?.toString() ?? '',
        sourcePath: j['sourcePath']?.toString(),
        maskPath: j['maskPath']?.toString(),
        bgType: j['bgType']?.toString() ?? 'photo',
        bgColor: (j['bgColor'] as num?)?.toInt() ?? 0xFF111110,
        bgGradientStart: (j['bgGradientStart'] as num?)?.toInt() ?? 0xFF2B2B29,
        bgGradientEnd: (j['bgGradientEnd'] as num?)?.toInt() ?? 0xFF111110,
        depthMode: j['depthMode']?.toString() ?? 'off',
        mode: j['mode']?.toString() ?? 'poster',
        aspectRatio: (j['aspectRatio'] as num?)?.toDouble() ?? 9 / 19.5,
        mainText: TextLayerData.fromJson(
          (j['mainText'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
        frontText: TextLayerData.fromJson(
          (j['frontText'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
        transform: ImageTransformData.fromJson(
          (j['transform'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
        filter: PosterFilterData.fromJson(
          (j['filter'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
        maskStrokes: ((j['maskStrokes'] as List?) ?? const [])
            .map((s) => MaskStroke.fromJson((s as Map).cast<String, dynamic>()))
            .toList(),
      );
}

/// Genuine compositing blend modes (spec §4.4) — real canvas operations,
/// never opacity substitutes.
const Map<String, BlendMode> kBlendModes = {
  'normal': BlendMode.srcOver,
  'multiply': BlendMode.multiply,
  'screen': BlendMode.screen,
  'overlay': BlendMode.overlay,
  'softLight': BlendMode.softLight,
  'hardLight': BlendMode.hardLight,
  'darken': BlendMode.darken,
  'lighten': BlendMode.lighten,
  'difference': BlendMode.difference,
  'exclusion': BlendMode.exclusion,
  'colorDodge': BlendMode.colorDodge,
  'colorBurn': BlendMode.colorBurn,
};
const kBlendLabels = <String, String>{
  'normal': 'Normal',
  'multiply': 'Multiply',
  'screen': 'Screen',
  'overlay': 'Overlay',
  'softLight': 'Soft Light',
  'hardLight': 'Hard Light',
  'darken': 'Darken',
  'lighten': 'Lighten',
  'difference': 'Difference',
  'exclusion': 'Exclusion',
  'colorDodge': 'Color Dodge',
  'colorBurn': 'Color Burn',
};

const kFontFamilies = ['System', 'Serif', 'Condensed', 'Mono', 'Editorial'];
String? fontFamilyFor(String name) {
  switch (name) {
    case 'Serif':
    case 'Editorial':
      return 'serif';
    case 'Condensed':
      return 'Roboto Condensed';
    case 'Mono':
      return 'monospace';
    default:
      return 'Roboto';
  }
}

List<double> filterMatrix(PosterFilterData f) {
  // Brightness/contrast/saturation/temperature combined 4x5 color matrix.
  final b = f.brightness * 255 * 0.5;
  final c = f.contrast;
  final s = f.saturation;
  final t = f.temperature;
  // Saturation matrix (luminance weights), contrast/brightness around it.
  final sr = 0.213 * (1 - s) + s;
  final sg = 0.715 * (1 - s);
  final sb = 0.072 * (1 - s);
  final gr = 0.213 * (1 - s);
  final gg = 0.715 * (1 - s) + s;
  final gb = 0.072 * (1 - s);
  final br = 0.213 * (1 - s);
  final bgc = 0.715 * (1 - s);
  final bb = 0.072 * (1 - s) + s;
  final tr = t * 18; // warm positive -> more red, less blue
  final tb = -t * 14;
  return [
    sr * c,
    sg * c,
    sb * c,
    0,
    (-0.5 * c + 0.5) * 255 + b + tr,
    gr * c,
    gg * c,
    gb * c,
    0,
    (-0.5 * c + 0.5) * 255 + b,
    br * c,
    bgc * c,
    bb * c,
    0,
    (-0.5 * c + 0.5) * 255 + b + tb,
    0,
    0,
    0,
    1,
    0,
  ];
}

// ---------------------------------------------------------------------------
// Renderer (spec §4.2 layer stack). All drawing happens inside one saveLayer
// group when blending/depth is active so text genuinely composites against
// the backdrop beneath it — the same code path renders preview and export.
// ---------------------------------------------------------------------------

void _drawImageCover(
  ui.Canvas canvas,
  ui.Image image,
  Size size,
  ImageTransformData tr,
  Paint paint,
) {
  if (image.width == 0 || image.height == 0) return;
  final coverScale =
      math.max(size.width / image.width, size.height / image.height) * tr.scale;
  canvas.save();
  canvas.translate(size.width / 2, size.height / 2);
  canvas.rotate(tr.rotationDeg * math.pi / 180);
  canvas.scale(tr.mirror ? -1 : 1, 1);
  canvas.translate(tr.offsetX * size.width, tr.offsetY * size.height);
  canvas.scale(coverScale, coverScale);
  canvas.drawImage(image, Offset(-image.width / 2, -image.height / 2), paint);
  canvas.restore();
}

void _drawTextLayer(
  ui.Canvas canvas,
  Size size,
  TextLayerData layer,
  PosterPainterModeHint hint,
) {
  if (layer.text.trim().isEmpty) return;
  final fontSize = layer.sizeRatio * size.height;
  if (fontSize <= 0) return;
  final center = Offset(layer.x * size.width, layer.y * size.height);
  final direction = layer.alignment == 'left'
      ? TextAlign.left
      : layer.alignment == 'right'
      ? TextAlign.right
      : TextAlign.center;

  TextStyle styleFor(Paint paint) => TextStyle(
    shadows: [
      Shadow(
        color: Color(layer.shadowColor),
        blurRadius: layer.shadowBlur,
        offset: Offset(0, layer.shadowOffsetY),
      ),
    ],
    fontSize: fontSize,
    fontWeight: FontWeight.values[(layer.fontWeight ~/ 100) - 1],
    fontFamily: fontFamilyFor(layer.fontFamily),
    letterSpacing: layer.letterSpacing,
    height: layer.lineHeight,
    foreground: paint,
  );

  TextPainter buildPainter(Paint paint) {
    final shader = layer.fillType == 'gradient'
        ? LinearGradient(
            colors: [Color(layer.gradientStart), Color(layer.gradientEnd)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(
            Rect.fromCenter(
              center: center,
              width: size.width,
              height: fontSize * 3,
            ),
          )
        : null;
    final effective = Paint.from(paint);
    if (shader != null) effective.shader = shader;
    final tp = TextPainter(
      text: TextSpan(text: layer.text, style: styleFor(effective)),
      textAlign: direction,
      textDirection: TextDirection.ltr,
      maxLines: null,
    );
    tp.layout(
      maxWidth: size.width * (layer.alignment == 'center' ? 0.92 : 0.86),
    );
    return tp;
  }

  final blend = kBlendModes[layer.blendMode] ?? BlendMode.srcOver;
  final fillPaint = Paint()
    ..color = (Color(layer.color).withValues(alpha: layer.opacity))
    ..blendMode = hint.blendAsLayer ? blend : BlendMode.srcOver;

  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.rotate(layer.rotationDeg * math.pi / 180);
  canvas.translate(-center.dx, -center.dy);

  // Outline pass (stroke) then fill pass — real outline, not a blur hack.
  if (layer.outlineWidth > 0) {
    final outlinePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = layer.outlineWidth
      ..color = Color(layer.outlineColor).withValues(alpha: layer.opacity)
      ..blendMode = hint.blendAsLayer ? blend : BlendMode.srcOver;
    final tp = buildPainter(outlinePaint);
    final offset = _layerOffset(tp, center, direction);
    tp.paint(canvas, offset);
  }
  final tp = buildPainter(fillPaint);
  final offset = _layerOffset(tp, center, direction);
  tp.paint(canvas, offset);
  canvas.restore();
}

Offset _layerOffset(TextPainter tp, Offset center, TextAlign direction) {
  double dx;
  switch (direction) {
    case TextAlign.left:
      dx = center.dx - tp.width / 2;
      break;
    case TextAlign.right:
      dx = center.dx - tp.width / 2;
      break;
    default:
      dx = center.dx - tp.width / 2;
  }
  return Offset(dx, center.dy - tp.height / 2);
}

class PosterPainterModeHint {
  final bool blendAsLayer;
  const PosterPainterModeHint({required this.blendAsLayer});
}

class PosterPainter extends CustomPainter {
  final PosterProjectData project;
  final ui.Image? bgImage;
  final ui.Image? maskImage; // flattened alpha (white = subject)
  final bool showMaskOnly;
  final bool forExport;

  const PosterPainter({
    required this.project,
    this.bgImage,
    this.maskImage,
    this.showMaskOnly = false,
    this.forExport = false,
  });

  @override
  void paint(ui.Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final rect = Offset.zero & size;
    final useGroup =
        project.depthMode != 'off' ||
        project.mainText.blendMode != 'normal' ||
        project.frontText.blendMode != 'normal' ||
        showMaskOnly;
    if (useGroup) canvas.saveLayer(rect, Paint());
    try {
      if (showMaskOnly) {
        _drawMaskOnly(canvas, size);
      } else {
        _drawBackground(canvas, size);
        final behind =
            project.depthMode == 'behind' || project.depthMode == 'mixed';
        if (behind) {
          _drawTextLayer(
            canvas,
            size,
            project.mainText,
            PosterPainterModeHint(blendAsLayer: useGroup),
          );
        }
        _drawMaskedSubject(canvas, size);
        if (!behind) {
          _drawTextLayer(
            canvas,
            size,
            project.mainText,
            PosterPainterModeHint(blendAsLayer: useGroup),
          );
        }
        if (project.depthMode == 'mixed') {
          _drawTextLayer(
            canvas,
            size,
            project.frontText,
            PosterPainterModeHint(blendAsLayer: useGroup),
          );
        }
        _drawFinish(canvas, size);
      }
    } finally {
      if (useGroup) canvas.restore();
    }
  }

  void _drawBackground(ui.Canvas canvas, Size size) {
    final p = project;
    switch (p.bgType) {
      case 'color':
        canvas.drawRect(Offset.zero & size, Paint()..color = Color(p.bgColor));
        break;
      case 'gradient':
        final shader = LinearGradient(
          colors: [Color(p.bgGradientStart), Color(p.bgGradientEnd)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Offset.zero & size);
        canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
        break;
      case 'blurred':
        if (bgImage != null) {
          final blurPaint = Paint()
            ..colorFilter = ColorFilter.matrix(filterMatrix(p.filter));
          canvas.saveLayer(Offset.zero & size, Paint());
          _drawImageCover(canvas, bgImage!, size, p.transform, blurPaint);
          canvas.restore();
          final blurLayer = Paint()
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: p.filter.blur + 6,
              sigmaY: p.filter.blur + 6,
            );
          canvas.saveLayer(Offset.zero & size, blurLayer);
          _drawImageCover(canvas, bgImage!, size, p.transform, Paint());
          canvas.restore();
        } else {
          canvas.drawRect(
            Offset.zero & size,
            Paint()..color = Color(p.bgColor),
          );
        }
        break;
      default: // photo
        if (bgImage != null) {
          final paint = Paint()
            ..colorFilter = ColorFilter.matrix(filterMatrix(p.filter));
          _drawImageCover(canvas, bgImage!, size, p.transform, paint);
        } else {
          canvas.drawRect(
            Offset.zero & size,
            Paint()..color = Color(p.bgColor),
          );
        }
    }
  }

  void _drawMaskOnly(ui.Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.black);
    final mask = maskImage;
    if (mask != null) {
      final paint = Paint()
        ..colorFilter = const ColorFilter.matrix([
          1,
          0,
          0,
          0,
          255,
          0,
          1,
          0,
          0,
          255,
          0,
          0,
          1,
          0,
          255,
          1,
          1,
          1,
          0,
          0,
        ]);
      _drawImageCover(canvas, mask, size, project.transform, paint);
    }
  }

  void _drawMaskedSubject(ui.Canvas canvas, Size size) {
    if (project.depthMode == 'off') return;
    final mask = maskImage;
    final image = bgImage;
    if (mask == null || image == null) return;
    // Subject RGB clipped by alpha mask (dstIn) under identical transforms.
    canvas.saveLayer(Offset.zero & size, Paint());
    final paint = Paint()
      ..colorFilter = ColorFilter.matrix(filterMatrix(project.filter));
    _drawImageCover(canvas, image, size, project.transform, paint);
    final maskPaint = Paint()..blendMode = BlendMode.dstIn;
    _drawImageCover(canvas, mask, size, project.transform, maskPaint);
    canvas.restore();
  }

  void _drawFinish(ui.Canvas canvas, Size size) {
    final f = project.filter;
    if (f.vignette > 0.01) {
      final shader = RadialGradient(
        colors: [
          Colors.transparent,
          Colors.black.withValues(alpha: 0.55 * f.vignette),
        ],
        stops: const [0.55, 1.0],
      ).createShader(Offset.zero & size);
      canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
    }
    if (f.grain > 0.01) {
      final rand = math.Random(42); // deterministic: preview == export
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: 0.5 * f.grain);
      final count = (size.width * size.height / 900 * f.grain).toInt().clamp(
        0,
        20000,
      );
      for (var i = 0; i < count; i++) {
        final x = rand.nextDouble() * size.width;
        final y = rand.nextDouble() * size.height;
        canvas.drawRect(Rect.fromLTWH(x, y, 1.2, 1.2), paint);
      }
    }
  }

  @override
  bool shouldRepaint(PosterPainter old) =>
      old.project != project &&
          jsonEncode(old.project.toJson()) != jsonEncode(project.toJson()) ||
      old.bgImage != bgImage ||
      old.maskImage != maskImage ||
      old.showMaskOnly != showMaskOnly;
}

Future<ui.Image?> loadUiImage(String path, {int maxDim = 2048}) async {
  try {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: maxDim,
      targetHeight: maxDim,
    );
    final frame = await codec.getNextFrame();
    return frame.image;
  } catch (_) {
    return null;
  }
}

Future<Uint8List?> renderPosterPng(
  PosterProjectData project,
  ui.Image? bg,
  ui.Image? mask, {
  required int width,
}) async {
  final height = (width / project.aspectRatio).round();
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  PosterPainter(
    project: project,
    bgImage: bg,
    maskImage: mask,
    forExport: true,
  ).paint(canvas, Size(width.toDouble(), height.toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes?.buffer.asUint8List();
}

Future<ui.Image?> flattenMask(
  ui.Image? baseMask,
  List<MaskStroke> strokes,
  Size canvasSize,
) async {
  final w = baseMask?.width ?? canvasSize.width.toInt();
  final h = baseMask?.height ?? canvasSize.height.toInt();
  if (w <= 0 || h <= 0) return null;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  if (baseMask != null) {
    canvas.drawImage(baseMask, Offset.zero, Paint());
  } else {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..color = Colors.black,
    );
  }
  for (final stroke in strokes) {
    final paint = Paint()
      ..blendMode = stroke.mode == 'erase'
          ? BlendMode.dstOut
          : BlendMode.srcOver
      ..color = Colors.white.withValues(alpha: 0.95);
    final radius = stroke.width * w / 2;
    for (final point in stroke.points) {
      canvas.drawCircle(Offset(point.dx * w, point.dy * h), radius, paint);
    }
    // Connect consecutive points so fast strokes stay continuous.
    for (var i = 1; i < stroke.points.length; i++) {
      final a = Offset(
        stroke.points[i - 1].dx * w,
        stroke.points[i - 1].dy * h,
      );
      final b = Offset(stroke.points[i].dx * w, stroke.points[i].dy * h);
      canvas.drawLine(
        a,
        b,
        Paint()
          ..blendMode = stroke.mode == 'erase'
              ? BlendMode.dstOut
              : BlendMode.srcOver
          ..color = Colors.white.withValues(alpha: 0.95)
          ..strokeWidth = radius * 2
          ..strokeCap = StrokeCap.round,
      );
    }
  }
  final picture = recorder.endRecording();
  return picture.toImage(w, h);
}

Future<List<Color>> extractPalette(ui.Image image) async {
  final small = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (small == null) return const [];
  final data = small.buffer.asUint8List();
  final counts = <int, int>{};
  final step = (data.lengthInBytes / 4 / 512).ceil().clamp(1, 100000);
  for (var i = 0; i + 3 < data.length; i += 4 * step) {
    final r = (data[i] ~/ 32) * 32;
    final g = (data[i + 1] ~/ 32) * 32;
    final b = (data[i + 2] ~/ 32) * 32;
    final key = (r << 16) | (g << 8) | b;
    counts[key] = (counts[key] ?? 0) + 1;
  }
  final sorted = counts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return sorted.take(8).map((e) => Color(0xFF000000 | e.key)).toList();
}

// ---------------------------------------------------------------------------
// Editor UI
// ---------------------------------------------------------------------------

enum _EditorTab { photo, background, text, depth, blend, filters, layout }

enum _PosterFlowStep { choose, crop, style }

class PosterEditorScreen extends ConsumerStatefulWidget {
  final String contactRef;
  final String displayName;
  final String? number;
  final PosterProjectData? initialProject;
  const PosterEditorScreen({
    super.key,
    required this.contactRef,
    required this.displayName,
    this.number,
    this.initialProject,
  });
  @override
  ConsumerState<PosterEditorScreen> createState() => _PosterEditorScreenState();
}

class _PosterEditorScreenState extends ConsumerState<PosterEditorScreen> {
  late PosterProjectData _project;
  ui.Image? _bgImage;
  ui.Image? _rawMask;
  ui.Image? _flatMask;
  bool _loading = true;
  bool _segmenting = false;
  String? _segError;
  _PosterFlowStep _flowStep = _PosterFlowStep.choose;
  bool _advanced = false;
  String _photoMode = 'Poster';
  String _nameBeforeAvatar = '';
  int _monogramColor = 0xFF2B2B29;
  bool _cropSegmented = false;
  Size _cropSize = const Size(300, 650);
  _EditorTab _tab = _EditorTab.photo;
  String _brushMode = 'erase';
  double _brushSize = 0.07;
  bool _showMaskOnly = false;
  List<Color> _palette = const [];
  final List<String> _undoStack = [];
  final List<String> _redoStack = [];
  final TextEditingController _mainTextCtrl = TextEditingController();
  final TextEditingController _frontTextCtrl = TextEditingController();
  MaskStroke? _currentStroke;
  double _lastScaleValue = 1.0;
  double _occlusionWarning = 0;

  static const _swatches = <Color>[
    Color(0xFFFFFFFF),
    Color(0xFF000000),
    Color(0xFFF5EFE0),
    Color(0xFF111114),
    Color(0xFF007AFF),
    Color(0xFF30D158),
    Color(0xFFFF453A),
    Color(0xFFFF9F0A),
    Color(0xFFFFD60A),
    Color(0xFFBF5AF2),
    Color(0xFF64D2FF),
    Color(0xFFAC8E68),
  ];

  @override
  void initState() {
    super.initState();
    _project = PosterProjectData(
      contactRef: widget.contactRef,
      name: widget.displayName,
      mainText: TextLayerData(
        text: widget.displayName,
        y: .19,
        sizeRatio: .072,
        fontWeight: 900,
      ),
    );
    _mainTextCtrl.text = _project.mainText.text;
    _frontTextCtrl.text = _project.frontText.text;
    _nameBeforeAvatar = _project.mainText.text;
    _loadExisting();
  }

  @override
  void dispose() {
    _mainTextCtrl.dispose();
    _frontTextCtrl.dispose();
    super.dispose();
  }

  void _syncTextControllers() {
    if (_mainTextCtrl.text != _project.mainText.text) {
      _mainTextCtrl.text = _project.mainText.text;
    }
    if (_frontTextCtrl.text != _project.frontText.text) {
      _frontTextCtrl.text = _project.frontText.text;
    }
  }

  Future<void> _loadExisting() async {
    try {
      if (widget.initialProject != null) {
        _project = PosterProjectData.fromJson(widget.initialProject!.toJson());
        _photoMode = _project.mode == 'avatar' ? 'Avatar' : 'Poster';
        _nameBeforeAvatar = _project.mainText.text;
        _cropSegmented = _project.maskPath != null;
      } else {
        final bridge = ref.read(haloBridgeProvider);
        final pref = await bridge.getContactPref(
          lookupKey: widget.contactRef,
          number: widget.number,
        );
        final posterId = pref?.activePosterId;
        if (posterId != null) {
          final json = await bridge.getPoster(posterId);
          if (json != null && mounted) {
            _project = PosterProjectData.fromJson(json);
            _project.id = posterId;
            _photoMode = _project.mode == 'avatar' ? 'Avatar' : 'Poster';
            _nameBeforeAvatar = _project.mainText.text;
            _cropSegmented = _project.maskPath != null;
          }
        }
      }
      if (_project.sourcePath != null) {
        _bgImage = await loadUiImage(_project.sourcePath!);
        if (_bgImage != null) _palette = await extractPalette(_bgImage!);
      }
      if (_project.maskPath != null) {
        _rawMask = await loadUiImage(_project.maskPath!, maxDim: 1024);
      }
      await _reflattenMask();
    } catch (_) {}
    if (!mounted) return;
    _syncTextControllers();
    setState(() => _loading = false);
    _checkOcclusion();
  }

  Future<void> _reflattenMask() async {
    final flat = await flattenMask(
      _rawMask,
      _project.maskStrokes,
      _bgImage != null
          ? Size(_bgImage!.width.toDouble(), _bgImage!.height.toDouble())
          : const Size(512, 1024),
    );
    if (!mounted) return;
    setState(() => _flatMask = flat);
  }

  Future<void> _checkOcclusion() async {
    final mask = _flatMask;
    if (mask == null || _project.depthMode == 'off') {
      if (_occlusionWarning != 0 && mounted) {
        setState(() => _occlusionWarning = 0);
      }
      return;
    }
    // Estimate how much of the main text box the subject covers.
    final layer = _project.mainText;
    final sample = await _sampleMask(mask);
    if (sample == null || !mounted) return;
    var covered = 0;
    var total = 0;
    final x0 = (layer.x - 0.4).clamp(0.0, 1.0);
    final x1 = (layer.x + 0.4).clamp(0.0, 1.0);
    final y0 = (layer.y - layer.sizeRatio).clamp(0.0, 1.0);
    final y1 = (layer.y + layer.sizeRatio).clamp(0.0, 1.0);
    for (
      var y = (y0 * sample.height).toInt();
      y < (y1 * sample.height).toInt();
      y++
    ) {
      for (
        var x = (x0 * sample.width).toInt();
        x < (x1 * sample.width).toInt();
        x++
      ) {
        final idx = (y * sample.width + x) * 4;
        if (idx + 3 < sample.data.length) {
          total++;
          if (sample.data[idx] > 128) covered++;
        }
      }
    }
    final ratio = total == 0 ? 0.0 : covered / total;
    if (mounted && (ratio - _occlusionWarning).abs() > 0.05) {
      setState(() => _occlusionWarning = ratio);
    }
  }

  Future<({List<int> data, int width, int height})?> _sampleMask(
    ui.Image mask,
  ) async {
    try {
      final scaled = await mask.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (scaled == null) return null;
      return (
        data: scaled.buffer.asUint8List(),
        width: mask.width,
        height: mask.height,
      );
    } catch (_) {
      return null;
    }
  }

  String _snapshot() => jsonEncode(_project.toJson());

  void _pushUndo() {
    _undoStack.add(_snapshot());
    if (_undoStack.length > 50) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _restore(String json) {
    final restored = PosterProjectData.fromJson(
      jsonDecode(json) as Map<String, dynamic>,
    );
    _project = restored;
    _syncTextControllers();
    _reflattenMask();
    _checkOcclusion();
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_snapshot());
    final prev = _undoStack.removeLast();
    setState(() => _restore(prev));
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_snapshot());
    final next = _redoStack.removeLast();
    setState(() => _restore(next));
  }

  void _setPhotoMode(String mode) {
    if (_photoMode == mode) return;
    _pushUndo();
    setState(() {
      _photoMode = mode;
      _project.mode = mode.toLowerCase();
      if (mode == 'Avatar') {
        if (_project.mainText.text.isNotEmpty) {
          _nameBeforeAvatar = _project.mainText.text;
        }
        _project.mainText.text = '';
        _project.frontText.text = '';
        _project.depthMode = 'off';
      } else if (_project.mainText.text.isEmpty) {
        _project.mainText.text = _nameBeforeAvatar.isNotEmpty
            ? _nameBeforeAvatar
            : widget.displayName;
        _project.mainText.y = .19;
        _project.mainText.sizeRatio = .072;
      }
    });
    _syncTextControllers();
  }

  Future<void> _pickPhoto(ImageSource source, {bool segmentNow = true}) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 2400,
      maxHeight: 2400,
      imageQuality: 92,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _project.sourcePath = picked.path;
      _project.bgType = 'photo';
      _project.mode = _photoMode.toLowerCase();
      _project.maskPath = null;
      _project.maskStrokes = [];
      _rawMask = null;
      _flatMask = null;
      _segError = null;
      _cropSegmented = false;
      if (_flowStep == _PosterFlowStep.choose) {
        _flowStep = _PosterFlowStep.crop;
      }
    });
    final image = await loadUiImage(picked.path);
    if (!mounted) return;
    setState(() => _bgImage = image);
    if (image != null) {
      _palette = await extractPalette(image);
      if (mounted) setState(() {});
    }
    if (segmentNow) {
      await _runSegmentation();
    } else if (mounted) {
      setState(() => _flowStep = _PosterFlowStep.crop);
    }
  }

  Future<void> _runSegmentation() async {
    final path = _project.sourcePath;
    if (path == null) return;
    setState(() {
      _segmenting = true;
      _segError = null;
    });
    try {
      final result = await ref.read(haloBridgeProvider).segmentImage(path);
      if (!mounted) return;
      if (result == null) {
        setState(() {
          _segmenting = false;
          _segError = 'Segmentation returned no mask. Manual masking and text-on-top still work.';
        });
        return;
      }
      _project.maskPath = result.maskPath;
      _rawMask = await loadUiImage(result.maskPath, maxDim: 1024);
      _project.maskStrokes = [];
      await _reflattenMask();
      if (!mounted) return;
      setState(() => _segmenting = false);
      _checkOcclusion();
    } on HaloBridgeException catch (e) {
      if (!mounted) return;
      setState(() {
        _segmenting = false;
        _segError =
            '${friendlyBridgeError(e)} Manual masking is available in the Depth tab.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _segmenting = false;
        _segError = 'Segmentation failed: $e. Manual masking is available.';
      });
    }
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_project.sourcePath == null && _project.bgType == 'photo') {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Pick a photo first, or choose a Color/Gradient background.',
          ),
        ),
      );
      return;
    }
    messenger.showSnackBar(const SnackBar(content: Text('Rendering poster…')));
    try {
      final fullBytes = await renderPosterPng(
        _project,
        _bgImage,
        _flatMask,
        width: 1080,
      );
      final thumbBytes = await renderPosterPng(
        _project,
        _bgImage,
        _flatMask,
        width: 360,
      );
      Uint8List? maskBytes;
      if (_flatMask != null) {
        final data = await _flatMask!.toByteData(
          format: ui.ImageByteFormat.png,
        );
        maskBytes = data?.buffer.asUint8List();
      }
      Uint8List? sourceBytes;
      final srcPath = _project.sourcePath;
      if (srcPath != null) {
        final file = File(srcPath);
        if (await file.exists() && await file.length() <= 25 * 1024 * 1024) {
          sourceBytes = await file.readAsBytes();
        }
      }
      final bridge = ref.read(haloBridgeProvider);
      // Preserve existing contact-pref fields when marking this poster active.
      ContactPref? existing;
      try {
        existing = await bridge.getContactPref(
          lookupKey: widget.contactRef,
          number: widget.number,
        );
      } catch (_) {}
      final posterId = await bridge.savePoster(
        project: {
          ..._project.toJson(),
          'id': _project.id,
          'contactRef': widget.contactRef,
        },
        contactRef: widget.contactRef,
        posterBytes: fullBytes,
        thumbBytes: thumbBytes,
        maskBytes: maskBytes,
        sourceBytes: sourceBytes,
      );
      if (posterId.isNotEmpty) {
        _project.id = posterId;
        await bridge.saveContactPref({
          'id': existing?.id ?? '',
          'lookupKey': widget.contactRef,
          'numbers': [
            if (widget.number != null) widget.number!,
            ...existing?.numbers.where((n) => n != widget.number) ?? const [],
          ],
          'preferredAccount': existing?.preferredAccount,
          'ringtoneRef': existing?.ringtoneRef,
          'activePosterId': posterId,
          'blocked': existing?.blocked ?? false,
          if (existing?.favoriteRank != null)
            'favoriteRank': existing!.favoriteRank,
        });
      }
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Poster saved and set active for this contact.'),
        ),
      );
      Navigator.of(context).pop(<String, dynamic>{
        'posterId': posterId,
        'width': 1080,
        'height': (1080 / _project.aspectRatio).round(),
      });
    } on HaloBridgeException catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(friendlyBridgeError(e))));
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('Save failed: $e')));
    }
  }

  // ---- Canvas gestures, routed by active tab ----

  void _onScaleStart(ScaleStartDetails details) {
    _pushUndo();
    _lastScaleValue = 1.0;
  }

  void _onScaleUpdate(ScaleUpdateDetails details, [Size? canvasSize]) {
    setState(() {
      final tr = _project.transform;
      final factor = details.scale / _lastScaleValue;
      if (factor > 0) {
        tr.scale = (tr.scale * factor).clamp(0.4, 4.0);
        _lastScaleValue = details.scale;
      }
      final size = canvasSize ?? _cropSize;
      if (size.width > 0 && size.height > 0) {
        tr.offsetX = (tr.offsetX + details.focalPointDelta.dx / size.width)
            .clamp(-0.6, 0.6);
        tr.offsetY = (tr.offsetY + details.focalPointDelta.dy / size.height)
            .clamp(-0.6, 0.6);
      }
      if (details.pointerCount >= 2) {
        tr.rotationDeg = (tr.rotationDeg + details.rotation * 180 / 3.14159265)
            .clamp(-180, 180);
      }
    });
    _checkOcclusion();
  }

  void _onPanStart(DragStartDetails details, Size canvasPixelSize) {
    _pushUndo();
    if (_tab == _EditorTab.depth &&
        (_brushMode == 'select' ||
            _brushMode == 'erase' ||
            _brushMode == 'restore')) {
      final normalized = Offset(
        (details.localPosition.dx / canvasPixelSize.width).clamp(0.0, 1.0),
        (details.localPosition.dy / canvasPixelSize.height).clamp(0.0, 1.0),
      );
      _currentStroke = MaskStroke(
        mode: _brushMode,
        points: [normalized],
        width: _brushSize,
      );
    }
  }

  void _onPanUpdate(DragUpdateDetails details, Size canvasPixelSize) {
    final normalized = Offset(
      (details.localPosition.dx / canvasPixelSize.width).clamp(0.0, 1.0),
      (details.localPosition.dy / canvasPixelSize.height).clamp(0.0, 1.0),
    );
    setState(() {
      if (_tab == _EditorTab.depth && _currentStroke != null) {
        _currentStroke!.points.add(normalized);
      } else if (_tab == _EditorTab.text) {
        final layer = _project.mainText;
        layer.x = (layer.x + details.delta.dx / canvasPixelSize.width).clamp(
          0.02,
          0.98,
        );
        layer.y = (layer.y + details.delta.dy / canvasPixelSize.height).clamp(
          0.02,
          0.98,
        );
      }
    });
  }

  Future<void> _onPanEnd() async {
    if (_tab == _EditorTab.depth && _currentStroke != null) {
      _project.maskStrokes.add(_currentStroke!);
      _currentStroke = null;
      await _reflattenMask();
      _checkOcclusion();
    }
  }

  Widget _preview(double availableWidth) {
    final width = availableWidth.clamp(220.0, 360.0);
    final aspect = _project.aspectRatio;
    final height = width / aspect;
    return Center(
      child: SizedBox(
        width: width,
        height: height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final pixelSize = Size(constraints.maxWidth, constraints.maxHeight);
            final painter = PosterPainter(
              project: _project,
              bgImage: _bgImage,
              maskImage: _showMaskOnly ? (_flatMask ?? _rawMask) : _flatMask,
              showMaskOnly: _showMaskOnly,
            );
            Widget canvas = CustomPaint(size: pixelSize, painter: painter);
            if (_currentStroke != null) {
              canvas = Stack(
                children: [
                  canvas,
                  CustomPaint(
                    size: pixelSize,
                    painter: _LiveStrokePainter(_currentStroke!, pixelSize),
                  ),
                ],
              );
            }
            return ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: GestureDetector(
                onScaleStart: _tab == _EditorTab.photo ? _onScaleStart : null,
                onScaleUpdate: _tab == _EditorTab.photo
                    ? (d) => _onScaleUpdate(d, pixelSize)
                    : null,
                onPanStart: _tab == _EditorTab.photo
                    ? null
                    : (d) => _onPanStart(d, pixelSize),
                onPanUpdate: _tab == _EditorTab.photo
                    ? null
                    : (d) => _onPanUpdate(d, pixelSize),
                onPanEnd: _tab == _EditorTab.photo ? null : (_) => _onPanEnd(),
                child: canvas,
              ),
            );
          },
        ),
      ),
    );
  }

  PosterProjectData _projectCopy({
    bool hideText = false,
    ImageTransformData? transformOverride,
    PosterFilterData? filterOverride,
  }) {
    final copy = PosterProjectData.fromJson(_project.toJson());
    if (hideText) {
      copy.mainText.text = '';
      copy.frontText.text = '';
      copy.depthMode = 'off';
    }
    if (transformOverride != null) copy.transform = transformOverride.copy();
    if (filterOverride != null) copy.filter = filterOverride.copy();
    return copy;
  }

  Widget _styledPreview({
    required double width,
    required double height,
    bool circle = false,
    bool hideText = false,
    ImageTransformData? transformOverride,
    PosterFilterData? filterOverride,
  }) {
    final copy = _projectCopy(
      hideText: hideText,
      transformOverride: transformOverride,
      filterOverride: filterOverride,
    );
    Widget preview;
    if (_bgImage == null && copy.sourcePath == null && copy.bgType == 'photo') {
      final initials = initialsOf(
        copy.name.isEmpty ? widget.displayName : copy.name,
      );
      preview = Container(
        color: Color(_monogramColor),
        alignment: Alignment.center,
        child: Text(
          initials,
          style: TextStyle(
            color: Color(_monogramColor).computeLuminance() > .55
                ? Colors.black
                : Colors.white,
            fontSize: width * .34,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    } else {
      preview = CustomPaint(
        size: Size(width, height),
        painter: PosterPainter(
          project: copy,
          bgImage: _bgImage,
          maskImage: hideText ? null : _flatMask,
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(circle ? 999 : 28),
      child: SizedBox(width: width, height: height, child: preview),
    );
  }

  void _selectMonogram(int color) {
    _pushUndo();
    setState(() {
      _monogramColor = color;
      _project.bgType = 'color';
      _project.bgColor = color;
      _project.sourcePath = null;
      _project.mode = _photoMode.toLowerCase();
      _project.depthMode = 'off';
      final layer = _project.mainText;
      layer.x = .5;
      layer.alignment = 'center';
      layer.fillType = 'solid';
      layer.fontFamily = 'System';
      if (_photoMode == 'Avatar') {
        layer.text = initialsOf(widget.displayName);
        layer.y = .52;
        layer.sizeRatio = .24;
        layer.fontWeight = 800;
      } else {
        if (layer.text.isEmpty || layer.text.length <= 3) {
          layer.text = widget.displayName;
        }
        layer.y = .19;
        layer.sizeRatio = .072;
        layer.fontWeight = 900;
      }
    });
    _syncTextControllers();
  }

  void _selectEmoji(String emoji) {
    _pushUndo();
    setState(() {
      _project.bgType = 'color';
      _project.bgColor = 0xFF1B1B1A;
      _project.sourcePath = null;
      _project.mode = _photoMode.toLowerCase();
      _project.depthMode = 'off';
      final layer = _project.mainText;
      layer.text = emoji;
      layer.x = .5;
      layer.y = .5;
      layer.sizeRatio = .30;
      layer.fontFamily = 'System';
      layer.fontWeight = 400;
      layer.color = 0xFFFFFFFF;
      layer.alignment = 'center';
    });
    _syncTextControllers();
  }

  Future<void> _customizeFromChooser() async {
    if (_project.sourcePath != null) {
      setState(() => _flowStep = _PosterFlowStep.crop);
    } else {
      setState(() {
        _tab = _EditorTab.text;
        _flowStep = _PosterFlowStep.style;
      });
    }
  }

  Future<void> _confirmChooser() async {
    if (_project.sourcePath != null) {
      setState(() => _flowStep = _PosterFlowStep.crop);
      return;
    }
    await _save();
  }

  Future<void> _confirmCrop() async {
    if (_project.sourcePath != null &&
        _rawMask == null &&
        !_cropSegmented &&
        !_segmenting) {
      await _runSegmentation();
      _cropSegmented = true;
    }
    if (!mounted) return;
    setState(() {
      _tab = _EditorTab.text;
      if (_photoMode == 'Poster' &&
          _rawMask != null &&
          _project.depthMode == 'off') {
        _project.depthMode = 'behind';
      }
      _flowStep = _PosterFlowStep.style;
    });
    _syncTextControllers();
  }

  Widget _buildChooser() {
    final scheme = Theme.of(context).colorScheme;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final avatarSize = (screenWidth - 90).clamp(190.0, 300.0);
    var posterWidth = (screenWidth - 120).clamp(190.0, 290.0);
    var posterHeight = posterWidth / _project.aspectRatio;
    if (posterHeight > 400) {
      posterHeight = 400;
      posterWidth = posterHeight * _project.aspectRatio;
    }
    final monogramColors = <int>{
      _monogramColor,
      0xFF111110,
      0xFF2B2B29,
      0xFF8E8E89,
      0xFFF5EFE0,
      ..._palette.take(4).map((c) => c.toARGB32()),
    }.toList();
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                  Expanded(
                    child: Center(
                      child: SizedBox(
                        width: 205,
                        child: SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                              value: 'Avatar',
                              label: Text('Avatar'),
                            ),
                            ButtonSegment(
                              value: 'Poster',
                              label: Text('Poster'),
                            ),
                          ],
                          selected: {_photoMode},
                          onSelectionChanged: (s) => _setPhotoMode(s.first),
                        ),
                      ),
                    ),
                  ),
                  IconButton.filled(
                    tooltip: 'Confirm',
                    onPressed: _confirmChooser,
                    icon: const Icon(Icons.check_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Center(
                child: _photoMode == 'Avatar'
                    ? _styledPreview(
                        width: avatarSize,
                        height: avatarSize,
                        circle: true,
                      )
                    : _styledPreview(width: posterWidth, height: posterHeight),
              ),
              const SizedBox(height: 18),
              Center(
                child: FilledButton(
                  onPressed: _segmenting ? null : _customizeFromChooser,
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 12,
                    ),
                  ),
                  child: const Text('Customize'),
                ),
              ),
              if (_segmenting) ...[
                const SizedBox(height: 18),
                const LinearProgressIndicator(),
                const SizedBox(height: 6),
                const Text(
                  'Detecting subject…',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13),
                ),
              ],
              const SizedBox(height: 28),
              Text(
                'Photos',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Material(
                color: Theme.of(context).inputDecorationTheme.fillColor!,
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: SizedBox(
                    width: 54,
                    height: 68,
                    child: _project.sourcePath == null
                        ? const Icon(Icons.photo_library_outlined, size: 30)
                        : _styledPreview(width: 54, height: 68),
                  ),
                  title: const Text('Choose a Photo'),
                  subtitle: Text(
                    _project.sourcePath == null
                        ? 'Once added, photos from your library will appear here.'
                        : 'Photo added. Tap to choose another.',
                  ),
                  trailing: _project.sourcePath == null
                      ? const Icon(Icons.chevron_right_rounded)
                      : Icon(Icons.check_circle_rounded, color: scheme.primary),
                  onTap: () =>
                      _pickPhoto(ImageSource.gallery, segmentNow: false),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Avatar styles',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 64,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: monogramColors.length + 6,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    if (index < monogramColors.length) {
                      final color = monogramColors[index];
                      final selected =
                          _project.bgType == 'color' &&
                          _project.bgColor == color &&
                          _project.sourcePath == null;
                      return Semantics(
                        button: true,
                        selected: selected,
                        label: 'Monogram',
                        child: GestureDetector(
                          onTap: () => _selectMonogram(color),
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(color),
                              border: Border.all(
                                color: selected
                                    ? scheme.primary
                                    : Colors.transparent,
                                width: 3,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              initialsOf(widget.displayName),
                              style: TextStyle(
                                color: Color(color).computeLuminance() > .55
                                    ? Colors.black
                                    : Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      );
                    }
                    const emojis = ['😀', '🐶', '🐱', '🦊', '⭐', '❤️'];
                    final emoji = emojis[index - monogramColors.length];
                    final selected = _project.mainText.text == emoji;
                    return Semantics(
                      button: true,
                      selected: selected,
                      label: 'Sticker $emoji',
                      child: GestureDetector(
                        onTap: () => _selectEmoji(emoji),
                        child: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: scheme.surfaceContainerHighest,
                            border: Border.all(
                              color: selected
                                  ? scheme.primary
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 28),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCrop() {
    final scheme = Theme.of(context).colorScheme;
    final current = _project.transform;
    final baseScale = current.scale.clamp(1.0, 4.0);
    final suggestions = <ImageTransformData>[
      ImageTransformData(
        scale: baseScale,
        rotationDeg: current.rotationDeg,
        mirror: current.mirror,
      ),
      ImageTransformData(
        scale: (baseScale * 1.25).clamp(1.0, 4.0),
        offsetY: -.06,
        rotationDeg: current.rotationDeg,
        mirror: current.mirror,
      ),
      ImageTransformData(
        scale: (baseScale * 1.6).clamp(1.0, 4.0),
        offsetY: -.12,
        rotationDeg: current.rotationDeg,
        mirror: current.mirror,
      ),
      ImageTransformData(
        scale: (baseScale * 1.3).clamp(1.0, 4.0),
        offsetX: -.14,
        offsetY: -.06,
        rotationDeg: current.rotationDeg,
        mirror: current.mirror,
      ),
      ImageTransformData(
        scale: (baseScale * 1.3).clamp(1.0, 4.0),
        offsetX: .14,
        offsetY: -.06,
        rotationDeg: current.rotationDeg,
        mirror: current.mirror,
      ),
      ImageTransformData(
        scale: (baseScale * 2.0).clamp(1.0, 4.0),
        offsetY: -.18,
        rotationDeg: current.rotationDeg,
        mirror: current.mirror,
      ),
    ];
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () =>
                        setState(() => _flowStep = _PosterFlowStep.choose),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'Move and Scale',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton.filled(
                    tooltip: 'Choose',
                    onPressed: _segmenting ? null : _confirmCrop,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                    ),
                    icon: const Icon(Icons.check_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final availableHeight = box.maxHeight - 24;
                  var width = math.min(
                    box.maxWidth - 48,
                    availableHeight * _project.aspectRatio,
                  );
                  width = width.clamp(220.0, 360.0);
                  final height = width / _project.aspectRatio;
                  _cropSize = Size(width, height);
                  return Center(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        GestureDetector(
                          onScaleStart: _onScaleStart,
                          onScaleUpdate: (d) => _onScaleUpdate(d, _cropSize),
                          onScaleEnd: (_) => _checkOcclusion(),
                          child: _styledPreview(
                            width: width,
                            height: height,
                            hideText: true,
                          ),
                        ),
                        if (_photoMode == 'Avatar')
                          IgnorePointer(
                            child: SizedBox(
                              width: width,
                              height: height,
                              child: CustomPaint(
                                painter: _CircleGuidePainter(),
                              ),
                            ),
                          ),
                        if (_segmenting)
                          const CircularProgressIndicator(color: Colors.white),
                      ],
                    ),
                  );
                },
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.crop_free_rounded,
                    color: Colors.white70,
                    size: 18,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Pinch to crop',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 86,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                itemCount: suggestions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final suggestion = suggestions[index];
                  final selected =
                      (current.scale - suggestion.scale).abs() < .01 &&
                      (current.offsetX - suggestion.offsetX).abs() < .01 &&
                      (current.offsetY - suggestion.offsetY).abs() < .01;
                  return Semantics(
                    button: true,
                    selected: selected,
                    label: 'Crop suggestion ${index + 1}',
                    child: GestureDetector(
                      onTap: () {
                        _pushUndo();
                        setState(() => _project.transform = suggestion.copy());
                      },
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected ? scheme.primary : Colors.white24,
                            width: selected ? 3 : 1,
                          ),
                        ),
                        clipBehavior: Clip.hardEdge,
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: _styledPreview(
                            width: 64,
                            height: 88,
                            hideText: true,
                            transformOverride: suggestion,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  thumbColor: Colors.white,
                  activeTrackColor: Colors.white,
                  inactiveTrackColor: Colors.white24,
                ),
                child: Slider(
                  value: current.scale.clamp(.4, 4.0),
                  min: .4,
                  max: 4,
                  divisions: 72,
                  label: 'Zoom',
                  onChanged: (v) => setState(() => current.scale = v),
                  onChangeEnd: (_) => _pushUndo(),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  List<(String, String, PosterFilterData Function())> _filterPresets() => [
    ('Natural', 'original', () => PosterFilterData()),
    (
      'Portrait',
      'portrait',
      () => PosterFilterData(brightness: .06, saturation: 1.05, vignette: .25),
    ),
    (
      'Cinematic',
      'cinematic',
      () => PosterFilterData(
        contrast: 1.15,
        saturation: .85,
        temperature: -.25,
        vignette: .35,
      ),
    ),
    (
      'Mono',
      'monochrome',
      () => PosterFilterData(saturation: 0, contrast: 1.1),
    ),
    (
      'Warm color',
      'warm',
      () => PosterFilterData(temperature: .6, saturation: 1.15),
    ),
    (
      'Cool color',
      'cool',
      () => PosterFilterData(temperature: -.6, saturation: 1.05),
    ),
  ];

  void _applyFilterPreset(String name, PosterFilterData Function() make) {
    _pushUndo();
    setState(() => _project.filter = make()..preset = name);
  }

  void _selectDepth(String mode) {
    if (mode != 'off' && _rawMask == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Subject detection needed for depth. Detecting…'),
        ),
      );
      if (_project.sourcePath != null && !_segmenting) _runSegmentation();
      return;
    }
    _pushUndo();
    setState(() => _project.depthMode = mode);
    _checkOcclusion();
  }

  Future<void> _showFontColorSheet() async {
    final layer = _project.mainText;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Font & Color',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              TextField(
                controller: _mainTextCtrl,
                decoration: const InputDecoration(labelText: 'Name on poster'),
                onChanged: (v) => setState(() => layer.text = v),
              ),
              const SizedBox(height: 18),
              const Text(
                'Font',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final family in kFontFamilies)
                    GestureDetector(
                      onTap: () {
                        _pushUndo();
                        setState(() => layer.fontFamily = family);
                      },
                      child: Container(
                        width: 68,
                        height: 54,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: layer.fontFamily == family
                                ? Theme.of(sheetContext).colorScheme.primary
                                : Theme.of(sheetContext).dividerColor,
                            width: layer.fontFamily == family ? 2.5 : 1,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Aa',
                          style: TextStyle(
                            fontFamily: fontFamilyFor(family),
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              _slider(
                'Size',
                layer.sizeRatio,
                .03,
                .24,
                (v) => layer.sizeRatio = v,
                onChangeEnd: _pushUndo,
              ),
              const Text(
                'Weight',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final weight in [500, 700, 900])
                    ChoiceChip(
                      label: Text('$weight'),
                      selected: layer.fontWeight == weight,
                      onSelected: (_) {
                        _pushUndo();
                        setState(() => layer.fontWeight = weight);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Color',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              _swatchRow([..._palette, ..._swatches], Color(layer.color), (c) {
                _pushUndo();
                layer.color = c.toARGB32();
                layer.fillType = 'solid';
              }),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.color_lens_outlined),
                  label: const Text('Custom hex…'),
                  onPressed: () async {
                    final value = await _pickHex(layer.color);
                    if (value != null && mounted) {
                      _pushUndo();
                      setState(() {
                        layer.color = value;
                        layer.fillType = 'solid';
                      });
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStyle() {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 16, 4),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => setState(
                      () => _flowStep = _project.sourcePath != null
                          ? _PosterFlowStep.crop
                          : _PosterFlowStep.choose,
                    ),
                    child: const Text('Cancel', style: TextStyle(fontSize: 16)),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.primary,
                      foregroundColor: scheme.onPrimary,
                      minimumSize: const Size(72, 44),
                    ),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  var width = math.min(
                    box.maxWidth - 32,
                    (box.maxHeight - 12) * _project.aspectRatio,
                  );
                  width = width.clamp(200.0, 360.0);
                  return _preview(width);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: GlassPanel(
                radius: 28,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _mainTextCtrl,
                      enabled: _photoMode == 'Poster',
                      decoration: const InputDecoration(
                        labelText: 'Poster name',
                        prefixIcon: Icon(Icons.title_rounded),
                      ),
                      onChanged: (v) =>
                          setState(() => _project.mainText.text = v),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.text_fields_rounded),
                      label: const Text('Font & Color'),
                      onPressed: _photoMode == 'Poster'
                          ? _showFontColorSheet
                          : null,
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'off', label: Text('In front')),
                        ButtonSegment(value: 'behind', label: Text('Behind')),
                        ButtonSegment(value: 'mixed', label: Text('Mixed')),
                      ],
                      selected: {_project.depthMode},
                      onSelectionChanged: (s) => _selectDepth(s.first),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _project.filter.preset == 'original'
                          ? 'Natural'
                          : _project.filter.preset,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 84,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _filterPresets().length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final (label, preset, make) = _filterPresets()[index];
                          final selected = _project.filter.preset == preset;
                          return Semantics(
                            button: true,
                            selected: selected,
                            label: '$label filter',
                            child: GestureDetector(
                              onTap: () => _applyFilterPreset(preset, make),
                              child: SizedBox(
                                width: 64,
                                child: Column(
                                  children: [
                                    Container(
                                      width: 56,
                                      height: 56,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: selected
                                              ? scheme.primary
                                              : Colors.transparent,
                                          width: 2.5,
                                        ),
                                      ),
                                      clipBehavior: Clip.hardEdge,
                                      child: Align(
                                        alignment: Alignment.topCenter,
                                        child: _styledPreview(
                                          width: 56,
                                          height: 78,
                                          filterOverride: make(),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Choose photo',
                          onPressed: () => _pickPhoto(
                            ImageSource.gallery,
                            segmentNow: false,
                          ),
                          icon: const Icon(Icons.photo_library_outlined),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          icon: const Icon(Icons.tune_rounded),
                          label: const Text('More edits'),
                          onPressed: () => setState(() => _advanced = true),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.visibility_outlined),
                          label: const Text('Preview calls'),
                          onPressed: _showCallPreview,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = ref.watch(settingsProvider).reduceMotion;
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator.adaptive()),
      );
    }
    if (!_advanced) {
      return switch (_flowStep) {
        _PosterFlowStep.choose => _buildChooser(),
        _PosterFlowStep.crop => _buildCrop(),
        _PosterFlowStep.style => _buildStyle(),
      };
    }
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back to poster styling',
          onPressed: () => setState(() => _advanced = false),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(
          _project.name.isEmpty ? 'Poster Studio' : 'Poster · ${_project.name}',
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.undo),
            tooltip: 'Undo',
            onPressed: _undoStack.isEmpty ? null : _undo,
          ),
          IconButton(
            icon: const Icon(Icons.redo),
            tooltip: 'Redo',
            onPressed: _redoStack.isEmpty ? null : _redo,
          ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 720;
                final preview = Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Column(
                      children: [
                        _preview(constraints.maxWidth - 32),
                        if (_segmenting)
                          const Padding(
                            padding: EdgeInsets.only(top: 12),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                SizedBox(width: 10),
                                Text('Segmenting subject on-device…'),
                              ],
                            ),
                          ),
                        if (_segError != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              _segError!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        if (_occlusionWarning > 0.6 &&
                            _project.depthMode != 'off')
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              'Warning: the subject covers about '
                              '${(_occlusionWarning * 100).round()}% of the name area. '
                              'The caller identity still shows in the call UI.',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
                final controls = SizedBox(
                  width: wide ? 360 : constraints.maxWidth,
                  child: Column(
                    children: [
                      _tabBar(),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 220),
                          child: SingleChildScrollView(
                            key: ValueKey(_tab),
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                            child: _tabBody(),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      preview,
                      VerticalDivider(
                        width: 1,
                        color: Theme.of(context).dividerColor,
                      ),
                      controls,
                    ],
                  );
                }
                return Column(
                  children: [
                    preview,
                    Divider(height: 1, color: Theme.of(context).dividerColor),
                    SizedBox(
                      height: constraints.maxHeight * 0.42,
                      child: controls,
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _tabBar() {
    const tabs = <_EditorTab, (IconData, String)>{
      _EditorTab.photo: (Icons.photo_outlined, 'Photo'),
      _EditorTab.background: (Icons.landscape_outlined, 'Background'),
      _EditorTab.text: (Icons.title, 'Text'),
      _EditorTab.depth: (Icons.layers_outlined, 'Depth'),
      _EditorTab.blend: (Icons.opacity, 'Blend'),
      _EditorTab.filters: (Icons.tune, 'Filters'),
      _EditorTab.layout: (Icons.dashboard_outlined, 'Layout'),
    };
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          for (final entry in tabs.entries)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                avatar: Icon(entry.value.$1, size: 16),
                label: Text(entry.value.$2),
                selected: _tab == entry.key,
                onSelected: (_) => setState(() => _tab = entry.key),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.visibility_outlined),
            tooltip: 'Preview call screens',
            onPressed: _showCallPreview,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Reset adjustments',
            onPressed: () {
              _pushUndo();
              setState(() {
                _project.transform = ImageTransformData();
                _project.filter = PosterFilterData();
              });
            },
          ),
        ],
      ),
    );
  }

  void _showCallPreview() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Call previews'),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final mode in const [
                'Incoming',
                'Outgoing',
                'Active · lock-screen privacy: full',
                'Active · name only',
                'Active · generic',
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mode,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: SizedBox(
                          height: 150,
                          width: 320,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              CustomPaint(
                                painter: PosterPainter(
                                  project: _project,
                                  bgImage: _bgImage,
                                  maskImage: _flatMask,
                                ),
                              ),
                              if (mode.contains('name only') ||
                                  mode.contains('generic'))
                                Container(
                                  color: Colors.black.withValues(alpha: 0.55),
                                ),
                              Center(
                                child: Text(
                                  mode.contains('generic')
                                      ? 'Phone call'
                                      : _project.name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black54,
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (mode == 'Incoming')
                                const Positioned(
                                  bottom: 10,
                                  left: 0,
                                  right: 0,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      _MockButton(
                                        Icons.call_end,
                                        Color(0xFF141413),
                                      ),
                                      SizedBox(width: 24),
                                      _MockButton(Icons.call, Colors.white),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged, {
    String? suffix,
    VoidCallback? onChangeEnd,
    int divisions = 50,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
            Text(
              '${value.toStringAsFixed(2)}$suffix',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: (v) => setState(() => onChanged(v)),
          onChangeEnd: (_) {
            onChangeEnd?.call();
            _checkOcclusion();
          },
        ),
      ],
    );
  }

  Widget _swatchRow(
    List<Color> colors,
    Color selected,
    ValueChanged<Color> onPick,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final c in colors)
          GestureDetector(
            onTap: () => setState(() => onPick(c)),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c,
                border: Border.all(
                  color: (c.toARGB32() == selected.toARGB32())
                      ? Theme.of(context).colorScheme.primary
                      : Colors.white24,
                  width: (c.toARGB32() == selected.toARGB32()) ? 3 : 1,
                ),
              ),
              child: (c.toARGB32() == selected.toARGB32())
                  ? const Icon(Icons.check, color: Colors.white, size: 18)
                  : null,
            ),
          ),
      ],
    );
  }

  Future<int?> _pickHex(int current) async {
    final controller = TextEditingController(
      text:
          '#${current.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
    );
    final result = await showDialog<int?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hex color'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: '#RRGGBB'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              var text = controller.text.trim().replaceFirst('#', '');
              if (text.length == 6) text = 'FF$text';
              final value = int.tryParse(text, radix: 16);
              Navigator.of(dialogContext).pop(value);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    return result;
  }

  Widget _tabBody() {
    switch (_tab) {
      case _EditorTab.photo:
        return _photoTab();
      case _EditorTab.background:
        return _backgroundTab();
      case _EditorTab.text:
        return _textTab(activeFront: false);
      case _EditorTab.depth:
        return _depthTab();
      case _EditorTab.blend:
        return _blendTab();
      case _EditorTab.filters:
        return _filtersTab();
      case _EditorTab.layout:
        return _layoutTab();
    }
  }

  Widget _photoTab() {
    final tr = _project.transform;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Pick photo'),
                onPressed: () => _pickPhoto(ImageSource.gallery),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Take photo'),
                onPressed: () => _pickPhoto(ImageSource.camera),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Pinch to zoom, use two fingers to rotate. The mask follows the same transform, so depth stays aligned.',
          style: TextStyle(fontSize: 13),
        ),
        _slider(
          'Zoom',
          tr.scale,
          0.4,
          4.0,
          (v) => tr.scale = v,
          onChangeEnd: _pushUndo,
        ),
        _slider(
          'Rotate (°)',
          tr.rotationDeg,
          -45,
          45,
          (v) => tr.rotationDeg = v,
          onChangeEnd: _pushUndo,
          divisions: 90,
        ),
        _slider(
          'Pan X',
          tr.offsetX,
          -0.5,
          0.5,
          (v) => tr.offsetX = v,
          onChangeEnd: _pushUndo,
        ),
        _slider(
          'Pan Y',
          tr.offsetY,
          -0.5,
          0.5,
          (v) => tr.offsetY = v,
          onChangeEnd: _pushUndo,
        ),
        SwitchListTile(
          title: const Text('Mirror'),
          value: tr.mirror,
          onChanged: (v) {
            _pushUndo();
            setState(() => tr.mirror = v);
          },
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.restart_alt),
          label: const Text('Reset photo transform'),
          onPressed: () {
            _pushUndo();
            setState(() => _project.transform = ImageTransformData());
          },
        ),
        const SizedBox(height: 12),
        Text(
          'Subject segmentation',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Text(
          _rawMask != null
              ? 'AI mask ready. Refine it in the Depth tab.'
              : 'Uses the bundled ML Kit Selfie Segmentation model, fully offline. '
                    'No mask? Text-on-top and manual masking still work.',
          style: const TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: _segmenting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_fix_high_outlined),
          label: const Text('Re-run segmentation'),
          onPressed: _project.sourcePath == null || _segmenting
              ? null
              : _runSegmentation,
        ),
      ],
    );
  }

  Widget _backgroundTab() {
    final p = _project;
    final allColors = [..._palette, ..._swatches];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Background type',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(
              value: 'photo',
              label: Text('Photo'),
              icon: Icon(Icons.image),
            ),
            ButtonSegment(
              value: 'blurred',
              label: Text('Blurred'),
              icon: Icon(Icons.blur_on),
            ),
            ButtonSegment(value: 'color', label: Text('Color')),
            ButtonSegment(value: 'gradient', label: Text('Gradient')),
          ],
          selected: {p.bgType},
          onSelectionChanged: (s) {
            _pushUndo();
            setState(() => p.bgType = s.first);
          },
        ),
        const SizedBox(height: 16),
        if (p.bgType == 'color' || p.bgType == 'gradient') ...[
          Text(
            p.bgType == 'color' ? 'Solid color' : 'Gradient start',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          _swatchRow(
            allColors,
            Color(p.bgType == 'color' ? p.bgColor : p.bgGradientStart),
            (c) {
              _pushUndo();
              if (p.bgType == 'color') {
                p.bgColor = c.toARGB32();
              } else {
                p.bgGradientStart = c.toARGB32();
              }
            },
          ),
          TextButton.icon(
            icon: const Icon(Icons.color_lens_outlined),
            label: const Text('Custom hex…'),
            onPressed: () async {
              final v = await _pickHex(
                p.bgType == 'color' ? p.bgColor : p.bgGradientStart,
              );
              if (v != null && mounted) {
                _pushUndo();
                setState(() {
                  if (p.bgType == 'color') {
                    p.bgColor = v;
                  } else {
                    p.bgGradientStart = v;
                  }
                });
              }
            },
          ),
        ],
        if (p.bgType == 'gradient') ...[
          const Text(
            'Gradient end',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          _swatchRow(allColors, Color(p.bgGradientEnd), (c) {
            _pushUndo();
            p.bgGradientEnd = c.toARGB32();
          }),
        ],
        if (p.bgType == 'blurred')
          _slider(
            'Background blur',
            p.filter.blur,
            0,
            20,
            (v) => p.filter.blur = v,
            onChangeEnd: _pushUndo,
            divisions: 20,
          ),
        const SizedBox(height: 8),
        const Text(
          'Palette swatches are extracted locally from your photo. Nothing leaves the phone.',
          style: TextStyle(fontSize: 13),
        ),
      ],
    );
  }

  Widget _textTab({required bool activeFront}) {
    final layer = activeFront ? _project.frontText : _project.mainText;
    final label = activeFront ? 'Foreground text' : 'Main name text';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(
          controller: _mainTextCtrl,
          decoration: InputDecoration(
            hintText: activeFront
                ? 'Foreground / subtitle text (optional)'
                : 'Poster display name',
            helperText: 'This is the poster name only — it never changes the real contact.',
          ),
          onChanged: (v) => setState(() => layer.text = v),
          maxLines: 2,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: layer.fontFamily,
                decoration: const InputDecoration(labelText: 'Font'),
                items: [
                  for (final f in kFontFamilies)
                    DropdownMenuItem(value: f, child: Text(f)),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  _pushUndo();
                  setState(() => layer.fontFamily = v);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: layer.fontWeight,
                decoration: const InputDecoration(labelText: 'Weight'),
                items: const [400, 500, 600, 700, 800, 900]
                    .map((w) => DropdownMenuItem(value: w, child: Text('$w')))
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  _pushUndo();
                  setState(() => layer.fontWeight = v);
                },
              ),
            ),
          ],
        ),
        _slider(
          'Size',
          layer.sizeRatio,
          0.02,
          0.30,
          (v) => layer.sizeRatio = v,
          onChangeEnd: _pushUndo,
        ),
        _slider(
          'Letter spacing',
          layer.letterSpacing,
          -2,
          24,
          (v) => layer.letterSpacing = v,
          onChangeEnd: _pushUndo,
          divisions: 26,
        ),
        _slider(
          'Line height',
          layer.lineHeight,
          0.8,
          1.8,
          (v) => layer.lineHeight = v,
          onChangeEnd: _pushUndo,
          divisions: 20,
        ),
        _slider(
          'Rotation (°)',
          layer.rotationDeg,
          -90,
          90,
          (v) => layer.rotationDeg = v,
          onChangeEnd: _pushUndo,
          divisions: 90,
        ),
        const Text(
          'Case',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            ActionChip(
              label: const Text('UPPERCASE'),
              onPressed: () {
                _pushUndo();
                setState(() => layer.text = layer.text.toUpperCase());
                _mainTextCtrl.text = layer.text;
              },
            ),
            ActionChip(
              label: const Text('lowercase'),
              onPressed: () {
                _pushUndo();
                setState(() => layer.text = layer.text.toLowerCase());
                _mainTextCtrl.text = layer.text;
              },
            ),
            ActionChip(
              label: const Text('Title Case'),
              onPressed: () {
                _pushUndo();
                setState(
                  () => layer.text = layer.text
                      .split(' ')
                      .map(
                        (w) => w.isEmpty
                            ? w
                            : w[0].toUpperCase() + w.substring(1).toLowerCase(),
                      )
                      .join(' '),
                );
                _mainTextCtrl.text = layer.text;
              },
            ),
            ActionChip(
              label: const Text('As typed'),
              onPressed: () {
                _pushUndo();
                setState(() => layer.text = layer.text);
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          'Alignment',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'left', icon: Icon(Icons.format_align_left)),
            ButtonSegment(
              value: 'center',
              icon: Icon(Icons.format_align_center),
            ),
            ButtonSegment(value: 'right', icon: Icon(Icons.format_align_right)),
          ],
          selected: {layer.alignment},
          onSelectionChanged: (s) {
            _pushUndo();
            setState(() => layer.alignment = s.first);
          },
        ),
        const SizedBox(height: 12),
        const Text(
          'Drag the text on the preview to position it.',
          style: TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 12),
        const Text(
          'Fill',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'solid', label: Text('Solid')),
            ButtonSegment(value: 'gradient', label: Text('Gradient')),
          ],
          selected: {layer.fillType},
          onSelectionChanged: (s) {
            _pushUndo();
            setState(() => layer.fillType = s.first);
          },
        ),
        const SizedBox(height: 10),
        _swatchRow([..._palette, ..._swatches], Color(layer.color), (c) {
          _pushUndo();
          layer.color = c.toARGB32();
          if (layer.fillType == 'gradient') layer.gradientStart = c.toARGB32();
        }),
        if (layer.fillType == 'gradient') ...[
          const SizedBox(height: 8),
          _swatchRow(_swatches, Color(layer.gradientEnd), (c) {
            _pushUndo();
            layer.gradientEnd = c.toARGB32();
          }),
        ],
        TextButton.icon(
          icon: const Icon(Icons.color_lens_outlined),
          label: const Text('Custom hex…'),
          onPressed: () async {
            final v = await _pickHex(layer.color);
            if (v != null && mounted) {
              _pushUndo();
              setState(() => layer.color = v);
            }
          },
        ),
        _slider(
          'Opacity',
          layer.opacity,
          0,
          1,
          (v) => layer.opacity = v,
          onChangeEnd: _pushUndo,
          divisions: 20,
        ),
        _slider(
          'Outline width',
          layer.outlineWidth,
          0,
          6,
          (v) => layer.outlineWidth = v,
          onChangeEnd: _pushUndo,
          divisions: 12,
        ),
        _slider(
          'Shadow blur',
          layer.shadowBlur,
          0,
          30,
          (v) => layer.shadowBlur = v,
          onChangeEnd: _pushUndo,
          divisions: 30,
        ),
        _slider(
          'Shadow offset Y',
          layer.shadowOffsetY,
          -10,
          20,
          (v) => layer.shadowOffsetY = v,
          onChangeEnd: _pushUndo,
          divisions: 30,
        ),
        const SizedBox(height: 8),
        const Text(
          'Presets',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in _textPresets.entries)
              ActionChip(
                label: Text(preset.key),
                onPressed: () {
                  _pushUndo();
                  setState(() => preset.value(layer));
                },
              ),
          ],
        ),
        const SizedBox(height: 20),
        const Divider(),
        const SizedBox(height: 8),
        Text(
          'Foreground text (mixed depth)',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        const Text(
          'In Mixed depth mode this layer renders in front of the subject while the main name sits behind.',
          style: TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _frontTextCtrl,
          decoration: const InputDecoration(
            hintText: 'Foreground words (optional)',
          ),
          onChanged: (v) => setState(() => _project.frontText.text = v),
        ),
        _slider(
          'Foreground size',
          _project.frontText.sizeRatio,
          0.02,
          0.20,
          (v) => _project.frontText.sizeRatio = v,
          onChangeEnd: _pushUndo,
        ),
        _slider(
          'Foreground Y',
          _project.frontText.y,
          0.05,
          0.95,
          (v) => _project.frontText.y = v,
          onChangeEnd: _pushUndo,
          divisions: 90,
        ),
      ],
    );
  }

  static final Map<String, void Function(TextLayerData)> _textPresets = {
    'Editorial Cream': (l) {
      l.color = 0xFFF5EFE0;
      l.fontFamily = 'Editorial';
      l.fontWeight = 800;
      l.blendMode = 'normal';
    },
    'Midnight': (l) {
      l.color = 0xFF111114;
      l.fontFamily = 'System';
      l.fontWeight = 700;
      l.blendMode = 'normal';
    },
    'Chrome': (l) {
      l.fillType = 'gradient';
      l.gradientStart = 0xFFFFFFFF;
      l.gradientEnd = 0xFF8E8E89;
      l.blendMode = 'overlay';
    },
    'Monochrome': (l) {
      l.color = 0xFFFFFFFF;
      l.fontFamily = 'Mono';
      l.blendMode = 'difference';
    },
    'Sunset': (l) {
      l.fillType = 'gradient';
      l.gradientStart = 0xFFFFD60A;
      l.gradientEnd = 0xFFFF453A;
      l.blendMode = 'screen';
    },
    'Cinematic Blue': (l) {
      l.color = 0xFF64D2FF;
      l.blendMode = 'screen';
    },
    'Minimal White': (l) {
      l.color = 0xFFFFFFFF;
      l.fontWeight = 500;
      l.sizeRatio = 0.05;
      l.blendMode = 'normal';
    },
  };

  Widget _depthTab() {
    final p = _project;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Text depth',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'off', label: Text('In front')),
            ButtonSegment(value: 'behind', label: Text('Behind subject')),
            ButtonSegment(value: 'mixed', label: Text('Mixed')),
          ],
          selected: {p.depthMode},
          onSelectionChanged: (s) {
            _pushUndo();
            setState(() => p.depthMode = s.first);
            _checkOcclusion();
          },
        ),
        const SizedBox(height: 8),
        const Text(
          'Behind subject needs a mask: run segmentation in Photo, or paint one manually below. '
          'Depth off always works without AI.',
          style: TextStyle(fontSize: 13),
        ),
        if (_occlusionWarning > 0.6 && p.depthMode != 'off')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Subject covers ~${(_occlusionWarning * 100).round()}% of the name. '
              'You can move the name; Halo never silently alters your design.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
          ),
        const SizedBox(height: 16),
        const Text(
          'Manual mask',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(
              value: 'select',
              label: Text('Paint subject'),
              icon: Icon(Icons.brush),
            ),
            ButtonSegment(value: 'erase', label: Text('Erase')),
            ButtonSegment(value: 'restore', label: Text('Restore')),
          ],
          selected: {_brushMode},
          onSelectionChanged: (s) => setState(() => _brushMode = s.first),
        ),
        _slider(
          'Brush size',
          _brushSize,
          0.01,
          0.30,
          (v) => _brushSize = v,
          divisions: 29,
        ),
        const Text(
          'Drag on the preview to paint the mask. “Paint subject” builds a mask from scratch; '
          'Erase/Restore refine the AI mask.',
          style: TextStyle(fontSize: 13),
        ),
        SwitchListTile(
          title: const Text('Show mask only'),
          value: _showMaskOnly,
          onChanged: (v) => setState(() => _showMaskOnly = v),
        ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.undo),
                label: const Text('Undo stroke'),
                onPressed: _project.maskStrokes.isEmpty
                    ? null
                    : () async {
                        _pushUndo();
                        setState(() => _project.maskStrokes.removeLast());
                        await _reflattenMask();
                      },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.clear_all),
                label: const Text('Clear mask'),
                onPressed: () async {
                  _pushUndo();
                  setState(() {
                    _project.maskStrokes = [];
                    _project.maskPath = null;
                    _rawMask = null;
                  });
                  await _reflattenMask();
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _blendTab() {
    final layer = _project.mainText;
    final front = _project.frontText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Real compositing blend modes against the photo backdrop (spec §4.4). '
          'Try Multiply/Overlay on bright photos, Screen/Difference for bold looks. '
          'Opacity is separate from blending.',
          style: TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 12),
        const Text(
          'Main text blend',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in kBlendLabels.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: layer.blendMode == entry.key,
                onSelected: (_) {
                  _pushUndo();
                  setState(() => layer.blendMode = entry.key);
                },
              ),
          ],
        ),
        _slider(
          'Text opacity',
          layer.opacity,
          0,
          1,
          (v) => layer.opacity = v,
          onChangeEnd: _pushUndo,
          divisions: 20,
        ),
        const SizedBox(height: 12),
        const Text(
          'Foreground text blend',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in kBlendLabels.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: front.blendMode == entry.key,
                onSelected: (_) {
                  _pushUndo();
                  setState(() => front.blendMode = entry.key);
                },
              ),
          ],
        ),
        _slider(
          'Foreground opacity',
          front.opacity,
          0,
          1,
          (v) => front.opacity = v,
          onChangeEnd: _pushUndo,
          divisions: 20,
        ),
      ],
    );
  }

  Widget _filtersTab() {
    final f = _project.filter;
    void preset(String name, PosterFilterData Function() make) {
      _pushUndo();
      setState(() => _project.filter = make()..preset = name);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              label: const Text('Original'),
              onPressed: () => preset('original', () => PosterFilterData()),
            ),
            ActionChip(
              label: const Text('Cinematic'),
              onPressed: () => preset(
                'cinematic',
                () => PosterFilterData(
                  contrast: 1.15,
                  saturation: 0.85,
                  temperature: -0.25,
                  vignette: 0.35,
                ),
              ),
            ),
            ActionChip(
              label: const Text('Monochrome'),
              onPressed: () => preset(
                'monochrome',
                () => PosterFilterData(saturation: 0, contrast: 1.1),
              ),
            ),
            ActionChip(
              label: const Text('Warm'),
              onPressed: () => preset(
                'warm',
                () => PosterFilterData(temperature: 0.6, saturation: 1.15),
              ),
            ),
            ActionChip(
              label: const Text('Cool'),
              onPressed: () => preset(
                'cool',
                () => PosterFilterData(temperature: -0.6, saturation: 1.05),
              ),
            ),
            ActionChip(
              label: const Text('Portrait'),
              onPressed: () => preset(
                'portrait',
                () => PosterFilterData(
                  brightness: 0.06,
                  saturation: 1.05,
                  vignette: 0.25,
                ),
              ),
            ),
            ActionChip(
              label: const Text('Duotone-ish'),
              onPressed: () => preset(
                'duotone',
                () => PosterFilterData(
                  saturation: 0.25,
                  contrast: 1.25,
                  temperature: 0.3,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _slider(
          'Brightness',
          f.brightness,
          -0.5,
          0.5,
          (v) => f.brightness = v,
          onChangeEnd: _pushUndo,
        ),
        _slider(
          'Contrast',
          f.contrast,
          0.5,
          1.5,
          (v) => f.contrast = v,
          onChangeEnd: _pushUndo,
        ),
        _slider(
          'Saturation',
          f.saturation,
          0,
          2,
          (v) => f.saturation = v,
          onChangeEnd: _pushUndo,
        ),
        _slider(
          'Temperature',
          f.temperature,
          -1,
          1,
          (v) => f.temperature = v,
          onChangeEnd: _pushUndo,
          divisions: 40,
        ),
        _slider(
          'Vignette',
          f.vignette,
          0,
          1,
          (v) => f.vignette = v,
          onChangeEnd: _pushUndo,
          divisions: 20,
        ),
        _slider(
          'Film grain',
          f.grain,
          0,
          1,
          (v) => f.grain = v,
          onChangeEnd: _pushUndo,
          divisions: 20,
        ),
        const Text(
          'Filters apply to the photo. Blur is in the Background tab (blurred background mode).',
          style: TextStyle(fontSize: 13),
        ),
      ],
    );
  }

  Widget _layoutTab() {
    final p = _project;
    void layoutPreset(String name, void Function() apply) {
      _pushUndo();
      setState(apply);
      _syncTextControllers();
      _checkOcclusion();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Layout: $name')));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Layout presets',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              label: const Text('Stacked portrait'),
              onPressed: () => layoutPreset('Stacked portrait', () {
                final words = p.name.trim().split(RegExp(r'\s+'));
                p.mainText = TextLayerData(
                  text: words.length > 1 ? words.first : '',
                  y: .132,
                  sizeRatio: .048,
                  color: 0xffd60075,
                  fontWeight: 900,
                  shadowBlur: 0,
                  shadowColor: 0,
                );
                p.frontText = TextLayerData(
                  text: words.length > 1 ? words.skip(1).join(' ') : p.name,
                  y: .211,
                  sizeRatio: .075,
                  color: 0xffd60075,
                  fontWeight: 900,
                  shadowBlur: 0,
                  shadowColor: 0,
                );
                p.depthMode = 'mixed';
              }),
            ),
            ActionChip(
              label: const Text('Oversized behind head'),
              onPressed: () => layoutPreset('Oversized behind head', () {
                p.mainText.sizeRatio = 0.20;
                p.mainText.x = 0.5;
                p.mainText.y = 0.36;
                p.depthMode = 'behind';
              }),
            ),
            ActionChip(
              label: const Text('Centered editorial'),
              onPressed: () => layoutPreset('Centered editorial', () {
                p.mainText.sizeRatio = 0.12;
                p.mainText.x = 0.5;
                p.mainText.y = 0.5;
                p.mainText.alignment = 'center';
                p.depthMode = 'off';
              }),
            ),
            ActionChip(
              label: const Text('Lower-third'),
              onPressed: () => layoutPreset('Lower-third', () {
                p.mainText.sizeRatio = 0.10;
                p.mainText.x = 0.5;
                p.mainText.y = 0.80;
                p.depthMode = 'off';
              }),
            ),
            ActionChip(
              label: const Text('Vertical name'),
              onPressed: () => layoutPreset('Vertical name', () {
                p.mainText.rotationDeg = -90;
                p.mainText.x = 0.16;
                p.mainText.y = 0.5;
                p.mainText.sizeRatio = 0.09;
              }),
            ),
            ActionChip(
              label: const Text('Split typography'),
              onPressed: () => layoutPreset('Split typography', () {
                p.mainText.sizeRatio = 0.16;
                p.mainText.y = 0.30;
                p.depthMode = 'mixed';
                p.frontText.text = p.frontText.text.isEmpty
                    ? p.name
                    : p.frontText.text;
                p.frontText.sizeRatio = 0.06;
                p.frontText.y = 0.78;
              }),
            ),
            ActionChip(
              label: const Text('Minimal small name'),
              onPressed: () => layoutPreset('Minimal small name', () {
                p.mainText.sizeRatio = 0.045;
                p.mainText.x = 0.5;
                p.mainText.y = 0.42;
                p.mainText.fontWeight = 500;
                p.depthMode = 'off';
              }),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const Text(
          'Canvas ratio (full-screen call)',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        SegmentedButton<double>(
          segments: const [
            ButtonSegment(value: 9 / 19.5, label: Text('Tall 19.5:9')),
            ButtonSegment(value: 9 / 16, label: Text('16:9')),
            ButtonSegment(value: 4 / 5, label: Text('4:5')),
            ButtonSegment(value: 1.0, label: Text('Square')),
          ],
          selected: {p.aspectRatio},
          onSelectionChanged: (s) {
            _pushUndo();
            setState(() => p.aspectRatio = s.first);
          },
        ),
        const SizedBox(height: 12),
        const Text(
          'Export renders at 1080px wide for the chosen ratio. '
          'The native call screen loads this cached file instantly — no live rendering or AI during calls.',
          style: TextStyle(fontSize: 13),
        ),
      ],
    );
  }
}

class _MockButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _MockButton(this.icon, this.color);
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      child: Icon(
        icon,
        color: color.computeLuminance() > .55 ? Colors.black : Colors.white,
        size: 22,
      ),
    );
  }
}

class _CircleGuidePainter extends CustomPainter {
  @override
  void paint(ui.Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = Offset(size.width / 2, size.height * .44);
    final radius = size.width * .46;
    final circle = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    final overlay = Path()
      ..addRect(rect)
      ..addPath(circle, Offset.zero)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      overlay,
      Paint()..color = Colors.black.withValues(alpha: .45),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withValues(alpha: .85),
    );
  }

  @override
  bool shouldRepaint(_CircleGuidePainter old) => false;
}

class _LiveStrokePainter extends CustomPainter {
  final MaskStroke stroke;
  final Size size;
  const _LiveStrokePainter(this.stroke, this.size);
  @override
  void paint(ui.Canvas canvas, Size size) {
    final paint = Paint()
      ..color = (stroke.mode == 'erase' ? Colors.white : Colors.black)
          .withValues(alpha: 0.55)
      ..strokeWidth = stroke.width * size.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (var i = 1; i < stroke.points.length; i++) {
      canvas.drawLine(
        Offset(
          stroke.points[i - 1].dx * size.width,
          stroke.points[i - 1].dy * size.height,
        ),
        Offset(
          stroke.points[i].dx * size.width,
          stroke.points[i].dy * size.height,
        ),
        paint,
      );
    }
    for (final p in stroke.points) {
      canvas.drawCircle(
        Offset(p.dx * size.width, p.dy * size.height),
        stroke.width * size.width / 2,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_LiveStrokePainter old) => old.stroke != stroke;
}

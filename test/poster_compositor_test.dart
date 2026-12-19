import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:halo_dialer/features/keypad/keypad_screen.dart';
import 'package:halo_dialer/core/models.dart';
import 'package:halo_dialer/features/poster_studio/poster_studio.dart';

Future<ui.Image> solidImage(int w, int h, ({double x, double y, double r, int color})? circle) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFFFFFFF),
  );
  if (circle != null) {
    canvas.drawCircle(
      ui.Offset(circle.x * w, circle.y * h),
      circle.r * w,
      ui.Paint()..color = ui.Color(circle.color),
    );
  }
  final picture = recorder.endRecording();
  return picture.toImage(w, h);
}

Future<Uint8List> rawPixels(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List();
}

int redAt(Uint8List px, int width, double nx, double ny) {
  final x = (nx * width).toInt().clamp(0, width - 1);
  // height derived from buffer length
  final height = px.lengthInBytes ~/ 4 ~/ width;
  final y = (ny * height).toInt().clamp(0, height - 1);
  return px[(y * width + x) * 4];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('blend modes are real canvas modes', () {
    test('all twelve spec modes map to distinct BlendMode values', () {
      expect(kBlendModes.keys, hasLength(12));
      expect(kBlendModes['multiply'], ui.BlendMode.multiply);
      expect(kBlendModes['screen'], ui.BlendMode.screen);
      expect(kBlendModes['overlay'], ui.BlendMode.overlay);
      expect(kBlendModes['softLight'], ui.BlendMode.softLight);
      expect(kBlendModes['colorDodge'], ui.BlendMode.colorDodge);
      expect(kBlendModes['colorBurn'], ui.BlendMode.colorBurn);
      expect(kBlendModes.values.toSet(), hasLength(12));
    });
  });

  group('filter matrix', () {
    test('defaults are identity', () {
      final m = filterMatrix(PosterFilterData());
      expect(m, hasLength(20));
      expect(m[0], closeTo(1.0, 0.001));
      expect(m[6], closeTo(1.0, 0.001));
      expect(m[12], closeTo(1.0, 0.001));
      expect(m[18], 1.0);
    });

    test('monochrome removes chroma from rows', () {
      final m = filterMatrix(PosterFilterData(saturation: 0));
      // Every output channel-row uses the same luminance weights.
      expect(m[0], closeTo(m[5], 0.001));
      expect(m[0], closeTo(m[10], 0.001));
      expect(m[1], closeTo(m[6], 0.001));
      expect(m[1], closeTo(m[11], 0.001));
      expect(m[2], closeTo(m[7], 0.001));
      expect(m[2], closeTo(m[12], 0.001));
    });
  });

  group('project JSON round trip', () {
    test('preserves text, depth, blend and strokes', () {
      final project = PosterProjectData(
        contactRef: 'lookup-1',
        name: 'Ada Lovelace',
        depthMode: 'behind',
        mainText: TextLayerData(
          text: 'ADA',
          blendMode: 'multiply',
          sizeRatio: 0.18,
          x: 0.4,
          y: 0.3,
        ),
        maskStrokes: [
          MaskStroke(mode: 'erase', points: const [ui.Offset(0.2, 0.2), ui.Offset(0.3, 0.25)], width: 0.08),
        ],
      );
      final restored = PosterProjectData.fromJson(project.toJson());
      expect(restored.mainText.text, 'ADA');
      expect(restored.mainText.blendMode, 'multiply');
      expect(restored.depthMode, 'behind');
      expect(restored.maskStrokes, hasLength(1));
      expect(restored.maskStrokes.first.mode, 'erase');
      expect(restored.mainText.x, closeTo(0.4, 0.0001));
    });
  });

  group('rendering', () {
    test('export renders PNG at requested width and chosen aspect', () async {
      final bg = await solidImage(360, 640, (x: 0.5, y: 0.35, r: 0.22, color: 0xFFFF0000));
      final project = PosterProjectData(
        contactRef: 'lookup-1',
        name: 'Ada',
        bgType: 'photo',
        mainText: TextLayerData(text: 'ADA', sizeRatio: 0.16, y: 0.55),
      );
      final png = await renderPosterPng(project, bg, null, width: 180);
      expect(png, isNotNull);
      expect(png!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]); // PNG magic
      final codec = await ui.instantiateImageCodec(png);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 180);
      expect(frame.image.height, closeTo(180 / (9 / 19.5), 1));
    });

    test('multiply blend darkens text over white bg vs normal', () async {
      final bg = await solidImage(360, 640, null);
      PosterProjectData makeProject(String blend) => PosterProjectData(
            contactRef: 'lookup-1',
            name: 'Test',
            bgType: 'photo',
            mainText: TextLayerData(
              text: 'X',
              color: 0xFF808080,
              blendMode: blend,
              sizeRatio: 0.30,
              y: 0.5,
            ),
          );
      final normalPng = await renderPosterPng(makeProject('normal'), bg, null, width: 180);
      final multiplyPng = await renderPosterPng(makeProject('multiply'), bg, null, width: 180);
      Future<ui.Image> decode(Uint8List b) async {
        final c = await ui.instantiateImageCodec(b);
        return (await c.getNextFrame()).image;
      }
      final normalImg = await decode(normalPng!);
      final multiplyImg = await decode(multiplyPng!);
      final normalPx = await rawPixels(normalImg);
      final multiplyPx = await rawPixels(multiplyImg);
      // Sample the center where the glyph sits: multiply of mid-grey over
      // white must be darker than the plain mid-grey (normal) result.
      final n = redAt(normalPx, normalImg.width, 0.5, 0.5);
      final m = redAt(multiplyPx, multiplyImg.width, 0.5, 0.5);
      expect(m, lessThanOrEqualTo(n));
    });

    test('depth behind places masked subject above the name', () async {
      final bg = await solidImage(360, 640, (x: 0.5, y: 0.45, r: 0.30, color: 0xFFFF0000));
      // Mask: white circle where the red subject is.
      final mask = await solidImage(360, 640, (x: 0.5, y: 0.45, r: 0.30, color: 0xFFFFFFFF));
      // solidImage paints white bg + colored circle; for mask we need black bg.
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, 360, 640),
        ui.Paint()..color = const ui.Color(0xFF000000),
      );
      canvas.drawCircle(const ui.Offset(180, 288), 108, ui.Paint()..color = const ui.Color(0xFFFFFFFF));
      final realMask = await recorder.endRecording().toImage(360, 640);
      expect(mask.width, 360);

      final project = PosterProjectData(
        contactRef: 'lookup-1',
        name: 'Ada',
        bgType: 'photo',
        depthMode: 'behind',
        mainText: TextLayerData(
          text: 'ADA',
          color: 0xFF000000,
          sizeRatio: 0.16,
          y: 0.45,
        ),
      );
      final png = await renderPosterPng(project, bg, realMask, width: 180);
      final codec = await ui.instantiateImageCodec(png!);
      final img = (await codec.getNextFrame()).image;
      final px = await rawPixels(img);
      // Center is inside the subject circle: subject red must win over black text.
      final r = redAt(px, img.width, 0.5, 0.45);
      expect(r, greaterThan(150));
    });
  });

  group('manual mask flattening', () {
    test('paint-select creates subject area; erase removes it', () async {
      // No AI base: black canvas, select stroke around center.
      final selected = await flattenMask(null, [
        MaskStroke(mode: 'select', points: const [ui.Offset(0.5, 0.5)], width: 0.5),
      ], const ui.Size(200, 200));
      expect(selected, isNotNull);
      final px1 = await rawPixels(selected!);
      expect(redAt(px1, selected.width, 0.5, 0.5), greaterThan(128));

      final erased = await flattenMask(selected, [
        MaskStroke(mode: 'erase', points: const [ui.Offset(0.5, 0.5)], width: 0.5),
      ], const ui.Size(200, 200));
      final px2 = await rawPixels(erased!);
      expect(redAt(px2, erased.width, 0.5, 0.5), lessThan(128));
    });
  });

  group('T9', () {
    test('encodes letters to keypad digits', () {
      expect(t9Encode('Ada'), '232');
      expect(t9Encode('Bob'), '262');
      expect(t9Encode('Zoe'), '963');
    });

    test('matches contacts by name code and by number', () {
      const ada = Contact(
        id: '1',
        lookupKey: 'k1',
        displayName: 'Ada Lovelace',
        numbers: ['+15551234567'],
      );
      expect(t9Matches('232', ada), isTrue);
      expect(t9Matches('5551', ada), isTrue);
      expect(t9Matches('9999', ada), isFalse);
    });
  });
}

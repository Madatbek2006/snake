// Общее для картинок магазина (баннер, скриншоты, кадры роликов): шрифты
// игры, загрузка 3D-кадров, снятых видеокартой (integration_test/
// store_frames_test.dart → build/store/frames/), и сохранение PNG.
//
// Это не проверки: файлы рядом зовутся из tools/store/build_store.py через
// `flutter test`, потому что так виджеты игры рисуются без окна и телефона.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Rubik — шрифт интерфейса игры; Material Icons — значки кнопок и счёта.
/// Без них flutter test рисует текст и значки квадратами.
Future<void> loadFonts(WidgetTester t) async {
  await t.runAsync(() async {
    Future<void> font(String family, String path) async {
      final bytes = File(path).readAsBytesSync();
      await (FontLoader(family)
            ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer))))
          .load();
    }

    await font('Rubik', 'assets/fonts/Rubik.ttf');
    final root = Platform.environment['FLUTTER_ROOT'] ??
        File(Platform.resolvedExecutable)
            .parent.parent.parent.parent.parent.path;
    await font('MaterialIcons',
        '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  });
}

/// Картинка с диска (кадр игры, рендер острова).
Future<ui.Image> loadImage(WidgetTester t, String path) async {
  return (await t.runAsync(() async {
    final codec =
        await ui.instantiateImageCodec(File(path).readAsBytesSync());
    return (await codec.getNextFrame()).image;
  }))!;
}

/// Снимок виджета под [key] в [pixelRatio] раз крупнее его логического размера.
Future<ui.Image> snap(WidgetTester t, GlobalKey key, double pixelRatio) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await t.runAsync(() => boundary.toImage(pixelRatio: pixelRatio)))!;
}

Future<void> savePng(WidgetTester t, ui.Image image, String path) async {
  final bytes = (await t.runAsync(
      () => image.toByteData(format: ui.ImageByteFormat.png)))!;
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes.buffer.asUint8List());
  // ignore: avoid_print
  print('WROTE $path');
}

/// Нарисовать [child] размером [size] (логических точек) и сохранить в
/// [path] в [pixelRatio] раз крупнее. [mediaSize] — экран, под который
/// подстраиваются виджеты игры (`context.ui`); по умолчанию — сам [size].
Future<void> render(WidgetTester t, Size size, Widget child, String path,
    {double pixelRatio = 1, Size? mediaSize}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  final key = GlobalKey();
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(MediaQuery(
    data: MediaQueryData(size: mediaSize ?? size),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
        key: key,
        child: SizedBox.fromSize(size: size, child: child),
      ),
    ),
  ));
  await t.pump();
  await savePng(t, await snap(t, key, pixelRatio), path);
  // Снять дерево: у неба меню свои таймеры (часы, погода), и живые на конце
  // проверки они её роняют.
  await t.pumpWidget(const SizedBox());
}

/// Кадр игры на всю площадь (обрезка по центру, если пропорции другие).
class Frame extends StatelessWidget {
  const Frame(this.image, {super.key, this.alignment = Alignment.center});
  final ui.Image image;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => RawImage(
        image: image,
        fit: BoxFit.cover,
        alignment: alignment,
        filterQuality: FilterQuality.high,
      );
}

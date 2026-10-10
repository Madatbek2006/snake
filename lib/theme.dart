import 'dart:ui' show Color, FontVariation, FontWeight;

import 'package:flutter/painting.dart' show TextStyle, Shadow, Offset;

/// ============================================================================
/// ТЕМА — палитра интерфейса из карты классики
/// ============================================================================
/// Классика — мультяшный парящий остров днём (tools/blender/
/// build_classic_island.py): небо, сочная трава, песчаная поляна, дерево,
/// лиловый камень. Интерфейс говорит тем же языком, что и карта, — как
/// меню Clash Royale с их полем боя.

// ── Небо ────────────────────────────────────────────────────────────────────
const Color kSkyTop = Color(0xFF2F8FF0);
const Color kSkyMid = Color(0xFF6CC0FF);
const Color kSkyLow = Color(0xFFCDEBFF);

// ── Земля острова ───────────────────────────────────────────────────────────
const Color kGrass = Color(0xFF55A836);
const Color kGrassLight = Color(0xFF8DD255);
const Color kSand = Color(0xFFEBCF95);
const Color kWood = Color(0xFF9A623D);
const Color kWoodDark = Color(0xFF5E3A1E);
const Color kStone = Color(0xFFB3B4D6);

// ── Панели (пергамент в деревянной рамке) ───────────────────────────────────
const Color kCream = Color(0xFFFFF7E6);
const Color kCreamDark = Color(0xFFF1E2C2);
const Color kPanelEdge = Color(0xFFB07A45);
const Color kInk = Color(0xFF4A3220); // текст на кремовом
const Color kInkMuted = Color(0xFF8A6E52);

/// Обводка надписей и кнопок — тёмная, тёплая (не чёрная: мультяшно).
const Color kOutline = Color(0xFF2B1A0E);

/// Акцент классики — бирюзовые кристаллы карты.
const Color kAccent = Color(0xFF37E0C8);

/// Фон экрана до того, как нарисовалось небо.
const Color kBg = kSkyMid;

/// Шрифт интерфейса: Rubik — переменный по жирности. Flutter не переводит
/// [FontWeight] в ось `wght` переменного шрифта сам, поэтому ось задаётся
/// явно, а [FontWeight] — для метрик и запасного шрифта.
TextStyle rubik(double size,
    {double weight = 900, Color color = const Color(0xFFFFFFFF),
    double? height, double letterSpacing = 0}) {
  return TextStyle(
    fontFamily: 'Rubik',
    fontSize: size,
    fontWeight: FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)],
    fontVariations: [FontVariation('wght', weight)],
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );
}

/// Надпись «как в игре»: белая заливка, толстая тёмная обводка и тень вниз.
///
/// Обводка — кольцом теней без размытия, а не вторым текстом поверх: так
/// надпись остаётся ОДНИМ виджетом (поиск по тексту в проверках и экранный
/// диктор видят её один раз).
TextStyle gameText(double size,
    {Color color = const Color(0xFFFFFFFF),
    Color outline = kOutline,
    double weight = 900,
    double letterSpacing = 0.5}) {
  final w = (size / 11).clamp(1.2, 3.2);
  return rubik(size,
          weight: weight, color: color, letterSpacing: letterSpacing)
      .copyWith(shadows: [
    for (final d in const [
      Offset(1, 0), Offset(-1, 0), Offset(0, 1), Offset(0, -1),
      Offset(0.7, 0.7), Offset(-0.7, 0.7), Offset(0.7, -0.7), Offset(-0.7, -0.7),
    ])
      Shadow(color: outline, offset: d * w),
    Shadow(color: outline, offset: Offset(0, w * 2.2)),
  ]);
}

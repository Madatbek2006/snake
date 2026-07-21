import 'dart:ui' show Color;

/// ============================================================================
/// SNAKE SKIN — расцветка змейки (выбирается в настройках)
/// ============================================================================
/// Тело чередует два тона ([bodyLight]/[bodyDark]) — «кольчатый» вид; [head] —
/// цвет черепа. Глаза/язык остаются контрастными для читаемости.
class SnakeSkin {
  final String name;
  final Color bodyLight;
  final Color bodyDark;
  final Color head;
  const SnakeSkin({
    required this.name,
    required this.bodyLight,
    required this.bodyDark,
    required this.head,
  });
}

/// Готовые расцветки змейки (первая — по умолчанию).
const List<SnakeSkin> kSnakeSkins = [
  SnakeSkin(
      name: 'Изумруд',
      bodyLight: Color(0xFF5BC46B),
      bodyDark: Color(0xFF3C9A55),
      head: Color(0xFF317A44)),
  SnakeSkin(
      name: 'Лазурь',
      bodyLight: Color(0xFF4FB4E6),
      bodyDark: Color(0xFF2E82BE),
      head: Color(0xFF255F86)),
  SnakeSkin(
      name: 'Закат',
      bodyLight: Color(0xFFF3924E),
      bodyDark: Color(0xFFCB5A2E),
      head: Color(0xFF9E4522)),
  SnakeSkin(
      name: 'Аметист',
      bodyLight: Color(0xFFAE79EC),
      bodyDark: Color(0xFF7C4FC0),
      head: Color(0xFF5E3A94)),
  SnakeSkin(
      name: 'Золото',
      bodyLight: Color(0xFFF2D24E),
      bodyDark: Color(0xFFCBA12E),
      head: Color(0xFF9C7A1C)),
  SnakeSkin(
      name: 'Малина',
      bodyLight: Color(0xFFEE5D86),
      bodyDark: Color(0xFFC13760),
      head: Color(0xFF922748)),
  SnakeSkin(
      name: 'Уголь',
      bodyLight: Color(0xFF9AA3AC),
      bodyDark: Color(0xFF5C6670),
      head: Color(0xFF3D454E)),
  SnakeSkin(
      name: 'Неон',
      bodyLight: Color(0xFF7CF77C),
      bodyDark: Color(0xFF2FB85E),
      head: Color(0xFF1E7F46)),
];

import 'dart:ui' show Color;

/// ============================================================================
/// УРОВНИ — режим «Уровни»: форма поля, ландшафт, препятствия, еда и цель
/// ============================================================================
///
/// Уровень описывает всё, чем он отличается от классики:
///   • РАЗМЕР сетки ([gridW]×[gridH]) — карты бывают большими и вытянутыми;
///   • ФОРМА поля ([rooms]) — объединение прямоугольников: Г-образные поля,
///     кресты, длинные каньоны, камеры с коридорами. Вне формы — обрыв
///     (смерть), стены строятся движком по контуру автоматически;
///   • точка появления змейки ([spawnX], [spawnZ] — голова, хвост на +Z);
///   • препятствия разных размеров ([LevelObstacle]);
///   • тип еды и цель по очкам.

/// Тип еды на уровне (влияет только на внешний вид).
enum LevelFood { apple, berry, mushroom }

/// Окружение ЗА пределами поля (только визуал): бесшовная «равнина» чуть ниже
/// арены + тематический декор, чтобы вокруг не было пустоты (кроме неба).
enum LevelSurround { water, lava, rocks, forest, ice }

/// Что стоит в клетках препятствия.
enum ObstacleKind { rock, tree, arch }

/// Препятствие со следом [w]×[d] клеток от якорной клетки ([x], [z]) —
/// якорь в меньшем углу. У камней/деревьев смертельны ВСЕ клетки следа.
/// У арки ([ObstacleKind.arch]) смертельны только ОПОРЫ — крайние клетки
/// пролёта; под перекладиной (средние клетки) можно проползать.
class LevelObstacle {
  final int x, z; // якорная клетка
  final int w, d; // след в клетках
  final ObstacleKind kind;

  const LevelObstacle.rock(this.x, this.z, {this.w = 1, this.d = 1})
      : kind = ObstacleKind.rock;

  const LevelObstacle.tree(this.x, this.z, {this.w = 1, this.d = 1})
      : kind = ObstacleKind.tree;

  /// Арка: пролёт ≥ 3 клеток вдоль ОДНОЙ оси (w≥3, d=1 либо w=1, d≥3).
  const LevelObstacle.arch(this.x, this.z, {this.w = 3, this.d = 1})
      : kind = ObstacleKind.arch;
}

class SnakeLevel {
  final int index; // позиция в [kLevels] (для прогресса/«Дальше»)
  final String name;
  final String description;
  final int targetScore;

  /// Размер сетки уровня.
  final int gridW, gridH;

  /// Форма поля: объединение прямоугольников (x, z, w, h) в клетках.
  /// Пустой список — всё поле [gridW]×[gridH].
  final List<(int, int, int, int)> rooms;

  /// Появление змейки: голова в (spawnX, spawnZ), тело хвостом на +Z,
  /// стартовый курс — на −Z.
  final int spawnX, spawnZ;

  /// Препятствия уровня (камни/деревья/арки разных размеров).
  final List<LevelObstacle> obstacles;
  final LevelFood food;

  /// Окружение за полем: тип и цвет «равнины» (лава светится сама).
  final LevelSurround surround;
  final Color surroundColor;

  // Палитра ландшафта.
  final Color floorA; // тёмная клетка пола
  final Color floorB; // светлая клетка пола
  final Color wall; // бортик арены
  final Color accent; // светящиеся угловые столбики
  final Color bgTop; // небо: верх градиента
  final Color bgBottom; // небо: низ градиента
  final Color fog; // цвет тумана вдали
  final Color rock; // базовый цвет камней
  final Color trunk; // ствол дерева
  final Color foliage; // крона дерева

  const SnakeLevel({
    required this.index,
    required this.name,
    required this.description,
    required this.targetScore,
    this.gridW = 15,
    this.gridH = 15,
    this.rooms = const [],
    required this.spawnX,
    required this.spawnZ,
    required this.obstacles,
    this.food = LevelFood.apple,
    this.surround = LevelSurround.water,
    this.surroundColor = const Color(0xFF0F2E36),
    required this.floorA,
    required this.floorB,
    required this.wall,
    this.accent = const Color(0xFF37E0C8),
    required this.bgTop,
    required this.bgBottom,
    required this.fog,
    this.rock = const Color(0xFF6E7680),
    this.trunk = const Color(0xFF6B4A2A),
    this.foliage = const Color(0xFF2F7A3C),
  });
}

/// Все уровни по порядку (прогресс — индекс первого непройденного).
const List<SnakeLevel> kLevels = [
  SnakeLevel(
    index: 0,
    name: 'Поляна',
    description: 'Просторный восьмиугольный луг с деревьями-великанами.',
    targetScore: 8,
    gridW: 19,
    gridH: 19,
    // «Восьмиугольник»: крест из двух широких полос (углы 4×4 срезаны).
    rooms: [(4, 0, 11, 19), (0, 4, 19, 11)],
    spawnX: 9,
    spawnZ: 9,
    obstacles: [
      LevelObstacle.tree(5, 2),
      LevelObstacle.tree(13, 16),
      LevelObstacle.tree(2, 5),
      LevelObstacle.tree(16, 13),
    ],
    food: LevelFood.apple,
    surround: LevelSurround.water,
    surroundColor: Color(0xFF2E6E9E), // озеро вокруг луга
    floorA: Color(0xFF2C5E33),
    floorB: Color(0xFF377342),
    wall: Color(0xFF4E8C55),
    accent: Color(0xFFB6FF6A),
    bgTop: Color(0xFF2B5F8A),
    bgBottom: Color(0xFF7FB6D9),
    fog: Color(0xFF5E8FB0),
  ),
  SnakeLevel(
    index: 1,
    name: 'Лес',
    description: 'Г-образная просека: сосны, исполины и каменная арка.',
    targetScore: 12,
    gridW: 20,
    gridH: 20,
    // Г-форма: высокая левая колонна + нижнее правое крыло.
    rooms: [(0, 0, 12, 20), (12, 8, 8, 12)],
    spawnX: 6,
    spawnZ: 10,
    obstacles: [
      LevelObstacle.tree(2, 4, w: 2, d: 2), // исполин
      LevelObstacle.tree(15, 14, w: 2, d: 2), // исполин
      LevelObstacle.tree(9, 16, w: 2, d: 2), // исполин
      LevelObstacle.tree(3, 10),
      LevelObstacle.tree(9, 2),
      LevelObstacle.tree(10, 7),
      LevelObstacle.tree(14, 10),
      LevelObstacle.tree(17, 17),
      LevelObstacle.tree(4, 16),
      LevelObstacle.tree(12, 12),
      LevelObstacle.arch(8, 4, w: 3), // опоры (8,4) и (10,4)
    ],
    food: LevelFood.mushroom,
    surround: LevelSurround.forest,
    surroundColor: Color(0xFF152A19), // тёмная чаща вокруг просеки
    floorA: Color(0xFF1D3B22),
    floorB: Color(0xFF25482B),
    wall: Color(0xFF2F5A38),
    accent: Color(0xFF7CF77C),
    bgTop: Color(0xFF16324A),
    bgBottom: Color(0xFF2E5D50),
    fog: Color(0xFF1B3A2A),
    trunk: Color(0xFF5C3F24),
    foliage: Color(0xFF256B33),
  ),
  SnakeLevel(
    index: 2,
    name: 'Каньон',
    description: 'Длинное ущелье 24×12: мегавалуны, плиты и две арки.',
    targetScore: 14,
    gridW: 24,
    gridH: 12,
    spawnX: 12,
    spawnZ: 6,
    obstacles: [
      LevelObstacle.rock(3, 2, w: 2, d: 2), // мегавалун
      LevelObstacle.rock(19, 7, w: 2, d: 2), // мегавалун
      LevelObstacle.rock(8, 8, w: 2, d: 2), // мегавалун
      LevelObstacle.rock(6, 3, w: 2), // плита 2×1
      LevelObstacle.rock(16, 2, w: 2), // плита 2×1
      LevelObstacle.rock(21, 4, d: 2), // глыба 1×2
      LevelObstacle.rock(1, 8, d: 2), // глыба 1×2
      LevelObstacle.arch(14, 9, w: 3), // опоры (14,9) и (16,9)
      LevelObstacle.arch(4, 6, w: 1, d: 3), // опоры (4,6) и (4,8)
      LevelObstacle.rock(10, 2),
      LevelObstacle.rock(18, 10),
      LevelObstacle.rock(22, 9),
      LevelObstacle.rock(2, 5),
    ],
    food: LevelFood.berry,
    surround: LevelSurround.rocks,
    surroundColor: Color(0xFF56422C), // пустыня со столовыми горами
    floorA: Color(0xFF6B5136),
    floorB: Color(0xFF7C6142),
    wall: Color(0xFF8A6A45),
    accent: Color(0xFFF2C230),
    bgTop: Color(0xFF3B2F4E),
    bgBottom: Color(0xFFB77B4C),
    fog: Color(0xFF6E4E3A),
    rock: Color(0xFF8A7258),
  ),
  SnakeLevel(
    index: 3,
    name: 'Зимнее озеро',
    description: 'Ледяной крест: исполин в снегу, торосы и арка.',
    targetScore: 16,
    gridW: 21,
    gridH: 21,
    // Крест из двух широких полос.
    rooms: [(6, 0, 9, 21), (0, 6, 21, 9)],
    spawnX: 10,
    spawnZ: 10,
    obstacles: [
      LevelObstacle.tree(7, 2, w: 2, d: 2), // заснеженный исполин
      LevelObstacle.tree(16, 7, w: 2, d: 2), // исполин
      LevelObstacle.tree(2, 8),
      LevelObstacle.tree(18, 12),
      LevelObstacle.tree(12, 17),
      LevelObstacle.tree(8, 17),
      LevelObstacle.arch(11, 4, w: 3), // опоры (11,4) и (13,4)
      LevelObstacle.rock(1, 12, w: 2), // торос 2×1
      LevelObstacle.rock(18, 6, w: 2), // торос 2×1
      LevelObstacle.rock(6, 12),
      LevelObstacle.rock(13, 19),
    ],
    food: LevelFood.berry,
    surround: LevelSurround.ice,
    surroundColor: Color(0xFF2E5470), // студёная вода со льдинами
    floorA: Color(0xFF7FA7BE),
    floorB: Color(0xFF93BCD2),
    wall: Color(0xFF5E86A0),
    accent: Color(0xFFCFF0FF),
    bgTop: Color(0xFF274C66),
    bgBottom: Color(0xFF9FC6DC),
    fog: Color(0xFF9FC6DC),
    rock: Color(0xFFB9D2E0),
    trunk: Color(0xFF4E3A28),
    foliage: Color(0xFF3E6E55),
  ),
  SnakeLevel(
    index: 4,
    name: 'Вулкан',
    description: 'Две базальтовые камеры и узкий проход с аркой.',
    targetScore: 18,
    gridW: 22,
    gridH: 14,
    // Две камеры, соединённые коридором (z 6..8) — под аркой в его середине.
    rooms: [(0, 0, 8, 14), (14, 0, 8, 14), (8, 6, 6, 3)],
    spawnX: 4,
    spawnZ: 7,
    obstacles: [
      LevelObstacle.rock(1, 2, w: 2, d: 2), // массив
      LevelObstacle.rock(18, 2, w: 2, d: 2), // массив
      LevelObstacle.rock(18, 10, w: 2, d: 2), // массив
      LevelObstacle.rock(6, 11, w: 2), // плита 2×1
      LevelObstacle.rock(15, 6, d: 2), // плита 1×2
      // Арка ПОПЕРЁК коридора: опоры (10,6) и (10,8) — проход только под ней!
      LevelObstacle.arch(10, 6, w: 1, d: 3),
      LevelObstacle.rock(2, 11),
      LevelObstacle.rock(6, 2),
      LevelObstacle.rock(20, 6),
      LevelObstacle.rock(16, 12),
    ],
    food: LevelFood.apple,
    surround: LevelSurround.lava,
    surroundColor: Color(0xFFE0501C), // светящееся лавовое море
    floorA: Color(0xFF3A2A28),
    floorB: Color(0xFF452F2C),
    wall: Color(0xFF5C3A32),
    accent: Color(0xFFFF7A3C),
    bgTop: Color(0xFF1A0F14),
    bgBottom: Color(0xFF6E2A1C),
    fog: Color(0xFF3A1A14),
    rock: Color(0xFF4A3A38),
  ),
  SnakeLevel(
    index: 5,
    name: 'Лабиринт',
    description: 'Большой зал 21×21: три ряда стен со смещёнными проходами.',
    targetScore: 20,
    gridW: 21,
    gridH: 21,
    spawnX: 10,
    // z=16, не глубже: стартовый хвост теперь 4 клетки (z+1..z+4) и должен
    // умещаться в зале (z ≤ 20); курс — сквозь проход x=9..11 в ряду z=15.
    spawnZ: 16,
    obstacles: [
      // Ряд z=5 (проходы: x=0, 9..11, 20).
      LevelObstacle.rock(1, 5, w: 2),
      LevelObstacle.rock(3, 5, w: 2),
      LevelObstacle.rock(5, 5, w: 2),
      LevelObstacle.rock(7, 5, w: 2),
      LevelObstacle.rock(12, 5, w: 2),
      LevelObstacle.rock(14, 5, w: 2),
      LevelObstacle.rock(16, 5, w: 2),
      LevelObstacle.rock(18, 5, w: 2),
      // Ряд z=10 (проходы: x=4..6, 14..16).
      LevelObstacle.rock(0, 10, w: 2),
      LevelObstacle.rock(2, 10, w: 2),
      LevelObstacle.rock(7, 10, w: 2),
      LevelObstacle.rock(9, 10, w: 2),
      LevelObstacle.rock(11, 10, w: 2),
      LevelObstacle.rock(13, 10),
      LevelObstacle.rock(17, 10, w: 2),
      LevelObstacle.rock(19, 10, w: 2),
      // Ряд z=15 (проходы: x=0, 9..11, 20).
      LevelObstacle.rock(1, 15, w: 2),
      LevelObstacle.rock(3, 15, w: 2),
      LevelObstacle.rock(5, 15, w: 2),
      LevelObstacle.rock(7, 15, w: 2),
      LevelObstacle.rock(12, 15, w: 2),
      LevelObstacle.rock(14, 15, w: 2),
      LevelObstacle.rock(16, 15, w: 2),
      LevelObstacle.rock(18, 15, w: 2),
    ],
    food: LevelFood.berry,
    surround: LevelSurround.rocks,
    surroundColor: Color(0xFF222B36), // тёмное каменное плато
    floorA: Color(0xFF2E3A46),
    floorB: Color(0xFF394754),
    wall: Color(0xFF4A5B6B),
    accent: Color(0xFF6C8CFF),
    bgTop: Color(0xFF10233B),
    bgBottom: Color(0xFF244B63),
    fog: Color(0xFF16273B),
    rock: Color(0xFF5A6774),
  ),
];

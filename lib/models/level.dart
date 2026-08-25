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

  // ── Вторая десятка: те же пять типов окружения, но другие формы полей ──────
  // Порядок — по нарастанию цели. Формы не повторяются: архипелаг с мостами,
  // сплошной бор, длинная пустошь, кольцо-ледник, октагон-кратер, две отмели с
  // перешейком, вертикальная шахта, узкий фьорд, два зала с коридором и
  // большая дубрава на финал.

  SnakeLevel(
    index: 6,
    name: 'Архипелаг',
    description: 'Три острова, связанные узкими мостами в три клетки.',
    targetScore: 15,
    gridW: 23,
    gridH: 15,
    // Боковые острова + сплошная средняя коса; мосты — полосы шириной 3.
    rooms: [(0, 4, 7, 7), (7, 6, 1, 3), (8, 0, 7, 15), (15, 6, 1, 3),
            (16, 4, 7, 7)],
    spawnX: 11,
    spawnZ: 9,
    obstacles: [
      LevelObstacle.rock(2, 5, w: 2, d: 2),
      LevelObstacle.rock(4, 8),
      LevelObstacle.tree(1, 9),
      LevelObstacle.rock(18, 5, w: 2, d: 2),
      LevelObstacle.tree(21, 9),
      LevelObstacle.rock(17, 8),
      LevelObstacle.tree(9, 2),
      LevelObstacle.tree(13, 3),
      LevelObstacle.rock(9, 12),
      LevelObstacle.rock(13, 12),
      LevelObstacle.arch(12, 2, w: 3), // опоры (12,2) и (14,2)
    ],
    food: LevelFood.berry,
    surround: LevelSurround.water,
    surroundColor: Color(0xFF1E6C8E),
    floorA: Color(0xFF2A6553),
    floorB: Color(0xFF347A63),
    wall: Color(0xFF479780),
    accent: Color(0xFF6FF2D0),
    bgTop: Color(0xFF1B4A72),
    bgBottom: Color(0xFF74B8CE),
    fog: Color(0xFF4E93AC),
    rock: Color(0xFF7C8A90),
  ),
  SnakeLevel(
    index: 7,
    name: 'Тайга',
    description: 'Сплошной бор 23×23: великаны по углам и валежник.',
    targetScore: 18,
    gridW: 23,
    gridH: 23,
    spawnX: 11,
    spawnZ: 14,
    obstacles: [
      LevelObstacle.tree(3, 3, w: 2, d: 2),
      LevelObstacle.tree(18, 3, w: 2, d: 2),
      LevelObstacle.tree(3, 18, w: 2, d: 2),
      LevelObstacle.tree(18, 18, w: 2, d: 2),
      LevelObstacle.tree(8, 6),
      LevelObstacle.tree(14, 6),
      LevelObstacle.tree(6, 11),
      LevelObstacle.tree(16, 11),
      LevelObstacle.tree(9, 20),
      LevelObstacle.tree(13, 20),
      LevelObstacle.tree(1, 10),
      LevelObstacle.tree(21, 12),
      LevelObstacle.rock(15, 16),
      LevelObstacle.rock(5, 16),
      LevelObstacle.arch(7, 15, w: 3), // опоры (7,15) и (9,15)
    ],
    food: LevelFood.mushroom,
    surround: LevelSurround.forest,
    surroundColor: Color(0xFF102415),
    floorA: Color(0xFF1A3520),
    floorB: Color(0xFF224228),
    wall: Color(0xFF2B5233),
    accent: Color(0xFF9BE861),
    bgTop: Color(0xFF122A3E),
    bgBottom: Color(0xFF2A5647),
    fog: Color(0xFF183324),
    trunk: Color(0xFF573A22),
    foliage: Color(0xFF1F5E2C),
  ),
  SnakeLevel(
    index: 8,
    name: 'Пустошь',
    description: 'Растянутая на 27 клеток равнина: плиты и две арки.',
    targetScore: 16,
    gridW: 27,
    gridH: 13,
    spawnX: 13,
    spawnZ: 7,
    obstacles: [
      LevelObstacle.rock(2, 2, w: 2, d: 2),
      LevelObstacle.rock(23, 2, w: 2, d: 2),
      LevelObstacle.rock(2, 9, w: 2, d: 2),
      LevelObstacle.rock(23, 9, w: 2, d: 2),
      LevelObstacle.rock(7, 5, w: 2),
      LevelObstacle.rock(18, 5, w: 2),
      LevelObstacle.rock(7, 7, w: 2),
      LevelObstacle.rock(18, 7, w: 2),
      LevelObstacle.rock(5, 0),
      LevelObstacle.rock(11, 0),
      LevelObstacle.rock(21, 12),
      LevelObstacle.rock(15, 12),
      LevelObstacle.arch(9, 10, w: 3), // опоры (9,10) и (11,10)
      LevelObstacle.arch(16, 2, w: 3), // опоры (16,2) и (18,2)
    ],
    food: LevelFood.apple,
    surround: LevelSurround.rocks,
    surroundColor: Color(0xFF6A5334),
    floorA: Color(0xFF7A5F3C),
    floorB: Color(0xFF8B6F49),
    wall: Color(0xFF9A784C),
    accent: Color(0xFFFFD65C),
    bgTop: Color(0xFF4A3550),
    bgBottom: Color(0xFFC98F58),
    fog: Color(0xFF7E5B42),
    rock: Color(0xFF9A8062),
  ),
  SnakeLevel(
    index: 9,
    name: 'Ледник',
    description: 'Кольцо вокруг полыньи: в середину поля хода нет.',
    targetScore: 20,
    gridW: 21,
    gridH: 21,
    // Кольцо: верхняя и нижняя полосы + два боковых блока; дыра 7×7 в центре.
    rooms: [(0, 0, 21, 7), (0, 14, 21, 7), (0, 7, 7, 7), (14, 7, 7, 7)],
    spawnX: 3,
    spawnZ: 12,
    obstacles: [
      LevelObstacle.rock(9, 2, w: 2, d: 2),
      LevelObstacle.rock(16, 3, w: 2),
      LevelObstacle.tree(1, 2),
      LevelObstacle.tree(19, 2),
      LevelObstacle.tree(18, 10),
      LevelObstacle.rock(16, 11),
      LevelObstacle.rock(9, 17, w: 2, d: 2),
      LevelObstacle.tree(15, 18),
      LevelObstacle.tree(5, 18),
      LevelObstacle.rock(1, 9),
      LevelObstacle.rock(5, 8),
      LevelObstacle.arch(11, 5, w: 3), // опоры (11,5) и (13,5)
    ],
    food: LevelFood.berry,
    surround: LevelSurround.ice,
    surroundColor: Color(0xFF27506E),
    floorA: Color(0xFF89AFC6),
    floorB: Color(0xFF9DC4D8),
    wall: Color(0xFF6690AA),
    accent: Color(0xFFE2F6FF),
    bgTop: Color(0xFF1F4460),
    bgBottom: Color(0xFFAAD1E4),
    fog: Color(0xFFAAD1E4),
    rock: Color(0xFFC3DAE7),
    trunk: Color(0xFF473424),
    foliage: Color(0xFF386552),
  ),
  SnakeLevel(
    index: 10,
    name: 'Кратер',
    description: 'Восьмиугольная чаша в лавовом море: две арки на пути.',
    targetScore: 22,
    gridW: 19,
    gridH: 19,
    rooms: [(4, 0, 11, 19), (0, 4, 19, 11)],
    spawnX: 9,
    spawnZ: 12,
    obstacles: [
      LevelObstacle.rock(5, 2, w: 2, d: 2),
      LevelObstacle.rock(12, 2, w: 2, d: 2),
      LevelObstacle.rock(2, 7, w: 2, d: 2),
      LevelObstacle.rock(15, 9, w: 2, d: 2),
      LevelObstacle.rock(5, 16),
      LevelObstacle.rock(13, 16),
      LevelObstacle.rock(7, 5),
      LevelObstacle.rock(11, 5),
      LevelObstacle.arch(6, 9, w: 3), // опоры (6,9) и (8,9)
      LevelObstacle.arch(11, 13, w: 3), // опоры (11,13) и (13,13)
    ],
    food: LevelFood.apple,
    surround: LevelSurround.lava,
    surroundColor: Color(0xFFF05A20),
    floorA: Color(0xFF33241F),
    floorB: Color(0xFF3E2C25),
    wall: Color(0xFF54332A),
    accent: Color(0xFFFF9440),
    bgTop: Color(0xFF160C10),
    bgBottom: Color(0xFF7C3018),
    fog: Color(0xFF421D12),
    rock: Color(0xFF443230),
  ),
  SnakeLevel(
    index: 11,
    name: 'Мангры',
    description: 'Две отмели, соединённые перешейком с аркой поперёк.',
    targetScore: 18,
    gridW: 22,
    gridH: 16,
    rooms: [(0, 0, 22, 6), (8, 6, 6, 4), (0, 10, 22, 6)],
    spawnX: 10,
    spawnZ: 11,
    obstacles: [
      LevelObstacle.tree(2, 1, w: 2, d: 2),
      LevelObstacle.tree(18, 1, w: 2, d: 2),
      LevelObstacle.tree(2, 12, w: 2, d: 2),
      LevelObstacle.tree(18, 12, w: 2, d: 2),
      LevelObstacle.rock(6, 3),
      LevelObstacle.rock(15, 4),
      LevelObstacle.rock(6, 13),
      LevelObstacle.rock(15, 12),
      LevelObstacle.tree(8, 2),
      LevelObstacle.tree(13, 14),
      // Арка ВДОЛЬ перешейка: опоры (11,6) и (11,8), между ними — проход.
      LevelObstacle.arch(11, 6, w: 1, d: 3),
    ],
    food: LevelFood.mushroom,
    surround: LevelSurround.water,
    surroundColor: Color(0xFF1F5F62),
    floorA: Color(0xFF2B5A44),
    floorB: Color(0xFF356B52),
    wall: Color(0xFF428264),
    accent: Color(0xFF8CF0B4),
    bgTop: Color(0xFF1A4457),
    bgBottom: Color(0xFF6FAFA8),
    fog: Color(0xFF3F8083),
    trunk: Color(0xFF5A4028),
    foliage: Color(0xFF2A7048),
  ),
  SnakeLevel(
    index: 12,
    name: 'Соляные копи',
    description: 'Вертикальная шахта 15×27: ярусы плит и арка у входа.',
    targetScore: 20,
    gridW: 15,
    gridH: 27,
    spawnX: 7,
    spawnZ: 20,
    obstacles: [
      LevelObstacle.rock(1, 2, w: 2, d: 2),
      LevelObstacle.rock(11, 2, w: 2, d: 2),
      LevelObstacle.rock(1, 23, w: 2, d: 2),
      LevelObstacle.rock(11, 23, w: 2, d: 2),
      LevelObstacle.rock(3, 7, w: 2),
      LevelObstacle.rock(9, 7, w: 2),
      LevelObstacle.rock(3, 12, w: 2),
      LevelObstacle.rock(9, 12, w: 2),
      LevelObstacle.rock(0, 14, w: 2),
      LevelObstacle.rock(12, 17),
      LevelObstacle.rock(4, 10),
      LevelObstacle.rock(10, 10),
      LevelObstacle.arch(6, 4, w: 3), // опоры (6,4) и (8,4)
      LevelObstacle.arch(2, 17, w: 3), // опоры (2,17) и (4,17)
    ],
    food: LevelFood.berry,
    surround: LevelSurround.rocks,
    surroundColor: Color(0xFF473F4E),
    floorA: Color(0xFF554A5C),
    floorB: Color(0xFF63576B),
    wall: Color(0xFF77697F),
    accent: Color(0xFFD9A6FF),
    bgTop: Color(0xFF1C1626),
    bgBottom: Color(0xFF5B4568),
    fog: Color(0xFF3B3145),
    rock: Color(0xFF8B7D93),
  ),
  SnakeLevel(
    index: 13,
    name: 'Фьорд',
    description: 'Узкий пролив 28×12 между отвесными скалами.',
    targetScore: 18,
    gridW: 28,
    gridH: 12,
    spawnX: 14,
    spawnZ: 6,
    obstacles: [
      LevelObstacle.rock(2, 2, w: 2, d: 2),
      LevelObstacle.rock(24, 2, w: 2, d: 2),
      LevelObstacle.rock(2, 8, w: 2, d: 2),
      LevelObstacle.rock(24, 8, w: 2, d: 2),
      LevelObstacle.rock(7, 4, w: 2),
      LevelObstacle.rock(19, 4, w: 2),
      LevelObstacle.rock(7, 6, w: 2),
      LevelObstacle.rock(19, 6, w: 2),
      LevelObstacle.tree(5, 0),
      LevelObstacle.tree(11, 0),
      LevelObstacle.tree(22, 11),
      LevelObstacle.tree(16, 11),
      LevelObstacle.arch(9, 9, w: 3), // опоры (9,9) и (11,9)
      LevelObstacle.arch(17, 1, w: 3), // опоры (17,1) и (19,1)
    ],
    food: LevelFood.berry,
    surround: LevelSurround.ice,
    surroundColor: Color(0xFF1D3E5A),
    floorA: Color(0xFF6E93AC),
    floorB: Color(0xFF82A9C0),
    wall: Color(0xFF4E7692),
    accent: Color(0xFFBFE9FF),
    bgTop: Color(0xFF16344C),
    bgBottom: Color(0xFF8FBAD2),
    fog: Color(0xFF8FBAD2),
    rock: Color(0xFFAAC6D6),
    trunk: Color(0xFF3F3020),
    foliage: Color(0xFF33604C),
  ),
  SnakeLevel(
    index: 14,
    name: 'Обсидиан',
    description: 'Два зала над лавой и коридор с аркой поперёк.',
    targetScore: 24,
    gridW: 23,
    gridH: 17,
    rooms: [(0, 0, 9, 17), (9, 7, 5, 3), (14, 0, 9, 17)],
    spawnX: 4,
    spawnZ: 11,
    obstacles: [
      LevelObstacle.rock(1, 1, w: 2, d: 2),
      LevelObstacle.rock(6, 1, w: 2, d: 2),
      LevelObstacle.rock(16, 1, w: 2, d: 2),
      LevelObstacle.rock(20, 13, w: 2, d: 2),
      LevelObstacle.rock(1, 13, w: 2),
      LevelObstacle.rock(7, 13, w: 2),
      LevelObstacle.rock(16, 8, w: 2),
      LevelObstacle.rock(19, 5, d: 2),
      LevelObstacle.rock(6, 9),
      LevelObstacle.rock(17, 12),
      LevelObstacle.rock(21, 2),
      // Арка ПОПЕРЁК коридора: опоры (10,7) и (10,9), проход только под ней.
      LevelObstacle.arch(10, 7, w: 1, d: 3),
    ],
    food: LevelFood.apple,
    surround: LevelSurround.lava,
    surroundColor: Color(0xFFD84A16),
    floorA: Color(0xFF241B1E),
    floorB: Color(0xFF2E2226),
    wall: Color(0xFF46282C),
    accent: Color(0xFFFF6A5C),
    bgTop: Color(0xFF120A10),
    bgBottom: Color(0xFF6A2418),
    fog: Color(0xFF34150F),
    rock: Color(0xFF352629),
  ),
  SnakeLevel(
    index: 15,
    name: 'Дубрава',
    description: 'Финал: заповедная роща 25×25, великаны и две арки.',
    targetScore: 26,
    gridW: 25,
    gridH: 25,
    spawnX: 12,
    spawnZ: 16,
    obstacles: [
      LevelObstacle.tree(3, 3, w: 2, d: 2),
      LevelObstacle.tree(20, 3, w: 2, d: 2),
      LevelObstacle.tree(3, 20, w: 2, d: 2),
      LevelObstacle.tree(20, 20, w: 2, d: 2),
      LevelObstacle.tree(11, 3, w: 2, d: 2),
      LevelObstacle.tree(7, 8),
      LevelObstacle.tree(17, 8),
      LevelObstacle.tree(7, 17),
      LevelObstacle.tree(17, 17),
      LevelObstacle.tree(1, 12),
      LevelObstacle.tree(23, 12),
      LevelObstacle.rock(5, 14),
      LevelObstacle.rock(19, 14),
      LevelObstacle.rock(10, 22),
      LevelObstacle.rock(15, 6),
      LevelObstacle.arch(8, 11, w: 3), // опоры (8,11) и (10,11)
      LevelObstacle.arch(14, 20, w: 3), // опоры (14,20) и (16,20)
    ],
    food: LevelFood.mushroom,
    surround: LevelSurround.forest,
    surroundColor: Color(0xFF16301B),
    floorA: Color(0xFF23422A),
    floorB: Color(0xFF2C5033),
    wall: Color(0xFF3A6743),
    accent: Color(0xFFC6F26A),
    bgTop: Color(0xFF1B3A52),
    bgBottom: Color(0xFF4A7C5E),
    fog: Color(0xFF2B4E36),
    trunk: Color(0xFF614328),
    foliage: Color(0xFF2C7638),
  ),
];

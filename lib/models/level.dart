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

import 'package:tiny3d/render/blender_manifest.dart';
import 'package:tiny3d/render/glb_loader.dart';

/// ============================================================================
/// MODEL STORE — модель робо-змеи (голова / сегмент тела / хвост) + манифест
/// ============================================================================
///
/// Геометрия и вид материалов приезжают из универсального парсера ДВИЖКА
/// (tiny3d/tools/blender/export_scene.py, драйвер — tools/blender/
/// export_snake.py): он запекает нодовые материалы Blender в текстуры GLB,
/// а unlit-флаги/цвета свечения и лампы кладёт в манифест
/// ([BlenderSceneManifest]). Игра выкладывает сегмент цепочкой вдоль
/// позвоночника, добавляя сегменты по мере роста змейки.
class SnakeModel {
  SnakeModel(this.head, this.neck1, this.neck2, this.segment, this.tail1,
      this.tail);

  /// Звенья цепочки ОТ ГОЛОВЫ К ХВОСТУ: голова → два перехода шеи → сегмент
  /// тела (повторяется) → переход хвоста → шип хвоста. Переходы — отдельные
  /// звенья, чтобы стык гнулся и сужался плавно, как в Blender.
  final GlbParts head;
  final GlbParts neck1;
  final GlbParts neck2;
  final GlbParts segment;
  final GlbParts tail1;
  final GlbParts tail;
}

/// Использовать ли 3D-модель из Blender В ИГРЕ (тело/меню).
const bool kUseRobotModel = true;

/// Порог сглаживания нормалей модели змейки, в градусах.
/// Один на все звенья — иначе стык гладкого звена с гранёным читался бы швом.
const double kSnakeSmoothAngle = 40;

/// Загруженная модель (null, пока не готова / если не удалось).
SnakeModel? gSnakeModel;

/// Манифест материалов/ламп из Blender (null, если не загрузился).
BlenderSceneManifest? gSnakeManifest;

/// Загрузить три GLB робо-змеи + манифест в фоне. Идемпотентно; на ошибке
/// молча оставляет [gSnakeModel] == null (игра рисует запасную трубу).
///
/// Второй вызов посреди загрузки ждёт ту же загрузку: проверка
/// `gSnakeModel != null` пропускала его, и модель читалась дважды.
Future<void> loadSnakeModel() =>
    gSnakeModel != null ? Future<void>.value() : (_modelLoad ??= _loadModel());

Future<void>? _modelLoad;

Future<void> _loadModel() async {
  try {
    try {
      // Поверх сгенерированного экспортом манифеста ложится АВТОРСКАЯ
      // настройка вида — отдельным файлом той же схемы. Разделение по
      // происхождению: export_scene.py переписывает свой файл целиком, и всё
      // дописанное туда руками пропало бы при следующем экспорте.
      gSnakeManifest = await BlenderSceneManifest.loadAsset(
          'assets/models/snake_materials.json',
          overlays: const ['assets/models/snake_tuning.json']);
    } catch (_) {
      // Нет манифеста — материалы возьмём из GLB-текстур без unlit-флагов.
    }
    // Нормали СГЛАЖИВАЮТСЯ при загрузке. Из Blender звенья приезжают без
    // вершинных нормалей, и сборка печёт каждой грани свою — свет по
    // треугольнику постоянен, чешуя выглядит огранённой, а зеркальный блик не
    // может появиться в принципе (все три вершины грани дают один и тот же
    // N·H).
    //
    // 40° выбраны по геометрии звена: грани по окружности расходятся заметно
    // меньше и сливаются в гладкую поверхность, а стык между звеньями и кромки
    // шипов расходятся сильнее и остаются острыми (см. [Mesh.smoothAngle]).
    //
    // Место тоже не случайно: здесь это ОДИН раз за запуск и дальше лежит в
    // кэше меша. В игровом цикле та же работа стоила бы сотни микросекунд на
    // кадр — тело пересобирается каждый кадр.
    Future<GlbParts> load(String f) => GlbLoader.loadAssetParts(
        'assets/models/$f.glb',
        smoothAngle: kSnakeSmoothAngle);
    gSnakeModel = SnakeModel(
      await load('snake_head'),
      await load('snake_neck1'),
      await load('snake_neck2'),
      await load('snake_body_segment'),
      await load('snake_tail1'),
      await load('snake_tail'),
    );
  } catch (_) {
    // Не удалось — остаёмся на процедурной трубе.
  }
}

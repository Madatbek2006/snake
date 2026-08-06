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

/// Использовать ли робо-модель из Blender В ИГРЕ (тело/меню). false — игра
/// рисует СТАРУЮ процедурную змейку (труба + голова, красится по скину), а
/// GLB-модель остаётся доступной в разделе «Превью». Переключатель на будущее.
const bool kUseRobotModel = false;

/// Загруженная модель (null, пока не готова / если не удалось).
SnakeModel? gSnakeModel;

/// Манифест материалов/ламп из Blender (null, если не загрузился).
BlenderSceneManifest? gSnakeManifest;

/// Загрузить три GLB робо-змеи + манифест в фоне. Идемпотентно; на ошибке
/// молча оставляет [gSnakeModel] == null (игра рисует запасную трубу).
Future<void> loadSnakeModel() async {
  if (gSnakeModel != null) return;
  try {
    try {
      gSnakeManifest = await BlenderSceneManifest.loadAsset(
          'assets/models/snake_materials.json');
    } catch (_) {
      // Нет манифеста — материалы возьмём из GLB-текстур без unlit-флагов.
    }
    Future<GlbParts> load(String f) =>
        GlbLoader.loadAssetParts('assets/models/$f.glb');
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

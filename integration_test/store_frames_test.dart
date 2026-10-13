import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tiny3d/render/dynamic_resolution.dart';
import 'package:tiny3d/world/game_object.dart';
import 'package:vector_math/vector_math_64.dart' show Vector2;

import 'package:snake/game/season.dart';
import 'package:snake/game/snake_game.dart';
import 'package:snake/game/time_of_day.dart';
import 'package:snake/models/cell.dart';
import 'package:snake/models/snake_skin.dart';
import 'package:snake/models/snake_view.dart';
import 'package:snake/state/model_store.dart';
import 'package:snake/state/settings_store.dart';

/// ============================================================================
/// КАДРЫ ДЛЯ GOOGLE PLAY — не проверка, а съёмочная площадка
/// ============================================================================
///
/// Снимает настоящие кадры игры ВИДЕОКАРТОЙ (macOS = Metal + Impeller): тот же
/// движок, остров, свет, тени и пост-обработка, что у игрока на телефоне.
/// Интерфейс (счёт, кнопки) сюда не входит — его рисуют поверх кадров
/// tools/store/ из виджетов самой игры.
///
/// Почему кадры берутся не с экрана, а из движка напрямую: окно проверки на
/// Mac часто перекрыто другими окнами, и тогда оно не получает кадров — съёмка
/// экрана висит. Движку окно не нужно: он рисует в свою текстуру, и её можно
/// прочитать в любой момент.
///
/// Задание — `snake_store/job.json` во временной папке приложения (песочница
/// пускает только туда); результат ложится рядом. Готовит задание и забирает
/// кадры `tools/store/build_store.py`, руками это не запускается.
///
///   shots — отдельные кадры в PNG;
///   clips — ролики: сырые кадры RGBA подряд в именованный канал (FIFO),
///           который читает ffmpeg, и рядом JSON с событиями (кто что съел
///           на каком кадре — для звука и счёта на экране).
///
/// Змейку в роликах ведёт [_Pilot]: ест яблоки и не врезается, как
/// аккуратный игрок. Время идёт ровными шагами 1/fps, поэтому ролик
/// повторяется кадр в кадр при том же зерне.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('store frames', (tester) async {
    final dir = Directory('${Directory.systemTemp.path}/snake_store');
    final job = jsonDecode(File('${dir.path}/job.json').readAsStringSync())
        as Map<String, dynamic>;
    await loadSnakeModel();
    expect(gSnakeModel, isNotNull, reason: 'GLB змейки не загрузился');

    for (final s in (job['shots'] as List? ?? const [])) {
      await _shot(dir, s as Map<String, dynamic>);
    }
    for (final c in (job['clips'] as List? ?? const [])) {
      await _clip(dir, c as Map<String, dynamic>);
    }
    File('${dir.path}/done').writeAsStringSync('ok');
  }, timeout: Timeout.none);
}

// ── Сцена ─────────────────────────────────────────────────────────────────────

/// Вид камеры по имени из задания. Незнакомое имя — ошибка, а не «третье
/// лицо по умолчанию»: иначе убранный вид молча снялся бы чужим.
SnakeView _view(String name) => switch (name) {
      'third' => SnakeView.thirdPerson,
      'map' => SnakeView.map,
      'top' => SnakeView.topDown,
      _ => throw ArgumentError.value(name, 'view', 'нет такого вида камеры'),
    };

/// Игра под кадр [s]: время суток, время года, расцветка, вид, поле, змейка.
Future<SnakeGame> _stage(Map<String, dynamic> s, int w, int h) async {
  // Время суток — как пункты настроек («Рассвет», «День»… — моменты
  // СЕГОДНЯШНЕЙ даты) или точной минутой.
  final tod = s['tod'] as int?;
  gTimeOfDay.value = 0;
  if (tod != null) {
    gTimeOfDay.value = tod;
  } else {
    DayLook.overrideMinute = (s['minute'] as num?)?.toDouble();
  }
  final season = s['season'] as String?;
  SeasonClock.override =
      season == null ? null : Season.values.byName(season);

  final game = SnakeGame(
    skin: kSnakeSkins[(s['skin'] as int?) ?? 0],
    view: _view(s['view'] as String? ?? 'third'),
    classicSize: (s['cells'] as int?) ?? 15,
    randomSeed: (s['seed'] as int?) ?? 1,
  );
  // Логический размер — как у экрана с плотностью 2: от него зависят доля
  // кадра и камера, сам кадр задаёт высота ниже.
  game.size = Vector2(w / 2, h / 2);
  await game.onLoad();
  final r = game.renderer3d;
  // Разрешение — ровно заданное, без регулятора: под нагрузкой (рядом
  // работает чужая игра) он понизил бы кадр, и ролик «поплыл» бы резкостью.
  r.dynamicResolution = DynamicResolution(ladder: [1.0]);
  r.setTargetHeight(720, gpuHeight: h);

  final body = (s['body'] as List?)
      ?.map((p) => Cell((p as List)[0] as int, p[1] as int))
      .toList();
  if (body != null) {
    final apple = s['apple'] as List?;
    final dir = s['dir'] as List?;
    game.setupForTest(
      body: body,
      apple: apple == null ? null : Cell(apple[0] as int, apple[1] as int),
      dir: dir == null ? null : Cell(dir[0] as int, dir[1] as int),
    );
  }
  return game;
}

/// Свой ракурс (баннер, обложки): камеру ставим ПОСЛЕ хода игры — её
/// собственная камера каждый кадр возвращается за голову — и рисуем кадр
/// заново тем же набором, что движок: тени от всей сцены, свет рига.
void _reshoot(SnakeGame game, Map<String, dynamic> cam, double aspect) {
  final eye = (cam['eye'] as List).cast<num>();
  final look = (cam['look'] as List).cast<num>();
  game.camera3d.freeEye
      .setValues(eye[0].toDouble(), eye[1].toDouble(), eye[2].toDouble());
  game.camera3d.freeLookAt
      .setValues(look[0].toDouble(), look[1].toDouble(), look[2].toDouble());
  // Угол обзора уже игрового — для крупного плана: у игровых 70° яблоко у
  // края кадра вытягивается.
  final fov = (cam['fov'] as num?)?.toDouble();
  if (fov != null) game.camera3d.fovY = fov * math.pi / 180;
  final objects = <GameObject3D>[
    ...game.scene.statics,
    ...game.scene.dynamics,
    ...game.transientObjects,
  ];
  game.renderer3d.renderFrame(
    aspect,
    game.camera3d,
    objects,
    cullBackFaces: game.cullBackFaces,
    shadingMode: game.shadingMode,
    pointLights: game.sceneLights,
    sunDirection: game.lighting.sunDirection,
    shadowObjects: game.debugShadowCasters(),
  );
}

/// Кадр, который движок нарисовал последним, — тот самый, что ушёл бы на
/// экран. Проверка яруса — первой: кадр процессорного пути выглядит иначе,
/// и снимать им магазин нельзя.
ui.Image _frame(SnakeGame game) {
  final r = game.renderer3d;
  expect(r.usesGpu, isTrue,
      reason: 'кадр рисует не видеокарта: ${r.gpuUnavailableReason}');
  final img = r.debugFrameImage;
  expect(img, isNotNull, reason: 'движок не отдал кадр');
  return img!;
}

// ── Кадры ─────────────────────────────────────────────────────────────────────

Future<void> _shot(Directory dir, Map<String, dynamic> s) async {
  final name = s['name'] as String;
  final w = s['w'] as int, h = s['h'] as int;
  final game = await _stage(s, w, h);
  const dt = 1 / 60;
  final pilot = s['pilot'] == true ? _Pilot(game) : null;
  // Змейка, разложенная руками, стоит: сцена и камера успокаиваются, а
  // раскладка не уползает.
  if (s['hold'] == true) game.hold = true;
  final warm = (s['warm'] as int?) ?? 30;
  for (var i = 0; i < warm; i++) {
    pilot?.steer();
    game.update(dt);
  }
  // Застывшую сцену движок не перерисовывает, и последним кадром остаётся
  // служебный кадр калибровки ориентации (красный верх, синий низ, 16:10):
  // так 2026-10-13 вышли 7 из 8 скриншотов. Просим кадр явно.
  game.requestRender();
  game.update(dt);
  final cam = s['camera'] as Map<String, dynamic>?;
  if (cam != null) _reshoot(game, cam, w / h);
  final img = _frame(game);
  expect('${img.width}x${img.height}', '${w}x$h',
      reason: 'кадр $name не того размера — снят не кадр игры');
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  File('${dir.path}/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  File('${dir.path}/$name.json').writeAsStringSync(jsonEncode({
    'w': img.width,
    'h': img.height,
    'score': game.score.value,
    'best': game.best.value,
    'length': game.bodyForTest.length,
  }));
  // ignore: avoid_print
  print('[store] кадр $name ${img.width}x${img.height}');
  game.onRemove();
}

// ── Ролики ────────────────────────────────────────────────────────────────────

Future<void> _clip(Directory dir, Map<String, dynamic> c) async {
  final name = c['name'] as String;
  final w = c['w'] as int, h = c['h'] as int;
  final fps = (c['fps'] as int?) ?? 60;
  final frames = c['frames'] as int;
  final game = await _stage(c, w, h);
  final dt = 1 / fps;
  final pilot = c['pilot'] == false ? null : _Pilot(game);

  // Разгон до записи: камера догоняет голову, небо и свечение встают.
  final warm = (c['warm'] as int?) ?? 20;
  for (var i = 0; i < warm; i++) {
    pilot?.steer();
    game.update(dt);
  }

  // Проба (dry): только ход игры, без кадров — чтобы выбрать посев, при
  // котором змейка ест чаще и держится подальше от края.
  final dry = c['dry'] == true;
  final heads = <List<int>>[];

  // Размер кадра узнаём по первому кадру и сообщаем ДО открытия канала:
  // ffmpeg должен знать его прежде, чем прочтёт хоть байт.
  final first = dry ? null : _frame(game);
  RandomAccessFile? fifo;
  if (first != null) {
    File('${dir.path}/$name.dims')
        .writeAsStringSync('${first.width}x${first.height}');
    fifo = File('${dir.path}/$name.fifo').openSync(mode: FileMode.writeOnly);
  }

  final events = <Map<String, Object>>[];
  final turns = <Map<String, Object>>[];
  var score = game.score.value;
  final views = (c['views'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
  try {
    for (var f = 0; f < frames; f++) {
      for (final v in views) {
        if (v['at'] == f) {
          game.setView(_view(v['view'] as String));
        }
      }
      final turn = pilot?.steer() ?? 0;
      if (turn != 0) turns.add({'frame': f, 'turn': turn});
      game.update(dt);
      if (game.gameOver.value) {
        if (dry) {
          heads.add([-1, -1]);
          break;
        }
        throw StateError('$name: змейка разбилась на кадре $f — '
            'автопилот не справился, нужен другой посев');
      }
      final head = game.bodyForTest.first;
      heads.add([head.x, head.z]);
      if (game.score.value != score) {
        score = game.score.value;
        events.add({'frame': f, 'score': score});
      }
      if (first == null) continue;
      final img = _frame(game);
      if (img.width != first.width || img.height != first.height) {
        throw StateError('$name: размер кадра сменился на кадре $f');
      }
      final raw = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      fifo!.writeFromSync(
          raw!.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes));
    }
  } finally {
    fifo?.closeSync();
  }
  File('${dir.path}/$name.json').writeAsStringSync(jsonEncode({
    'w': first?.width,
    'h': first?.height,
    'grid': game.gridForTest.$1,
    'heads': dry ? heads : null,
    'fps': fps,
    'frames': frames,
    'startScore': (c['startScore'] as int?) ?? 0,
    'events': events,
    'turns': turns,
    'length': game.bodyForTest.length,
  }));
  // ignore: avoid_print
  print('[store] ролик $name: $frames кадров, съедено ${events.length}');
  game.onRemove();
}

// ── Автопилот ─────────────────────────────────────────────────────────────────

/// Аккуратный игрок: к яблоку кратчайшим путём, но без лишних поворотов
/// (при равной длине — прямо), и только туда, где останется место всему телу.
///
/// Решает сразу после каждого шага игры: в этот момент курс шага уже принят,
/// и один поворот руля ([SnakeGame.turnLeft]/[turnRight]) задаёт следующий.
class _Pilot {
  _Pilot(this.game);
  final SnakeGame game;
  Cell? _lastHead;

  /// Решить, куда дальше. Возвращает поворот руля: −1 налево, 1 направо,
  /// 0 — прямо (или шага ещё не было).
  int steer() {
    final body = game.bodyForTest;
    if (body.isEmpty || body.first == _lastHead) return 0;
    _lastHead = body.first;
    final dir = game.dirForTest;
    final left = Cell(dir.z, -dir.x), right = Cell(-dir.z, dir.x);
    final choice = _choose(body, [dir, left, right]);
    if (choice == left) {
      game.turnLeft();
      return -1;
    }
    if (choice == right) {
      game.turnRight();
      return 1;
    }
    return 0;
  }

  Cell _choose(List<Cell> body, List<Cell> moves) {
    final (gw, gh) = game.gridForTest;
    final apple = game.appleForTest;
    // Клетки, занятые телом к моменту следующего шага (хвост уползёт).
    final blocked = {for (var i = 0; i < body.length - 1; i++) body[i]};
    bool free(Cell c) => game.passableForTest(c.x, c.z) && !blocked.contains(c);

    // Расстояния до яблока по свободным клеткам.
    final dist = <Cell, int>{apple: 0};
    final queue = [apple];
    for (var i = 0; i < queue.length; i++) {
      final c = queue[i];
      for (final d in const [Cell(1, 0), Cell(-1, 0), Cell(0, 1), Cell(0, -1)]) {
        final n = Cell(c.x + d.x, c.z + d.z);
        if (n.x < 0 || n.z < 0 || n.x >= gw || n.z >= gh) continue;
        if (dist.containsKey(n) || !free(n)) continue;
        dist[n] = dist[c]! + 1;
        queue.add(n);
      }
    }

    final head = body.first;
    Cell? best;
    var bestKey = -1 << 30;
    for (final (i, m) in moves.indexed) {
      final n = Cell(head.x + m.x, head.z + m.z);
      if (!free(n)) continue;
      final room = _room(n, blocked);
      // Места меньше длины тела — ловушка: туда только от безысходности.
      final safe = room >= body.length + 2;
      final d = dist[n];
      final key = (safe ? 1 << 20 : 0) +
          (d == null ? 0 : (1 << 16) - d * 4) +
          (i == 0 ? 2 : 0) + // прямо — красивее зигзага
          math.min(room, 1000) ~/ 400;
      if (key > bestKey) {
        bestKey = key;
        best = m;
      }
    }
    return best ?? moves.first;
  }

  /// Сколько клеток достижимо из [from] (заливкой, до 400 — дальше неважно).
  int _room(Cell from, Set<Cell> blocked) {
    final (gw, gh) = game.gridForTest;
    final seen = {from};
    final queue = [from];
    for (var i = 0; i < queue.length && seen.length < 400; i++) {
      final c = queue[i];
      for (final d in const [Cell(1, 0), Cell(-1, 0), Cell(0, 1), Cell(0, -1)]) {
        final n = Cell(c.x + d.x, c.z + d.z);
        if (n.x < 0 || n.z < 0 || n.x >= gw || n.z >= gh) continue;
        if (seen.contains(n) || blocked.contains(n)) continue;
        if (!game.passableForTest(n.x, n.z)) continue;
        seen.add(n);
        queue.add(n);
      }
    }
    return seen.length;
  }
}

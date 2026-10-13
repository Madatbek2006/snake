import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show ValueListenable, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:tiny3d/engine/engine_view.dart';

import '../game/snake_game.dart';
import '../models/controls.dart';
import '../models/snake_view.dart';
import '../state/audio_store.dart';
import '../state/settings_store.dart';
import '../theme.dart';
import 'control_tutorial.dart';
import 'responsive.dart';
import 'widgets.dart';

class GamePage extends StatefulWidget {
  const GamePage({super.key});

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  // Каждая партия создаётся с текущими настройками: расцветка, вид камеры
  // и размер поля классики.
  late final SnakeGame _game = SnakeGame(
    skin: currentSkin(),
    view: gView.value,
    classicSize: gClassicSize.value,
    waitForStart: true,
    initialBest: bestFor(gClassicSize.value),
  );

  // Способ управления, с которым началась партия: под него — обучалка.
  late final ControlScheme _scheme = gControls.value;

  // Обучалка показывается один раз на каждый способ управления (первый
  // запуск, смена способа в настройках). Пока она на экране, змейка
  // «заморожена» (game.hold), чтобы игрок спокойно прочитал.
  late bool _showTutorial = !tutorialSeen(_scheme);

  @override
  void initState() {
    super.initState();
    if (_showTutorial) _game.hold = true;
    _game.waiting.addListener(_onWaiting);
    _game.pausedListenable.addListener(_onPaused);
  }

  @override
  void dispose() {
    _game.waiting.removeListener(_onWaiting);
    _game.pausedListenable.removeListener(_onPaused);
    super.dispose();
  }

  // Звуки хода партии. Кнопка паузы молчит сама: пауза звучит отсюда, на
  // любой путь к ней (кнопка, «назад», клавиша).
  bool _wasWaiting = true;
  void _onWaiting() {
    final w = _game.waiting.value;
    if (_wasWaiting && !w && !_game.gameOver.value) playUi(Sfx.start);
    _wasWaiting = w;
  }

  void _onPaused() {
    if (_game.pausedListenable.value) playUi(Sfx.pause);
  }

  void _dismissTutorial() {
    markTutorialSeen(_scheme);
    _game.hold = false;
    setState(() => _showTutorial = false);
  }

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    return RememberView(
      game: _game,
      child: PauseOnBack(
      game: _game,
      live: !_showTutorial,
      child: Scaffold(
      backgroundColor: kBg,
      body: Stack(
        children: [
          // Мир и всё, что рисуется поверх него у головы (звёздочки удара),
          // трясутся вместе.
          Positioned.fill(
            child: CrashShake(
              game: _game,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Экран загрузки движка (тёмный, с полосой) не нужен: пока
                  // мир собирается, его закрывает занавес в цвет неба меню.
                  Engine3DView(
                    engine: _game,
                    loadingBuilder: (_, _) => const SizedBox.expand(),
                  ),
                  IgnorePointer(child: _CrashFx(game: _game)),
                  WorldCurtain(shown: _game.shown),
                ],
              ),
            ),
          ),

          // Управление: тап слева/справа — руль, на карте — свайпы.
          // Слой ПОД кнопками HUD (те перехватывают свои области первыми).
          Positioned.fill(
            child: ControlLayer(game: _game, enabled: !_showTutorial),
          ),

          // Меню + счёт (сверху слева).
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: EdgeInsets.all(14 * k),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ChunkyIconButton(
                      icon: Icons.home_rounded,
                      onTap: () => Navigator.of(context).maybePop(),
                      size: 50 * k,
                    ),
                    SizedBox(width: 10 * k),
                    _ScorePanel(game: _game),
                  ],
                ),
              ),
            ),
          ),

          // Пауза (сверху справа). Вид камеры выбирается в настройках; клавиша V
          // переключает его вживую по кругу.
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: EdgeInsets.all(14 * k),
                child: ValueListenableBuilder<bool>(
                  valueListenable: _game.pausedListenable,
                  builder: (context, p, _) => ChunkyIconButton(
                    icon: p ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    tone: Tone.gold,
                    onTap: _game.togglePause,
                    size: 50 * k,
                    // Ставит паузу — звучит сама пауза (см. _onPaused),
                    // снимает — обычный щелчок.
                    sound: p ? Sfx.click : null,
                  ),
                ),
              ),
            ),
          ),

          // Подсказка по управлению (снизу) — на старте и несколько секунд
          // после, потом уходит: низ экрана нужен полю (на карте оно
          // крупнее). Под диалогами и обучалкой её нет: на низком экране она
          // выглядывала из-под их кнопок.
          if (!_showTutorial)
            ListenableBuilder(
              listenable: Listenable.merge([
                _game.pausedListenable,
                _game.gameOver,
                _game.won,
                _game.waiting,
              ]),
              builder: (context, _) => _game.pausedListenable.value ||
                      _game.gameOver.value ||
                      _game.won.value
                  ? const SizedBox()
                  : SafeArea(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: EdgeInsets.only(bottom: 12 * k),
                          child: _FadingHint(
                            waiting: _game.waiting.value,
                            child: _HintBar(view: _game.view),
                          ),
                        ),
                      ),
                    ),
            ),

          // Партия ждёт первого касания — приглашение по центру.
          if (!_showTutorial)
            ListenableBuilder(
              listenable:
                  Listenable.merge([_game.waiting, _game.pausedListenable]),
              builder: (context, _) =>
                  _game.waiting.value && !_game.pausedListenable.value
                      ? const IgnorePointer(child: _StartPrompt())
                      : const SizedBox(),
            ),

          // Пауза: диалог с продолжением, рестартом, меню и выбором вида.
          ValueListenableBuilder<bool>(
            valueListenable: _game.pausedListenable,
            builder: (context, paused, _) =>
                paused ? PausePanel(game: _game) : const SizedBox(),
          ),

          // Проигрыш.
          ValueListenableBuilder<bool>(
            valueListenable: _game.gameOver,
            builder: (context, over, _) =>
                over ? GameOverPanel(game: _game) : const SizedBox(),
          ),

          // Победа: поле заполнено целиком.
          ValueListenableBuilder<bool>(
            valueListenable: _game.won,
            builder: (context, win, _) =>
                win ? _WinPanel(game: _game) : const SizedBox(),
          ),

          // Обучалка управлению (только первый запуск) — под вид, с которым
          // началась партия.
          if (_showTutorial)
            ControlTutorial(
              onDismiss: _dismissTutorial,
              scheme: _scheme,
              map: _game.view.value == SnakeView.map,
            ),
        ],
      ),
    ),
    ),
    );
  }
}

/// Вид, выбранный в партии (пауза, клавиша V), — в настройки: следующая
/// партия начнётся с него же. Раньше он жил только до конца партии, и
/// выбранная в паузе «вся карта сверху» в новой партии сбрасывалась.
class RememberView extends StatefulWidget {
  const RememberView({super.key, required this.game, required this.child});
  final SnakeGame game;
  final Widget child;

  @override
  State<RememberView> createState() => _RememberViewState();
}

class _RememberViewState extends State<RememberView> {
  @override
  void initState() {
    super.initState();
    widget.game.view.addListener(_save);
  }

  void _save() => gView.value = widget.game.view.value;

  @override
  void dispose() {
    widget.game.view.removeListener(_save);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _ScorePanel extends StatelessWidget {
  const _ScorePanel({required this.game});
  final SnakeGame game;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder<int>(
          valueListenable: game.score,
          builder: (context, s, _) => CounterPill(
            icon: Icons.eco_rounded, // яблоко с листиком
            iconColor: const Color(0xFFE8463C),
            value: '$s',
          ),
        ),
        SizedBox(width: 8 * context.ui.s),
        ValueListenableBuilder<int>(
          valueListenable: game.best,
          builder: (context, b, _) => CounterPill(
            icon: Icons.emoji_events_rounded, // рекорд
            iconColor: const Color(0xFFFFB524),
            value: '$b',
          ),
        ),
      ],
    );
  }
}

bool get _desktop => switch (defaultTargetPlatform) {
      TargetPlatform.macOS ||
      TargetPlatform.windows ||
      TargetPlatform.linux =>
        true,
      _ => false,
    };

/// «Назад» посреди партии — пауза, а не выход: системная кнопка, жест с
/// края экрана и «домой» в углу (он тоже зовёт «назад»). Живой игрок легко
/// попадает в них случайно — пальцем у края или тапом по левой половине — и
/// терял партию без вопроса. С паузы, после проигрыша или победы «назад»
/// уводит в меню как обычно.
class PauseOnBack extends StatelessWidget {
  const PauseOnBack({
    super.key,
    required this.game,
    required this.child,
    this.live = true,
  });
  final SnakeGame game;
  final Widget child;

  /// Партия идёт (не обучалка): только тогда «назад» — пауза.
  final bool live;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(
            [game.pausedListenable, game.gameOver, game.won, game.waiting]),
        builder: (context, child) {
          // Змейка ещё не тронулась — терять нечего, «назад» уводит сразу.
          final playing = live &&
              !game.paused &&
              !game.waiting.value &&
              !game.gameOver.value &&
              !game.won.value;
          return PopScope(
            canPop: !playing,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) game.paused = true;
            },
            child: child!,
          );
        },
        child: child,
      );
}

/// Слой управления под интерфейсом партии — по способу из настроек
/// ([ControlScheme]):
///   • половины — тап слева/справа, поворот от себя (как руль);
///   • у головы — тап с той стороны от головы, куда ползти;
///   • свайпы — куда провёл пальцем, туда и ползёт; «углом» — два поворота;
///   • кнопки — на карте четыре стрелки, в остальных видах два поворота.
/// Экран переводится в стороны поля самой камерой ([SnakeGame.steerScreen],
/// [SnakeGame.tapBeside]) — поэтому каждый способ работает в любом виде.
class ControlLayer extends StatefulWidget {
  ControlLayer({
    super.key,
    required this.game,
    this.enabled = true,
    ValueListenable<ControlScheme>? controls,
  }) : controls = controls ?? gControls;
  final SnakeGame game;
  final bool enabled;
  final ValueListenable<ControlScheme> controls;

  @override
  State<ControlLayer> createState() => _ControlLayerState();
}

class _ControlLayerState extends State<ControlLayer> {
  // ВСЁ — СЫРЫМИ КАСАНИЯМИ (Listener), не жестами. Под слоем лежит вид
  // движка со своими тапом и щипком, и в «споре жестов» тап отдавался лишь
  // через 0,1 с (для змейки — клетка опоздания), а свайп целиком забирал
  // щипок: змейка на свайп не поворачивала вовсе. Сырое касание спора не
  // знает: срабатывает в миг касания, и каждый палец — свой (два больших
  // пальца по очереди — два поворота).

  /// Палец, который ведёт свайп, и откуда считать его следующий поворот.
  int? _swipePointer;
  Offset? _from;

  void _halves(PointerDownEvent e) {
    final w = context.size?.width ?? MediaQuery.sizeOf(context).width;
    if (e.localPosition.dx < w / 2) {
      widget.game.turnLeft();
    } else {
      widget.game.turnRight();
    }
  }

  void _swipeDown(PointerDownEvent e) {
    if (_swipePointer != null) return; // свайп ведёт один палец
    _swipePointer = e.pointer;
    _from = e.localPosition;
  }

  void _swipeMove(PointerMoveEvent e) {
    final from = _from;
    if (e.pointer != _swipePointer || from == null) return;
    final d = e.localPosition - from;
    // Порог — чтобы дрожь пальца не считалась свайпом.
    if (d.distance < 22 * context.ui.s) return;
    widget.game.steerScreen(d);
    // Дальше считаем от этой точки: палец, ведущий «углом», даст и второй
    // поворот.
    _from = e.localPosition;
  }

  void _swipeEnd(PointerEvent e) {
    if (e.pointer != _swipePointer) return;
    _swipePointer = null;
    _from = null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([
          widget.controls,
          widget.game.view,
          widget.game.waiting,
          widget.game.pausedListenable,
          widget.game.gameOver,
          widget.game.won,
        ]),
        builder: (context, _) {
          final g = widget.game;
          // Пауза, проигрыш, победа — на экране окно, игра стоит: кнопки и
          // джойстик рядом с ним только мешали (видно на эмуляторе).
          if (g.paused || g.gameOver.value || g.won.value) {
            return const SizedBox.shrink();
          }
          final controls = _controls();
          if (!widget.game.waiting.value) return controls;
          // Партия ждёт старта: первое касание только запускает — не
          // поворачивает и не жмёт кнопку под пальцем. Управление видно (кнопки,
          // подсказка), но касания до него не доходят.
          return Stack(children: [
            IgnorePointer(child: controls),
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (_) {
                  if (widget.enabled) widget.game.start();
                },
              ),
            ),
          ]);
        },
      );

  Widget _controls() {
          final view = widget.game.view.value;
          bool on() => widget.enabled;
          return switch (widget.controls.value) {
            ControlScheme.halves => Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (e) {
                  if (on()) _halves(e);
                },
              ),
            ControlScheme.head => Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (e) {
                  if (on()) widget.game.tapBeside(e.localPosition);
                },
              ),
            ControlScheme.swipe => Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (e) {
                  if (on()) _swipeDown(e);
                },
                onPointerMove: _swipeMove,
                onPointerUp: _swipeEnd,
                onPointerCancel: _swipeEnd,
              ),
            ControlScheme.buttons => _Buttons(
                game: widget.game,
                map: view == SnakeView.map,
                enabled: widget.enabled,
              ),
            ControlScheme.joystick =>
              _Joystick(game: widget.game, enabled: widget.enabled),
          };
  }
}

/// Джойстик под пальцем: где коснулся — там его центр, куда отвёл палец —
/// туда и ползёт (по экрану, через камеру: на карте — стороны поля, в
/// остальных видах влево/вправо — поворот). Палец можно не отрывать: увёл
/// в другую сторону — новый поворот. Отличие от свайпа — центр не
/// переезжает за пальцем, направление всегда считается от него.
class _Joystick extends StatefulWidget {
  const _Joystick({required this.game, required this.enabled});
  final SnakeGame game;
  final bool enabled;

  @override
  State<_Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<_Joystick> {
  Offset? _base, _knob;

  /// Палец джойстика: второй палец его не перехватывает.
  int? _pointer;

  /// Последняя сторона, отданная игре: пока палец в той же стороне, игру
  /// не дёргаем.
  Offset? _sent;

  void _move(Offset at, double radius) {
    final base = _base;
    if (base == null) return;
    var d = at - base;
    if (d.distance > radius) d = d / d.distance * radius;
    setState(() => _knob = base + d);
    // Мёртвая зона — чтобы касание без движения не поворачивало.
    if (!widget.enabled || d.distance < radius * 0.35) return;
    final side = d.dx.abs() > d.dy.abs()
        ? Offset(d.dx.sign, 0)
        : Offset(0, d.dy.sign);
    if (side == _sent) return;
    _sent = side;
    widget.game.steerScreen(side);
  }

  void _end() => setState(() {
        _base = _knob = _sent = null;
        _pointer = null;
      });

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    final r = 56 * k;
    final base = _base, knob = _knob;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        if (_pointer != null) return;
        setState(() {
          _pointer = e.pointer;
          _base = _knob = e.localPosition;
          _sent = null;
        });
      },
      onPointerMove: (e) {
        if (e.pointer == _pointer) _move(e.localPosition, r);
      },
      onPointerUp: (e) {
        if (e.pointer == _pointer) _end();
      },
      onPointerCancel: (e) {
        if (e.pointer == _pointer) _end();
      },
      child: Stack(children: [
        if (base != null && knob != null) ...[
          Positioned(
            key: const ValueKey('joystick'),
            left: base.dx - r,
            top: base.dy - r,
            child: Container(
              width: r * 2,
              height: r * 2,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0x40FFFFFF),
                border: Border.all(color: const Color(0xB3FFFFFF), width: 3),
              ),
            ),
          ),
          Positioned(
            left: knob.dx - r * 0.45,
            top: knob.dy - r * 0.45,
            child: Container(
              width: r * 0.9,
              height: r * 0.9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF8ED2FF), Color(0xFF3F92F2)],
                ),
                border: Border.all(color: const Color(0xFF10306A), width: 3),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

/// Кнопки управления в нижних углах. На карте — крестовина из четырёх
/// стрелок справа (стороны экрана), в остальных видах — поворот налево
/// слева и направо справа: «вверх» там — это «прямо», а «вниз» — разворот,
/// которого нет.
class _Buttons extends StatelessWidget {
  const _Buttons({required this.game, required this.map, required this.enabled});
  final SnakeGame game;
  final bool map;
  final bool enabled;

  /// Кнопка срабатывает при касании, а не при отпускании: в змейке
  /// десятая доля секунды — это клетка.
  Widget _key(String name, IconData icon, double size, VoidCallback act) =>
      Listener(
        key: ValueKey(name),
        onPointerDown: (_) {
          if (enabled) act();
        },
        child: ChunkyIconButton(icon: icon, onTap: () {}, size: size),
      );

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    // На планшете масштаб интерфейса 1.6, и кнопка в 96 точек (~15 мм)
    // выходила с ладонь, а крестовина — в четверть экрана, налезая на
    // поле. Палец тот же — кнопке хватает ~12 мм.
    final b = math.min(60 * k, 76.0), gap = 6 * k, pad = 18 * k;
    if (!map) {
      return Stack(children: [
        Positioned(
          left: pad,
          bottom: pad,
          child: _key('left', Icons.turn_left_rounded, b * 1.15, game.turnLeft),
        ),
        Positioned(
          right: pad,
          bottom: pad,
          child:
              _key('right', Icons.turn_right_rounded, b * 1.15, game.turnRight),
        ),
      ]);
    }
    Widget arrow(String name, IconData icon, Offset dir) =>
        _key(name, icon, b, () => game.steerScreen(dir));
    return Stack(children: [
      Positioned(
        right: pad,
        bottom: pad,
        width: b * 3 + gap * 2,
        height: b * 3 + gap * 2,
        child: Stack(children: [
          Positioned(
              left: b + gap,
              top: 0,
              child: arrow('up', Icons.arrow_upward_rounded, const Offset(0, -1))),
          Positioned(
              left: 0,
              top: b + gap,
              child: arrow('left', Icons.arrow_back_rounded, const Offset(-1, 0))),
          Positioned(
              right: 0,
              top: b + gap,
              child: arrow(
                  'right', Icons.arrow_forward_rounded, const Offset(1, 0))),
          Positioned(
              left: b + gap,
              bottom: 0,
              child: arrow(
                  'down', Icons.arrow_downward_rounded, const Offset(0, 1))),
        ]),
      ),
    ]);
  }
}

/// Подсказка видна, пока партия ждёт старта, и [_FadingHint.hold] после —
/// дальше плавно уходит (новая партия — снова видна).
class _FadingHint extends StatefulWidget {
  const _FadingHint({required this.waiting, required this.child});
  final bool waiting;
  final Widget child;

  static const hold = Duration(seconds: 4);

  @override
  State<_FadingHint> createState() => _FadingHintState();
}

class _FadingHintState extends State<_FadingHint> {
  bool _shown = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(_FadingHint old) {
    super.didUpdateWidget(old);
    if (old.waiting != widget.waiting) _arm();
  }

  void _arm() {
    _timer?.cancel();
    _shown = true;
    if (widget.waiting) return;
    _timer = Timer(_FadingHint.hold, () {
      if (mounted) setState(() => _shown = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        opacity: _shown ? 1 : 0,
        duration: const Duration(milliseconds: 600),
        child: widget.child,
      );
}

/// «Коснись экрана — поехали!» — пока партия ждёт старта; мягко дышит.
class _StartPrompt extends StatefulWidget {
  const _StartPrompt();

  @override
  State<_StartPrompt> createState() => _StartPromptState();
}

class _StartPromptState extends State<_StartPrompt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    // Выше середины: змейка стоит в центре поля, и надпись не должна её
    // закрывать.
    return Align(
      alignment: const Alignment(0, -0.42),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) => Transform.scale(
            scale: 1 + 0.05 * Curves.easeInOut.transform(_c.value),
            child: child),
        child: Text(
          _desktop ? 'Нажми стрелку — поехали!' : 'Коснись экрана — поехали!',
          textAlign: TextAlign.center,
          style: gameText(30 * k),
        ),
      ),
    );
  }
}

/// Подсказка по управлению внизу — кремовая плашка: под способ управления
/// и вид. На компьютере — про клавиши (мышью играют реже).
class _HintBar extends StatelessWidget {
  const _HintBar({required this.view});
  final ValueListenable<SnakeView> view;

  static String text(ControlScheme scheme, SnakeView view, bool desktop) {
    final map = view == SnakeView.map;
    if (desktop) {
      return map
          ? 'Стрелки или WASD — куда ползти   ·   V — вид   ·   P — пауза'
          : '←/→ или A/D — поворот   ·   V — вид   ·   P — пауза';
    }
    return switch (scheme) {
      ControlScheme.halves => 'Тап слева / справа — змейка повернёт от себя',
      ControlScheme.head => map
          ? 'Тап левее, правее, выше или ниже головы — туда и поползёт'
          : 'Тап слева / справа от головы — поворот',
      ControlScheme.swipe => 'Свайп — куда ползти',
      ControlScheme.buttons =>
        map ? 'Стрелки справа — куда ползти' : 'Кнопки внизу — поворот',
      ControlScheme.joystick => map
          ? 'Веди палец — змейка ползёт туда'
          : 'Веди палец влево / вправо — поворот',
    };
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([view, gControls]),
        builder: (context, _) => _bar(context, text(gControls.value, view.value, _desktop)),
      );

  Widget _bar(BuildContext context, String line) {
    final k = context.ui.s;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16 * k, vertical: 8 * k),
      decoration: BoxDecoration(
        color: const Color(0xE6FFF7E6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kOutline, width: 2),
      ),
      child: Text(
        line,
        style: rubik(12.5 * k, weight: 700, color: kInk),
      ),
    );
  }
}

/// Затемнение под диалогом: тапы в игру не проходят.
const Color _kScrim = Color(0x8C0B2A4A);

/// Диалог паузы: затемнение (тап по фону — продолжить), выбор вида камеры и
/// кнопки Меню / Заново / Продолжить.
class PausePanel extends StatelessWidget {
  const PausePanel({super.key, required this.game});
  final SnakeGame game;

  static const List<(SnakeView, IconData, String)> _kViews = [
    (SnakeView.thirdPerson, Icons.videocam_rounded, 'От 3-го лица'),
    (SnakeView.map, Icons.map_rounded, 'Вся карта сверху'),
    (SnakeView.topDown, Icons.grid_view_rounded, 'Сверху (2.5D)'),
  ];

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final k = ui.s;
    final views = ValueListenableBuilder<SnakeView>(
      valueListenable: game.view,
      builder: (context, v, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final o in _kViews)
            Padding(
              padding: EdgeInsets.only(bottom: 8 * k),
              child: ChoiceTile(
                icon: o.$2,
                label: o.$3,
                selected: v == o.$1,
                onTap: () => game.setView(o.$1),
              ),
            ),
        ],
      ),
    );
    final buttons = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChunkyButton(
          label: 'Продолжить',
          icon: Icons.play_arrow_rounded,
          tone: Tone.gold,
          height: 58 * k,
          onTap: game.togglePause,
        ),
        SizedBox(height: 10 * k),
        Row(
          children: [
            Expanded(
              child: ChunkyButton(
                label: 'Меню',
                icon: Icons.home_rounded,
                tone: Tone.blue,
                height: 50 * k,
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ),
            SizedBox(width: 10 * k),
            Expanded(
              child: ChunkyButton(
                label: 'Заново',
                icon: Icons.refresh_rounded,
                tone: Tone.green,
                height: 50 * k,
                onTap: game.restart, // _resetGame снимает паузу сам
              ),
            ),
          ],
        ),
      ],
    );
    final label = Text('Вид камеры',
        textAlign: TextAlign.center,
        style: rubik(14 * k, weight: 800, color: kInkMuted));
    return Positioned.fill(
      // Барьер: гасит тапы-повороты; тап мимо панели — продолжить игру.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: game.togglePause,
        child: Container(
          color: _kScrim,
          alignment: Alignment.center,
          // Прокрутка, а не жёсткая колонка: на низком экране панель
          // занимает столько, сколько есть, и при нехватке прокручивается.
          child: SingleChildScrollView(
            padding: EdgeInsets.all(20 * k),
            // Тапы ПО панели не должны закрывать диалог.
            child: GestureDetector(
              onTap: () {},
              // Низкий экран (телефон в альбоме): виды и кнопки рядом —
              // в столбик панель не влезала бы по высоте.
              child: PopIn(child: ui.short
                  ? CartoonPanel(
                      title: 'ПАУЗА',
                      width: 620,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [label, SizedBox(height: 8 * k), views],
                            ),
                          ),
                          SizedBox(width: 16 * k),
                          Expanded(child: buttons),
                        ],
                      ),
                    )
                  : CartoonPanel(
                      title: 'ПАУЗА',
                      width: 340,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          label,
                          SizedBox(height: 10 * k),
                          views,
                          SizedBox(height: 10 * k),
                          buttons,
                        ],
                      ),
                    )),
            ),
          ),
        ),
      ),
    );
  }
}

/// Итог партии: счёт крупно и две кнопки. Общий для проигрыша и победы.
///
/// Счёт набегает с нуля (на конце — короткий «тык»), побитый рекорд
/// называется лентой и кубком.
class _ResultPanel extends StatelessWidget {
  const _ResultPanel({
    required this.game,
    required this.title,
    required this.ribbon,
    required this.message,
    required this.again,
    this.record = false,
  });
  final SnakeGame game;
  final String title;
  final Tone ribbon;
  final String message;
  final String again;

  /// Партия побила рекорд поля.
  final bool record;

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    final score = game.score.value;
    return CartoonPanel(
      title: title,
      ribbon: ribbon,
      width: 330,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(message,
              textAlign: TextAlign.center,
              style: rubik(15 * k, weight: 700, color: kInkMuted)),
          SizedBox(height: 6 * k),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (record) ...[
                _Trophy(size: 34 * k),
                SizedBox(width: 8 * k),
              ],
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: score.toDouble()),
                // Набегает тем дольше, чем больше счёт, но не тянется.
                duration: Duration(
                    milliseconds: (score * 45).clamp(0, 700).toInt()),
                curve: Curves.easeOut,
                builder: (context, v, _) => Text(
                  'Счёт: ${v.round()}',
                  textAlign: TextAlign.center,
                  style: gameText(34 * k, color: const Color(0xFFFFE27A)),
                ),
              ),
            ],
          ),
          // Первая партия на поле — рекорд «был ноль», писать это незачем.
          if (record && game.roundBest > 0)
            Text(
              'Прошлый рекорд: ${game.roundBest}',
              textAlign: TextAlign.center,
              style: rubik(13 * k, weight: 700, color: kInkMuted),
            ),
          SizedBox(height: 14 * k),
          Row(
            children: [
              Expanded(
                child: ChunkyButton(
                  label: 'Меню',
                  icon: Icons.home_rounded,
                  tone: Tone.blue,
                  height: 54 * k,
                  fontSize: 17 * k,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
              SizedBox(width: 10 * k),
              Expanded(
                child: ChunkyButton(
                  label: again,
                  icon: Icons.refresh_rounded,
                  tone: Tone.gold,
                  height: 54 * k,
                  fontSize: 17 * k,
                  onTap: game.restart,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

}

/// Кубок рекорда: покачивается.
class _Trophy extends StatefulWidget {
  const _Trophy({required this.size});
  final double size;

  @override
  State<_Trophy> createState() => _TrophyState();
}

class _TrophyState extends State<_Trophy> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: Tween(begin: -0.03, end: 0.03)
            .animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
        child: Icon(Icons.emoji_events_rounded,
            size: widget.size,
            color: const Color(0xFFFFB524),
            shadows: const [
              Shadow(color: Color(0xFF6B3A0E), offset: Offset(0, 2)),
            ]),
      );
}

/// Проигрыш. Окно выходит не сразу: сперва игрок ВИДИТ удар — голова
/// касается куста, экран вздрагивает, над головой кружат звёздочки, — и
/// только потом, под грустную мелодию (или фанфару рекорда), выпрыгивает
/// итог.
class GameOverPanel extends StatefulWidget {
  const GameOverPanel({super.key, required this.game});
  final SnakeGame game;

  /// Сколько звёздочки кружат одни, до окна.
  static const Duration afterCrash = Duration(milliseconds: 950);

  /// Если удара не случилось (кадры не идут), окно всё равно выйдет.
  static const Duration fallback = Duration(milliseconds: 2200);

  @override
  State<GameOverPanel> createState() => _GameOverPanelState();
}

class _GameOverPanelState extends State<GameOverPanel> {
  Timer? _timer;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    // Конец партии — счёт в рекорды поля (сохраняется между запусками).
    recordScore(widget.game.classicSize, widget.game.score.value);
    widget.game.crash.addListener(_onCrash);
    _timer = Timer(GameOverPanel.fallback, _show);
    _onCrash();
  }

  void _onCrash() {
    if (widget.game.crash.value == null || _shown) return;
    _timer?.cancel();
    _timer = Timer(GameOverPanel.afterCrash, _show);
  }

  void _show() {
    if (!mounted || _shown) return;
    playUi(widget.game.newRecord ? Sfx.record : Sfx.lose);
    setState(() => _shown = true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.game.crash.removeListener(_onCrash);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return const SizedBox();
    final game = widget.game;
    final record = game.newRecord;
    // Панель СНИЗУ, а не по центру: голова змейки в центре кадра (камера следит
    // за ней), и центрированная панель закрывала бы место удара — игрок должен
    // ВИДЕТЬ, обо что ударился.
    return Align(
      alignment: const Alignment(0, 0.75),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: PopIn(
          child: _ResultPanel(
            game: game,
            title: record ? 'НОВЫЙ РЕКОРД!' : 'ИГРА ОКОНЧЕНА',
            ribbon: record ? Tone.gold : Tone.red,
            message: crashMessage(game.crash.value),
            again: 'Заново',
            record: record,
          ),
        ),
      ),
    );
  }
}

/// Что случилось — словами игрока.
@visibleForTesting
String crashMessage(CrashKind? kind) => switch (kind) {
      CrashKind.self => 'Змейка укусила себя!',
      CrashKind.obstacle => 'Бам! Прямо в камень!',
      _ => 'Бам! Прямо в кусты!',
    };

class _WinPanel extends StatefulWidget {
  const _WinPanel({required this.game});
  final SnakeGame game;

  @override
  State<_WinPanel> createState() => _WinPanelState();
}

class _WinPanelState extends State<_WinPanel> {
  @override
  void initState() {
    super.initState();
    recordScore(widget.game.classicSize, widget.game.score.value);
    playUi(Sfx.record);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kScrim,
      alignment: Alignment.center,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: PopIn(
          child: _ResultPanel(
            game: widget.game,
            title: 'ПОБЕДА!',
            ribbon: Tone.gold,
            message: 'Ты заполнил всё поле!',
            again: 'Ещё раз',
            record: widget.game.newRecord,
          ),
        ),
      ),
    );
  }
}

// ── Удар: тряска, вспышка, звёздочки ─────────────────────────────────────────

/// Экран вздрагивает в миг удара: короткая затухающая тряска с лёгким
/// приближением (иначе по краям мелькал бы фон под миром).
class CrashShake extends StatefulWidget {
  const CrashShake({super.key, required this.game, required this.child});
  final SnakeGame game;
  final Widget child;

  @override
  State<CrashShake> createState() => _CrashShakeState();
}

class _CrashShakeState extends State<CrashShake> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void initState() {
    super.initState();
    widget.game.crash.addListener(_onCrash);
  }

  void _onCrash() {
    if (widget.game.crash.value != null) _c.forward(from: 0);
  }

  @override
  void dispose() {
    widget.game.crash.removeListener(_onCrash);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      // Обёртки — ВСЕГДА, и в покое тоже (нулевой сдвиг): сними их после
      // тряски — и вид движка сменил бы место в дереве, Flutter снял бы его
      // и поставил заново, а снятие выключает движок насовсем. Так и было:
      // в миг удара мир исчезал, оставался голый фон.
      builder: (context, child) {
        final shaking = _c.isAnimating;
        final t = _c.value * 0.42;
        final a = shaking ? 9 * k * math.exp(-t * 9) : 0.0;
        return Transform.translate(
          offset: Offset(a * math.sin(t * 70), a * 0.7 * math.cos(t * 53)),
          child: Transform.scale(
              scale: shaking ? 1 + 0.03 * math.exp(-t * 9) : 1.0,
              child: child),
        );
      },
    );
  }
}

/// Поверх мира у головы: вспышка и «БАМ!» в миг удара, потом — ретро-
/// звёздочки, кружащие над головой, пока не начнётся новая партия.
class _CrashFx extends StatefulWidget {
  const _CrashFx({required this.game});
  final SnakeGame game;

  @override
  State<_CrashFx> createState() => _CrashFxState();
}

class _CrashFxState extends State<_CrashFx> with SingleTickerProviderStateMixin {
  // НЕ `late final … = createTicker(…)`: такой создаётся при первом чтении,
  // а в партии без удара первым читал бы dispose — на снятом дереве, где
  // createTicker падает. Тикер заводит первый удар.
  Ticker? _ticker;
  Duration? _start;
  double _age = 0;

  @override
  void initState() {
    super.initState();
    widget.game.crash.addListener(_onCrash);
  }

  void _onCrash() {
    if (widget.game.crash.value != null) {
      _start = null;
      _age = 0;
      final t = _ticker ??= createTicker(_tick);
      if (!t.isActive) t.start();
    } else {
      _ticker?.stop();
      setState(() => _age = 0);
    }
  }

  void _tick(Duration now) {
    final s = _start ??= now;
    setState(() => _age = (now - s).inMicroseconds / 1e6);
  }

  @override
  void dispose() {
    widget.game.crash.removeListener(_onCrash);
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.game.crash.value;
    if (kind == null) return const SizedBox();
    final head = widget.game.headOnScreen();
    if (head == null) return const SizedBox();
    return CustomPaint(
      painter: CrashPainter(
        head: head,
        age: _age,
        scale: context.ui.s,
        word: kind == CrashKind.self ? 'ОЙ!' : 'БАМ!',
      ),
    );
  }
}

/// Рисунок удара (см. [_CrashFx]); открыт для проверок.
@visibleForTesting
class CrashPainter extends CustomPainter {
  CrashPainter({
    required this.head,
    required this.age,
    required this.scale,
    required this.word,
  });

  /// Голова на экране.
  final Offset head;

  /// Секунд с удара.
  final double age;
  final double scale;
  final String word;

  /// Звёздочек на орбите.
  static const int stars = 5;

  /// Оборотов в секунду.
  static const double spin = 1.15;

  /// Центр орбиты звёздочек: над головой (у самого верха экрана — не выше
  /// края, чтобы звёздочки не уходили за экран).
  Offset get orbitCenter =>
      Offset(head.dx, math.max(head.dy - 34 * scale, 14 * scale));

  /// Где «БАМ!»: над головой сбоку, а если там нет места (удар о верхний
  /// край карты) — под головой.
  Offset wordAt(double age) {
    final rise = 10 * scale * (age / 0.9).clamp(0.0, 1.0);
    final above = head.dy - 58 * scale - rise;
    final y = above > 20 * scale ? above : head.dy + 46 * scale + rise;
    return Offset(head.dx + 26 * scale, y);
  }

  /// Где звёздочка [i] сейчас и насколько она «впереди» (0 — сзади, 1 —
  /// спереди): орбита — эллипс, передние ниже и крупнее.
  (Offset, double) star(int i) {
    final a = age * spin * 2 * math.pi + i * 2 * math.pi / stars;
    final p = orbitCenter +
        Offset(math.cos(a) * 30 * scale, math.sin(a) * 9 * scale);
    return (p, (math.sin(a) + 1) / 2);
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Вспышка на весь экран — первые доли секунды.
    final flash = 1 - age / 0.12;
    if (flash > 0) {
      canvas.drawRect(Offset.zero & size,
          Paint()..color = Colors.white.withValues(alpha: 0.28 * flash));
    }
    _burst(canvas);
    // Звёздочки: сначала задние, потом передние.
    final appear = ((age - 0.06) / 0.18).clamp(0.0, 1.0);
    if (appear > 0) {
      final order = List.generate(stars, star)
        ..sort((a, b) => a.$2.compareTo(b.$2));
      for (final (p, depth) in order) {
        final twinkle = 0.85 + 0.15 * math.sin(age * 14 + p.dx);
        _star(canvas, p, (7 + 4 * depth) * scale * appear * twinkle,
            0.55 + 0.45 * depth);
      }
    }
    _word(canvas);
  }

  /// Колючая «звезда удара» у носа: раскрывается и гаснет.
  void _burst(Canvas canvas) {
    final u = age / 0.32;
    if (u >= 1) return;
    final r = (18 + 30 * Curves.easeOut.transform(u)) * scale;
    final fade = 1 - u;
    final path = Path();
    const spikes = 10;
    for (var i = 0; i < spikes * 2; i++) {
      final a = i * math.pi / spikes - math.pi / 2;
      final rr = i.isEven ? r : r * 0.55;
      final p = head + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(
        path, Paint()..color = const Color(0xFFFFF4C2).withValues(alpha: fade));
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 * scale
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFF6B3A0E).withValues(alpha: fade));
  }

  void _star(Canvas canvas, Offset c, double r, double light) {
    if (r <= 0.5) return;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = i * math.pi / 5 - math.pi / 2 + age * 3;
      final rr = i.isEven ? r : r * 0.45;
      final p = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    final fill = Color.lerp(const Color(0xFFE0A21A), const Color(0xFFFFE27A), light)!;
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 * scale
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFF6B3A0E));
  }

  /// «БАМ!» — выпрыгивает над головой сбоку и тает.
  void _word(Canvas canvas) {
    final u = age / 0.9;
    if (u >= 1) return;
    final pop = Curves.elasticOut.transform((age / 0.35).clamp(0.0, 1.0));
    final fade = u < 0.7 ? 1.0 : 1 - (u - 0.7) / 0.3;
    final tp = TextPainter(
      text: TextSpan(
          text: word,
          style: gameText(22 * scale,
              color: const Color(0xFFFFE27A), outline: const Color(0xFF6B3A0E))),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    final at = wordAt(age);
    canvas.translate(at.dx, at.dy);
    canvas.rotate(-0.18);
    canvas.scale(0.4 + 0.6 * pop);
    canvas.saveLayer(null, Paint()..color = Colors.white.withValues(alpha: fade));
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(CrashPainter old) =>
      old.age != age || old.head != head || old.word != word;
}

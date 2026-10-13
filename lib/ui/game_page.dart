import 'package:flutter/foundation.dart'
    show ValueListenable, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:tiny3d/engine/engine_view.dart';

import '../game/snake_game.dart';
import '../models/cell.dart';
import '../models/snake_view.dart';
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
  );

  // Обучалка управлению показывается один раз (первый запуск). Пока она на
  // экране, змейка «заморожена» (game.hold), чтобы игрок спокойно прочитал.
  late bool _showTutorial = !gTutorialSeen;

  @override
  void initState() {
    super.initState();
    if (_showTutorial) _game.hold = true;
  }

  void _dismissTutorial() {
    markTutorialSeen();
    _game.hold = false;
    setState(() => _showTutorial = false);
  }

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    return Scaffold(
      backgroundColor: kBg,
      body: Stack(
        children: [
          Positioned.fill(child: Engine3DView(engine: _game)),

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
                  ),
                ),
              ),
            ),
          ),

          // Подсказка по управлению (снизу). Под диалогами и обучалкой её
          // нет: на низком экране она выглядывала из-под их кнопок.
          if (!_showTutorial)
            ListenableBuilder(
              listenable: Listenable.merge(
                  [_game.pausedListenable, _game.gameOver, _game.won]),
              builder: (context, _) => _game.pausedListenable.value ||
                      _game.gameOver.value ||
                      _game.won.value
                  ? const SizedBox()
                  : SafeArea(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: EdgeInsets.only(bottom: 12 * k),
                          child: _HintBar(view: _game.view),
                        ),
                      ),
                    ),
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
                over ? _GameOverPanel(game: _game) : const SizedBox(),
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
              swipe: _game.view.value == SnakeView.map,
            ),
        ],
      ),
    );
  }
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

/// Слой управления под интерфейсом партии.
///
/// В видах, где камера едет за змейкой, — руль: тап по левой половине
/// экрана — поворот налево, по правой — направо (относительно головы).
/// На карте экран неподвижен, и руль путал бы: змейка ползёт вниз, а её
/// «налево» — вправо на экране. Там — свайп: куда провёл пальцем, туда и
/// ползёт. Длинный свайп «углом» (вправо, потом вниз) — два поворота.
class ControlLayer extends StatefulWidget {
  const ControlLayer({super.key, required this.game, this.enabled = true});
  final SnakeGame game;
  final bool enabled;

  @override
  State<ControlLayer> createState() => _ControlLayerState();
}

class _ControlLayerState extends State<ControlLayer> {
  Offset? _from;

  void _tap(TapDownDetails d) {
    if (!widget.enabled) return;
    final w = context.size?.width ?? MediaQuery.sizeOf(context).width;
    if (d.localPosition.dx < w / 2) {
      widget.game.turnLeft();
    } else {
      widget.game.turnRight();
    }
  }

  void _pan(Offset at) {
    final from = _from;
    if (from == null || !widget.enabled) return;
    final d = at - from;
    // Порог — чтобы дрожь пальца не считалась свайпом.
    if (d.distance < 22 * context.ui.s) return;
    widget.game.steer(d.dx.abs() > d.dy.abs()
        ? Cell(d.dx > 0 ? 1 : -1, 0)
        : Cell(0, d.dy > 0 ? 1 : -1));
    // Дальше считаем от этой точки: палец, ведущий «углом», даст и второй
    // поворот.
    _from = at;
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SnakeView>(
        valueListenable: widget.game.view,
        builder: (context, v, _) => v == SnakeView.map
            ? GestureDetector(
                behavior: HitTestBehavior.translucent,
                onPanStart: (d) => _from = d.localPosition,
                onPanUpdate: (d) => _pan(d.localPosition),
                onPanEnd: (_) => _from = null,
                onPanCancel: () => _from = null,
              )
            : GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTapDown: _tap,
              ),
      );
}

/// Подсказка по управлению внизу — кремовая плашка.
class _HintBar extends StatelessWidget {
  const _HintBar({required this.view});
  final ValueListenable<SnakeView> view;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SnakeView>(
        valueListenable: view,
        builder: (context, v, _) => _bar(context, v == SnakeView.map),
      );

  Widget _bar(BuildContext context, bool map) {
    final k = context.ui.s;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16 * k, vertical: 8 * k),
      decoration: BoxDecoration(
        color: const Color(0xE6FFF7E6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kOutline, width: 2),
      ),
      child: Text(
        // Клавиши — только там, где есть клавиатура; на телефоне строка не
        // переносилась бы на две ради ненужного.
        switch ((map, _desktop)) {
          (true, true) =>
            'Свайп или стрелки — куда ползти   ·   V — вид   ·   P — пауза',
          (true, false) => 'Свайп — куда ползти',
          (false, true) => 'Тап или ←/→ — поворот   ·   V — вид   ·   P — пауза',
          (false, false) => 'Тап слева / справа — поворот',
        },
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
              child: ui.short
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
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Итог партии: счёт крупно и две кнопки. Общий для проигрыша и победы.
class _ResultPanel extends StatelessWidget {
  const _ResultPanel({
    required this.game,
    required this.title,
    required this.ribbon,
    required this.message,
    required this.again,
  });
  final SnakeGame game;
  final String title;
  final Tone ribbon;
  final String message;
  final String again;

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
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
          ValueListenableBuilder<int>(
            valueListenable: game.score,
            builder: (context, s, _) => Text(
              'Счёт: $s',
              textAlign: TextAlign.center,
              style: gameText(34 * k, color: const Color(0xFFFFE27A)),
            ),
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

class _GameOverPanel extends StatelessWidget {
  const _GameOverPanel({required this.game});
  final SnakeGame game;

  @override
  Widget build(BuildContext context) {
    // Панель СНИЗУ, а не по центру: голова змейки в центре кадра (камера следит
    // за ней), и центрированная панель закрывала бы место удара — игрок должен
    // ВИДЕТЬ, обо что ударился.
    return Align(
      alignment: const Alignment(0, 0.75),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: _ResultPanel(
          game: game,
          title: 'ИГРА ОКОНЧЕНА',
          ribbon: Tone.red,
          message: 'Змейка врезалась!',
          again: 'Заново',
        ),
      ),
    );
  }
}

class _WinPanel extends StatelessWidget {
  const _WinPanel({required this.game});
  final SnakeGame game;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kScrim,
      alignment: Alignment.center,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: _ResultPanel(
          game: game,
          title: 'ПОБЕДА!',
          ribbon: Tone.gold,
          message: 'Ты заполнил всё поле!',
          again: 'Ещё раз',
        ),
      ),
    );
  }
}

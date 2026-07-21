import 'package:flutter/material.dart';
import 'package:tiny3d/engine/engine_view.dart';

import '../game/snake_game.dart';
import '../models/level.dart';
import '../state/settings_store.dart';
import '../theme.dart';
import 'control_tutorial.dart';
import 'widgets.dart';

class GamePage extends StatefulWidget {
  const GamePage({super.key, this.level});

  /// Уровень режима «Уровни»; null — классика.
  final SnakeLevel? level;

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  // Каждая партия создаётся с текущими настройками: расцветка + вид камеры,
  // плюс уровень (если выбран режим «Уровни»).
  late final SnakeGame _game = SnakeGame(
      skin: currentSkin(), view: gView.value, level: widget.level);

  // Обучалка управлению показывается один раз (первый запуск). Пока она на
  // экране, змейка «заморожена» (game.hold), чтобы игрок спокойно прочитал.
  late bool _showTutorial = !gTutorialSeen;

  @override
  void initState() {
    super.initState();
    _game.won.addListener(_onWon);
    if (_showTutorial) _game.hold = true;
  }

  @override
  void dispose() {
    _game.won.removeListener(_onWon);
    super.dispose();
  }

  // Уровень пройден — двигаем прогресс (сохранится в prefs автоматически).
  void _onWon() {
    final lvl = widget.level;
    if (_game.won.value && lvl != null &&
        gLevelProgress.value < lvl.index + 1) {
      gLevelProgress.value = lvl.index + 1;
    }
  }

  void _dismissTutorial() {
    markTutorialSeen();
    _game.hold = false;
    setState(() => _showTutorial = false);
  }

  // Тап по левой/правой половине экрана — поворот влево/вправо.
  void _onTapTurn(TapDownDetails d) {
    if (_showTutorial) return;
    final w = MediaQuery.of(context).size.width;
    if (d.globalPosition.dx < w / 2) {
      _game.turnLeft();
    } else {
      _game.turnRight();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      body: Stack(
        children: [
          Positioned.fill(child: Engine3DView(engine: _game)),

          // Управление тапом: левая половина — поворот влево, правая — вправо.
          // Слой ПОД кнопками HUD (те перехватывают свои области первыми).
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTapDown: _onTapTurn,
            ),
          ),

          // Меню + счёт (сверху слева).
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _IconBtn(
                      icon: Icons.home_rounded,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 8),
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
                padding: const EdgeInsets.all(14),
                child: ValueListenableBuilder<bool>(
                  valueListenable: _game.paused,
                  builder: (context, p, _) => _IconBtn(
                    icon: p ? Icons.play_arrow : Icons.pause,
                    onTap: _game.togglePause,
                  ),
                ),
              ),
            ),
          ),

          // Подсказка по управлению (снизу).
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _HintBar(),
              ),
            ),
          ),

          // Пауза.
          ValueListenableBuilder<bool>(
            valueListenable: _game.paused,
            builder: (context, paused, _) =>
                paused ? const _CenterBadge(text: 'ПАУЗА') : const SizedBox(),
          ),

          // Проигрыш.
          ValueListenableBuilder<bool>(
            valueListenable: _game.gameOver,
            builder: (context, over, _) =>
                over ? _GameOverPanel(game: _game) : const SizedBox(),
          ),

          // Победа (классика: поле заполнено; уровни: цель достигнута).
          ValueListenableBuilder<bool>(
            valueListenable: _game.won,
            builder: (context, win, _) {
              if (!win) return const SizedBox();
              final lvl = widget.level;
              final hasNext =
                  lvl != null && lvl.index + 1 < kLevels.length;
              return _WinPanel(
                game: _game,
                level: lvl,
                onNext: hasNext
                    ? () => Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                            builder: (_) =>
                                GamePage(level: kLevels[lvl.index + 1])))
                    : null,
              );
            },
          ),

          // Обучалка управлению (только первый запуск).
          if (_showTutorial)
            ControlTutorial(onDismiss: _dismissTutorial),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: kPanel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kPanelBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.circle, color: Color(0xFF57D96B), size: 14),
          const SizedBox(width: 8),
          ValueListenableBuilder<int>(
            valueListenable: game.score,
            builder: (context, s, _) => Text(
              '$s',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          // В режиме уровней показываем цель: «7 / 12».
          if (game.level != null)
            Text(
              ' / ${game.level!.targetScore}',
              style: const TextStyle(color: Color(0xFF9FB6C6), fontSize: 16),
            ),
          const SizedBox(width: 16),
          const Text('рекорд',
              style: TextStyle(color: Color(0xFF7F9BB0), fontSize: 12)),
          const SizedBox(width: 6),
          ValueListenableBuilder<int>(
            valueListenable: game.best,
            builder: (context, b, _) => Text(
              '$b',
              style: const TextStyle(
                color: Color(0xFFB6FF6A),
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IconBtn extends StatelessWidget {
  const _IconBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: kPanel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kPanelBorder),
        ),
        child: Icon(icon, color: kAccent, size: 22),
      ),
    );
  }
}

/// Обучалка управлению (первый запуск): экран делится на две половины,
/// анимированная рука поочерёдно «тапает» слева и справа, показывая, что
/// нажатие по левой половине поворачивает влево, по правой — вправо.
class _HintBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xB00A1622),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Text(
        'Тап слева/справа — поворот    ·    ←/→ · A/D    ·    '
        'V — вид    ·    P — пауза',
        style: TextStyle(color: Color(0xFFCADCE8), fontSize: 12.5),
      ),
    );
  }
}

class _CenterBadge extends StatelessWidget {
  const _CenterBadge({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
        decoration: BoxDecoration(
          color: kPanel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x5537E0C8)),
        ),
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 30,
            fontWeight: FontWeight.w800,
            letterSpacing: 4,
          ),
        ),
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
      alignment: const Alignment(0, 0.62),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 28),
        decoration: BoxDecoration(
          color: const Color(0xE60C1E2A),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0x55F0463C)),
          boxShadow: const [
            BoxShadow(color: Color(0x66000000), blurRadius: 30, spreadRadius: 4),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'ИГРА ОКОНЧЕНА',
              style: TextStyle(
                color: Color(0xFFF0463C),
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 12),
            ValueListenableBuilder<int>(
              valueListenable: game.score,
              builder: (context, s, _) => Text(
                'Счёт: $s',
                style: const TextStyle(color: Colors.white, fontSize: 18),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PanelButton(
                  icon: Icons.home_rounded,
                  label: 'Меню',
                  primary: false,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 12),
                PanelButton(
                  icon: Icons.refresh,
                  label: 'Заново',
                  primary: true,
                  onTap: game.restart,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WinPanel extends StatelessWidget {
  const _WinPanel({required this.game, this.level, this.onNext});
  final SnakeGame game;

  /// Уровень (режим «Уровни»); null — классика.
  final SnakeLevel? level;

  /// Переход к следующему уровню (null — следующего нет или классика).
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final lvl = level;
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 28),
        decoration: BoxDecoration(
          color: const Color(0xE60C1E2A),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0x77B6FF6A)),
          boxShadow: const [
            BoxShadow(color: Color(0x66000000), blurRadius: 30, spreadRadius: 4),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              lvl != null ? 'УРОВЕНЬ ПРОЙДЕН!' : 'ПОБЕДА!',
              style: const TextStyle(
                color: Color(0xFFB6FF6A),
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: 3,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              lvl != null
                  ? '«${lvl.name}»: цель ${lvl.targetScore} достигнута!'
                  : 'Ты заполнил всё поле!',
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                PanelButton(
                  icon: Icons.home_rounded,
                  label: 'Меню',
                  primary: false,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                PanelButton(
                  icon: Icons.refresh,
                  label: 'Ещё раз',
                  primary: onNext == null,
                  onTap: game.restart,
                ),
                if (onNext != null)
                  PanelButton(
                    icon: Icons.arrow_forward_rounded,
                    label: 'Дальше',
                    primary: true,
                    onTap: onNext!,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}


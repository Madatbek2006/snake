import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/controls.dart';
import '../theme.dart';
import 'responsive.dart';
import 'widgets.dart';

class ControlTutorial extends StatefulWidget {
  const ControlTutorial({
    super.key,
    required this.onDismiss,
    this.scheme = ControlScheme.halves,
    this.map = false,
  });
  final VoidCallback onDismiss;

  /// Способ управления, которому учим.
  final ControlScheme scheme;

  /// Вид «карта»: экран неподвижен, стороны — стороны поля.
  final bool map;

  @override
  State<ControlTutorial> createState() => _ControlTutorialState();
}

/// Что сказать игроку про способ [s].
String _words(ControlScheme s, bool map) => switch (s) {
      ControlScheme.swipe => 'Проведи пальцем туда, куда ползти '
          'змейке: вверх, вниз, влево или вправо.',
      ControlScheme.head => map
          ? 'Тапни левее головы змейки — она поползёт влево, правее — '
              'вправо, выше — вверх, ниже — вниз.'
          : 'Тапни слева или справа от головы змейки — она повернёт туда.',
      ControlScheme.joystick => map
          ? 'Коснись экрана где угодно и веди палец — змейка поползёт туда.'
          : 'Коснись экрана где угодно и веди палец влево или вправо — '
              'змейка повернёт.',
      ControlScheme.buttons => map
          ? 'Жми стрелки справа внизу — змейка поползёт туда.'
          : 'Жми кнопки в нижних углах: левая — поворот налево, '
              'правая — направо.',
      _ => 'Нажимай на левую половину экрана — змейка повернёт налево от '
          'себя. На правую — направо от себя.',
    };

class _ControlTutorialState extends State<ControlTutorial>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final k = ui.s;
    return Positioned.fill(
      child: Container(
        color: const Color(0xCC0B2A4A),
        child: SafeArea(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final phase = _c.value;
              final onLeft = phase < 0.5; // активная половина
              final lp = (onLeft ? phase : phase - 0.5) * 2; // 0..1 внутри
              // «Нажатие» — короткий пульс в середине пребывания на стороне.
              final press =
                  (lp > 0.15 && lp < 0.5) ? math.sin((lp - 0.15) / 0.35 * math.pi) : 0.0;

              return LayoutBuilder(
                builder: (context, cons) {
                  final w = cons.maxWidth, h = cons.maxHeight;
                  final handX = (onLeft ? 0.30 : 0.70) * w;
                  final handY = h * 0.60 + press * 10;

                  return Stack(
                    children: [
                      if (widget.scheme == ControlScheme.swipe)
                        Positioned.fill(child: _SwipeDemo(phase: phase, k: k))
                      else if (widget.scheme == ControlScheme.head)
                        Positioned.fill(
                            child: _HeadDemo(phase: phase, k: k, map: widget.map))
                      else if (widget.scheme == ControlScheme.joystick)
                        Positioned.fill(
                            child: _JoystickDemo(
                                phase: phase, k: k, map: widget.map))
                      else if (widget.scheme == ControlScheme.buttons)
                        Positioned.fill(
                            child:
                                _ButtonsDemo(phase: phase, k: k, map: widget.map))
                      else ...[
                      // Две подсвеченные половины со стрелками поворота.
                      Row(
                        children: [
                          Expanded(
                            child: _TutorialHalf(
                              active: onLeft,
                              activity: onLeft ? press : 0,
                              icon: Icons.u_turn_left_rounded,
                              label: 'ВЛЕВО',
                              alignEnd: false,
                            ),
                          ),
                          Expanded(
                            child: _TutorialHalf(
                              active: !onLeft,
                              activity: !onLeft ? press : 0,
                              icon: Icons.u_turn_right_rounded,
                              label: 'ВПРАВО',
                              alignEnd: true,
                            ),
                          ),
                        ],
                      ),

                      // Разделитель по центру.
                      Align(
                        alignment: Alignment.center,
                        child: Container(width: 3, color: const Color(0x66FFFFFF)),
                      ),

                      // Волна-«тап» под рукой.
                      Positioned(
                        left: handX - 45 * k,
                        top: handY - 45 * k,
                        child: Opacity(
                          opacity: (press * 0.7).clamp(0.0, 1.0),
                          child: Container(
                            width: 90 * k,
                            height: 90 * k,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 4),
                            ),
                          ),
                        ),
                      ),

                      // Рука-указатель.
                      Positioned(
                        left: handX - 26 * k,
                        top: handY - 10 * k,
                        child: Transform.scale(
                          scale: 1.0 - press * 0.12,
                          child: Icon(Icons.touch_app_rounded,
                              color: Colors.white,
                              size: 64 * k,
                              shadows: const [
                                Shadow(color: kOutline, offset: Offset(2, 0)),
                                Shadow(color: kOutline, offset: Offset(-2, 0)),
                                Shadow(color: kOutline, offset: Offset(0, 2)),
                                Shadow(color: kOutline, offset: Offset(0, -2)),
                                Shadow(color: kOutline, offset: Offset(0, 5)),
                              ]),
                        ),
                      ),
                      ],

                      // Заголовок и пояснение сверху.
                      Align(
                        // Низкий экран: панель выше, чтобы не наезжала на
                        // стрелки половин.
                        alignment: Alignment(0, ui.short ? -0.92 : -0.66),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: CartoonPanel(
                            title: 'УПРАВЛЕНИЕ',
                            width: 360,
                            child: Text(
                              _words(widget.scheme, widget.map),
                              textAlign: TextAlign.center,
                              style: rubik(16 * k,
                                  weight: 700, color: kInk, height: 1.35),
                            ),
                          ),
                        ),
                      ),

                      // Кнопка «Понятно, играть!».
                      Align(
                        alignment: const Alignment(0, 0.88),
                        child: ChunkyButton(
                          icon: Icons.check_rounded,
                          label: 'Понятно, играть!',
                          tone: Tone.gold,
                          width: 300 * k,
                          height: 62 * k,
                          onTap: widget.onDismiss,
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Одна половина обучалки: подсветка + стрелка поворота + подпись.
class _TutorialHalf extends StatelessWidget {
  const _TutorialHalf({
    required this.active,
    required this.activity,
    required this.icon,
    required this.label,
    required this.alignEnd,
  });
  final bool active;
  final double activity; // 0..1 сила «нажатия»
  final IconData icon;
  final String label;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04 + activity * 0.16),
      ),
      child: Align(
        alignment: alignEnd ? const Alignment(0.4, -0.1) : const Alignment(-0.4, -0.1),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(
              opacity: active ? 1 : 0.45,
              child: Container(
                width: 92 * k,
                height: 92 * k,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF3F92F2),
                  border: Border.all(color: const Color(0xFF10306A), width: 4),
                  boxShadow: const [
                    BoxShadow(color: Color(0xFF2763BC), offset: Offset(0, 5)),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 56 * k),
              ),
            ),
            const SizedBox(height: 10),
            Opacity(
              opacity: active ? 1 : 0.5,
              child: Text(label, style: gameText(22 * k)),
            ),
          ],
        ),
      ),
    );
  }
}


/// Свайпы по очереди во все четыре стороны: рука ведёт от центра, за ней —
/// след, в конце следа — стрелка той стороны. По высоте ход короче: на
/// низком экране между плашкой и кнопкой места мало.
class _SwipeDemo extends StatelessWidget {
  const _SwipeDemo({required this.phase, required this.k});
  final double phase; // 0..1 — весь круг из четырёх свайпов
  final double k;

  static const _dirs = [
    (Offset(0, -1), Icons.arrow_upward_rounded),
    (Offset(1, 0), Icons.arrow_forward_rounded),
    (Offset(0, 1), Icons.arrow_downward_rounded),
    (Offset(-1, 0), Icons.arrow_back_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final i = (phase * 4).floor() % 4;
    final t = phase * 4 - (phase * 4).floor(); // 0..1 внутри свайпа
    final move = Curves.easeInOut.transform((t / 0.6).clamp(0.0, 1.0));
    final fade = t < 0.75 ? 1.0 : 1 - (t - 0.75) / 0.25;
    return LayoutBuilder(builder: (context, c) {
      final center = Offset(c.maxWidth / 2, c.maxHeight * 0.64);
      final (dir, icon) = _dirs[i];
      final reach = dir.dx != 0
          ? 150 * k
          : (90 * k).clamp(0.0, c.maxHeight * 0.1);
      final hand = center + dir * (reach * move);
      // Стрелка — за концом следа; у вертикальных свайпов — сбоку от него:
      // за концом её закрыли бы плашка сверху и кнопка снизу.
      final tip = dir.dx != 0
          ? center + dir * (reach + 44 * k)
          : center + Offset(84 * k, dir.dy * reach * 0.5);
      return Stack(children: [
        // След пальца.
        Positioned.fill(
          child: CustomPaint(painter: _Trail(center, hand, fade)),
        ),
        // Стрелка стороны — проявляется по ходу свайпа.
        Positioned(
          left: tip.dx - 28 * k,
          top: tip.dy - 28 * k,
          child: Opacity(
            opacity: move * fade,
            child: Container(
              width: 56 * k,
              height: 56 * k,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF3F92F2),
                border: Border.all(color: const Color(0xFF10306A), width: 3),
              ),
              child: Icon(icon, color: Colors.white, size: 36 * k),
            ),
          ),
        ),
        Positioned(
          left: hand.dx - 26 * k,
          top: hand.dy - 10 * k,
          child: Opacity(
            opacity: fade,
            child: Icon(Icons.touch_app_rounded,
                color: Colors.white,
                size: 64 * k,
                shadows: const [
                  Shadow(color: kOutline, offset: Offset(2, 0)),
                  Shadow(color: kOutline, offset: Offset(-2, 0)),
                  Shadow(color: kOutline, offset: Offset(0, 2)),
                  Shadow(color: kOutline, offset: Offset(0, -2)),
                  Shadow(color: kOutline, offset: Offset(0, 5)),
                ]),
          ),
        ),
      ]);
    });
  }
}

class _Trail extends CustomPainter {
  const _Trail(this.from, this.to, this.alpha);
  final Offset from, to;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    if ((to - from).distance < 1) return;
    canvas.drawLine(
        from,
        to,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.6 * alpha)
          ..strokeWidth = 10
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(covariant _Trail old) =>
      old.from != from || old.to != to || old.alpha != alpha;
}

/// Рука-указатель с тёмной обводкой (как в обучалке половин).
Widget _hand(double k) => Icon(Icons.touch_app_rounded,
    color: Colors.white,
    size: 64 * k,
    shadows: const [
      Shadow(color: kOutline, offset: Offset(2, 0)),
      Shadow(color: kOutline, offset: Offset(-2, 0)),
      Shadow(color: kOutline, offset: Offset(0, 2)),
      Shadow(color: kOutline, offset: Offset(0, -2)),
      Shadow(color: kOutline, offset: Offset(0, 5)),
    ]);

/// Синий круг со стрелкой — сторона, куда поползёт змейка.
Widget _chip(IconData icon, double k, double opacity) => Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Container(
        width: 56 * k,
        height: 56 * k,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF3F92F2),
          border: Border.all(color: const Color(0xFF10306A), width: 3),
        ),
        child: Icon(icon, color: Colors.white, size: 36 * k),
      ),
    );

/// Тап у головы: маленькая змейка ползёт вверх, рука тапает то левее, то
/// правее её головы, и стрелка показывает, куда она поползёт. Тапы — по
/// бокам, а не выше/ниже: на низком экране между плашкой и кнопкой по высоте
/// места нет. На карте стрелка — сторона поля, в других видах — поворот.
class _HeadDemo extends StatelessWidget {
  const _HeadDemo({required this.phase, required this.k, required this.map});
  final double phase;
  final double k;
  final bool map;

  @override
  Widget build(BuildContext context) {
    final second = phase >= 0.5;
    final t = second ? (phase - 0.5) * 2 : phase * 2; // 0..1 внутри тапа
    final press = (t > 0.2 && t < 0.55) ? math.sin((t - 0.2) / 0.35 * math.pi) : 0.0;
    final shown = t > 0.35 ? 1.0 : 0.0;
    return LayoutBuilder(builder: (context, c) {
      final head = Offset(c.maxWidth / 2, c.maxHeight * 0.64);
      final cell = 26 * k;
      // Тело — позади головы, вниз; тапы — левее и правее головы.
      const back = Offset(0, 1);
      final tap = head + Offset(second ? 1 : -1, 0) * (110 * k);
      final icon = map
          ? (second ? Icons.arrow_forward_rounded : Icons.arrow_back_rounded)
          : (second ? Icons.turn_right_rounded : Icons.turn_left_rounded);
      return Stack(children: [
        for (var i = 3; i >= 0; i--)
          Positioned(
            left: head.dx + back.dx * cell * 1.05 * i - cell / 2,
            top: head.dy + back.dy * cell * 1.05 * i - cell / 2,
            child: Container(
              width: cell,
              height: cell,
              decoration: BoxDecoration(
                color: i == 0 ? const Color(0xFF317A44) : const Color(0xFF5BC46B),
                borderRadius: BorderRadius.circular(cell * 0.3),
                border: Border.all(color: kOutline, width: 2),
              ),
            ),
          ),
        // Волна тапа.
        Positioned(
          left: tap.dx - 36 * k,
          top: tap.dy - 36 * k,
          child: Opacity(
            opacity: (press * 0.8).clamp(0.0, 1.0),
            child: Container(
              width: 72 * k,
              height: 72 * k,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 4),
              ),
            ),
          ),
        ),
        // Куда поползёт — стрелка у головы, с другой стороны от пальца.
        // Куда поползёт — стрелка за пальцем, с той же стороны: над головой
        // её закрыла бы плашка с текстом.
        Positioned(
          left: head.dx + (second ? 1 : -1) * 195 * k - 28 * k,
          top: head.dy - 28 * k,
          child: _chip(icon, k, shown),
        ),
        Positioned(
          left: tap.dx - 26 * k,
          top: tap.dy - 10 * k,
          child: Transform.scale(scale: 1.0 - press * 0.12, child: _hand(k)),
        ),
      ]);
    });
  }
}

/// Кнопки: те же, что в игре и там же — рука жмёт их по очереди.
class _ButtonsDemo extends StatelessWidget {
  const _ButtonsDemo({required this.phase, required this.k, required this.map});
  final double phase;
  final double k;
  final bool map;

  @override
  Widget build(BuildContext context) {
    // Размер — как у настоящих кнопок (game_page.dart, _Buttons).
    final b = math.min(60 * k, 76.0), gap = 6 * k, pad = 18 * k;
    final keys = map
        ? const [
            (Icons.arrow_upward_rounded, Offset(1, 0)),
            (Icons.arrow_forward_rounded, Offset(2, 1)),
            (Icons.arrow_downward_rounded, Offset(1, 2)),
            (Icons.arrow_back_rounded, Offset(0, 1)),
          ]
        : const [
            (Icons.turn_left_rounded, Offset(0, 0)),
            (Icons.turn_right_rounded, Offset(1, 0)),
          ];
    final i = (phase * keys.length).floor() % keys.length;
    final t = phase * keys.length - (phase * keys.length).floor();
    final press = (t > 0.2 && t < 0.6) ? math.sin((t - 0.2) / 0.4 * math.pi) : 0.0;
    return LayoutBuilder(builder: (context, c) {
      Offset at(Offset grid) {
        if (!map) {
          final size = b * 1.15;
          return grid.dx == 0
              ? Offset(pad + size / 2, c.maxHeight - pad - size / 2)
              : Offset(c.maxWidth - pad - size / 2, c.maxHeight - pad - size / 2);
        }
        final left = c.maxWidth - pad - (b * 3 + gap * 2);
        final top = c.maxHeight - pad - (b * 3 + gap * 2);
        return Offset(left + grid.dx * (b + gap) + b / 2,
            top + grid.dy * (b + gap) + b / 2);
      }

      final size = map ? b : b * 1.15;
      final hand = at(keys[i].$2);
      return Stack(children: [
        for (final (j, (icon, grid)) in keys.indexed)
          Positioned(
            left: at(grid).dx - size / 2,
            top: at(grid).dy - size / 2,
            child: Transform.scale(
              scale: j == i ? 1 - press * 0.08 : 1,
              child: Opacity(
                opacity: j == i ? 1 : 0.55,
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3F92F2),
                    borderRadius: BorderRadius.circular(size * 0.32),
                    border: Border.all(color: const Color(0xFF10306A), width: 3),
                  ),
                  child: Icon(icon, color: Colors.white, size: size * 0.5),
                ),
              ),
            ),
          ),
        Positioned(
          left: hand.dx - 18 * k,
          top: hand.dy - 4 * k,
          child: Transform.scale(scale: 1.0 - press * 0.12, child: _hand(k)),
        ),
      ]);
    });
  }
}

/// Джойстик: круг под пальцем, рука уводит кружок в стороны по очереди —
/// на карте во все четыре, в других видах — влево и вправо.
class _JoystickDemo extends StatelessWidget {
  const _JoystickDemo({required this.phase, required this.k, required this.map});
  final double phase;
  final double k;
  final bool map;

  @override
  Widget build(BuildContext context) {
    final dirs = map
        ? const [Offset(0, -1), Offset(1, 0), Offset(0, 1), Offset(-1, 0)]
        : const [Offset(-1, 0), Offset(1, 0)];
    final i = (phase * dirs.length).floor() % dirs.length;
    final t = phase * dirs.length - (phase * dirs.length).floor();
    final move = Curves.easeInOut.transform(
        (t < 0.5 ? t / 0.35 : (1 - t) / 0.35).clamp(0.0, 1.0));
    return LayoutBuilder(builder: (context, c) {
      final r = 56 * k;
      final base = Offset(c.maxWidth / 2, c.maxHeight * 0.66);
      final knob = base + dirs[i] * (r * move);
      return Stack(children: [
        Positioned(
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
        Positioned(
          left: knob.dx - 18 * k,
          top: knob.dy - 4 * k,
          child: _hand(k),
        ),
      ]);
    });
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'responsive.dart';
import 'widgets.dart';

class ControlTutorial extends StatefulWidget {
  const ControlTutorial({super.key, required this.onDismiss});
  final VoidCallback onDismiss;

  @override
  State<ControlTutorial> createState() => _ControlTutorialState();
}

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
                              'Нажимай на левую половину экрана — '
                              'змейка повернёт влево. '
                              'На правую — повернёт вправо.',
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


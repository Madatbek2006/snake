import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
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
    return Positioned.fill(
      child: Container(
        color: const Color(0xE6060E18),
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
                        child: Container(width: 1.5, color: const Color(0x2237E0C8)),
                      ),

                      // Волна-«тап» под рукой.
                      Positioned(
                        left: handX - 45,
                        top: handY - 45,
                        child: Opacity(
                          opacity: (press * 0.7).clamp(0.0, 1.0),
                          child: Container(
                            width: 90,
                            height: 90,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: kAccent, width: 3),
                            ),
                          ),
                        ),
                      ),

                      // Рука-указатель.
                      Positioned(
                        left: handX - 26,
                        top: handY - 10,
                        child: Transform.scale(
                          scale: 1.0 - press * 0.12,
                          child: const Icon(Icons.touch_app_rounded,
                              color: Colors.white, size: 64),
                        ),
                      ),

                      // Заголовок и пояснение сверху.
                      const Align(
                        alignment: Alignment(0, -0.62),
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('УПРАВЛЕНИЕ',
                                  style: TextStyle(
                                    color: kAccent,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 3,
                                  )),
                              SizedBox(height: 12),
                              Text(
                                'Нажимай на левую половину экрана —\n'
                                'змейка повернёт влево.\n'
                                'На правую — повернёт вправо.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    height: 1.45),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Кнопка «Понятно, играть!».
                      Align(
                        alignment: const Alignment(0, 0.88),
                        child: PanelButton(
                          icon: Icons.check_rounded,
                          label: 'Понятно, играть!',
                          primary: true,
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
    return Container(
      decoration: BoxDecoration(
        color: kAccent.withValues(alpha: 0.05 + activity * 0.14),
      ),
      child: Align(
        alignment: alignEnd ? const Alignment(0.4, -0.1) : const Alignment(-0.4, -0.1),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                color: active ? kAccent : const Color(0x6637E0C8), size: 68),
            const SizedBox(height: 6),
            Text(label,
                style: TextStyle(
                  color: active ? Colors.white : const Color(0x88FFFFFF),
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                )),
          ],
        ),
      ),
    );
  }
}


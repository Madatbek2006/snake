import 'package:flutter/widgets.dart';
import 'package:tiny3d/ui/splash.dart';

import '../theme.dart';
import 'responsive.dart';
import 'widgets.dart';

/// ============================================================================
/// ЗАСТАВКА ИГРЫ — вид для [Tiny3dSplash] движка
/// ============================================================================
///
/// То же небо и тот же логотип, что на главной: заставка растворяется, и под
/// ней уже стоит главный экран с живым островом в окне карты — картинка не
/// сменяется, а «оживает».
///
/// Рисуется НАД приложением, где ещё нет ни MaterialApp, ни темы: только
/// виджеты `widgets`, направление текста и стиль текста задаются здесь.
class SnakeSplash extends StatelessWidget {
  const SnakeSplash({super.key, required this.progress});

  final SplashProgress progress;

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    final label = progress.label;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: DefaultTextStyle(
        style: rubik(14 * k, weight: 700),
        child: SkyBackdrop(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const GameTitle(),
                SizedBox(height: 34 * k),
                _ChunkyBar(value: progress.value, width: 240 * k),
                SizedBox(height: 12 * k),
                // С обводкой, как весь текст игры: тонкая белая подпись
                // терялась на облаках.
                Text(
                  label == null ? 'Почти готово' : '$label…',
                  style: gameText(16 * k),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Полоса загрузки в стиле кнопок игры: кремовый жёлоб с тёмной обводкой и
/// золотая заливка. Заливка едет плавно — задачи кончаются рывками.
class _ChunkyBar extends StatelessWidget {
  const _ChunkyBar({required this.value, required this.width});

  final double value;
  final double width;

  @override
  Widget build(BuildContext context) {
    final v = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    final h = width * 0.09;
    return Container(
      width: width,
      height: h,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: kCream,
        borderRadius: BorderRadius.circular(h),
        border: Border.all(color: kOutline, width: 3),
        boxShadow: const [
          BoxShadow(color: Color(0x332B1A0E), offset: Offset(0, 3)),
        ],
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: AnimatedFractionallySizedBox(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          widthFactor: v,
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(h),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFFD84A), Color(0xFFF5A623)],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

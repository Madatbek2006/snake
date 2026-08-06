import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/level.dart';
import '../state/settings_store.dart';
import '../theme.dart';
import 'live_snake_preview.dart';
import 'mode_select_page.dart';
import 'model_preview_page.dart';
import 'settings_page.dart';

/// Главный экран: неоновая «арена» — сеточный пол в перспективе, светящийся
/// заголовок, живая змейка и крупная кнопка игры.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0B1D33), Color(0xFF0A1622), Color(0xFF071019)],
            stops: [0.0, 0.55, 1.0],
          ),
        ),
        child: Stack(
          children: [
            // Неоновый сеточный «пол» уходит в перспективу (фон, не ловит тапы).
            const Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _GridFloorPainter()),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 24, vertical: 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // ── Заголовок с неоновым свечением ────────────────────
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'SNAKE',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 56,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 8,
                              shadows: [
                                Shadow(color: Color(0x8837E0C8), blurRadius: 24),
                                Shadow(color: Color(0x4437E0C8), blurRadius: 60),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            margin: const EdgeInsets.only(top: 10),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: kAccent,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: const [
                                BoxShadow(
                                    color: Color(0x6637E0C8), blurRadius: 18),
                              ],
                            ),
                            child: const Text(
                              '3D',
                              style: TextStyle(
                                color: Color(0xFF06222A),
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 4,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'от 1-го и 3-го лица · уровни и классика',
                        style: TextStyle(
                            color: Color(0xFF7F9BB0),
                            fontSize: 13,
                            letterSpacing: 0.5),
                      ),
                      const SizedBox(height: 26),

                      // ── Живая змейка (настоящий движок) ───────────────────
                      AnimatedBuilder(
                        animation:
                            Listenable.merge([gSkinIndex, gCustomHsv]),
                        builder: (context, _) => LiveSnakePreview(
                          skin: currentSkin(),
                          width: math.min(
                              360, MediaQuery.of(context).size.width - 48),
                          height: 150,
                        ),
                      ),
                      const SizedBox(height: 10),

                      // ── Прогресс уровней ──────────────────────────────────
                      ValueListenableBuilder<int>(
                        valueListenable: gLevelProgress,
                        builder: (context, p, _) => _ProgressChip(
                            done: p, total: kLevels.length),
                      ),
                      const SizedBox(height: 26),

                      // ── Кнопки ────────────────────────────────────────────
                      _PlayButton(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const ModeSelectPage()),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _SmallButton(
                            icon: Icons.tune_rounded,
                            label: 'Настройки',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => const SettingsPage()),
                            ),
                          ),
                          const SizedBox(width: 12),
                          _SmallButton(
                            icon: Icons.view_in_ar_rounded,
                            label: 'Превью',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => const ModelPreviewPage()),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Неоновый сеточный пол в перспективе (нижняя треть экрана): линии сходятся к
/// «горизонту», ближе к низу — ярче. Дёшево: статичный CustomPaint без анимации.
class _GridFloorPainter extends CustomPainter {
  const _GridFloorPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final horizonY = size.height * 0.62;
    final vpX = size.width / 2; // точка схода
    final paint = Paint()..strokeWidth = 1;

    // «Лучи» из точки схода вниз.
    const rays = 13;
    for (var i = 0; i < rays; i++) {
      final t = i / (rays - 1); // 0..1
      final xBottom = size.width * (t * 2.2 - 0.6); // веер шире экрана
      final a = (1 - (t - 0.5).abs() * 2) * 0.10 + 0.03;
      paint.color = kAccent.withValues(alpha: a);
      canvas.drawLine(
          Offset(vpX, horizonY), Offset(xBottom, size.height), paint);
    }

    // Горизонтальные линии: геометрическое сгущение к горизонту.
    const rows = 9;
    for (var i = 1; i <= rows; i++) {
      final f = i / rows;
      final y = horizonY + (size.height - horizonY) * f * f;
      final a = 0.03 + f * 0.10;
      paint.color = kAccent.withValues(alpha: a);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }

    // Мягкое свечение у горизонта.
    final glow = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [kAccent.withValues(alpha: 0.10), Colors.transparent],
      ).createShader(
          Rect.fromLTWH(0, horizonY, size.width, size.height * 0.2));
    canvas.drawRect(
        Rect.fromLTWH(0, horizonY, size.width, size.height * 0.2), glow);
  }

  @override
  bool shouldRepaint(covariant _GridFloorPainter oldDelegate) => false;
}

/// Чип прогресса уровней: «Уровни: 3/6» с мини-полоской.
class _ProgressChip extends StatelessWidget {
  const _ProgressChip({required this.done, required this.total});
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0x660C1E2A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kPanelBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.flag_rounded, color: Color(0xFFB6FF6A), size: 15),
          const SizedBox(width: 7),
          Text('Уровни: $done/$total',
              style: const TextStyle(
                  color: Color(0xFFCADCE8),
                  fontSize: 13,
                  fontWeight: FontWeight.w600)),
          const SizedBox(width: 9),
          SizedBox(
            width: 54,
            height: 5,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: total == 0 ? 0 : done / total,
                backgroundColor: const Color(0xFF13324A),
                valueColor:
                    const AlwaysStoppedAnimation<Color>(Color(0xFFB6FF6A)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Главная кнопка «Играть»: градиент + неоновая тень.
class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 280,
      height: 62,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            colors: [Color(0xFF37E0C8), Color(0xFF2BB8F0)],
          ),
          boxShadow: const [
            BoxShadow(color: Color(0x5537E0C8), blurRadius: 26, spreadRadius: 1),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.play_arrow_rounded,
                    color: Color(0xFF06222A), size: 32),
                SizedBox(width: 8),
                Text(
                  'ИГРАТЬ',
                  style: TextStyle(
                    color: Color(0xFF06222A),
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Вторичная кнопка (Настройки/Превью): стеклянная панель с иконкой.
class _SmallButton extends StatelessWidget {
  const _SmallButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 134,
      height: 52,
      child: Material(
        color: const Color(0x660C1E2A),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kPanelBorder, width: 1.2),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: kAccent, size: 20),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(label,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      )),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

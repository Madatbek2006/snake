import 'package:flutter/material.dart';

import '../models/level.dart';
import '../state/settings_store.dart';
import '../theme.dart';
import 'game_page.dart';
import 'levels_page.dart';

class ModeSelectPage extends StatelessWidget {
  const ModeSelectPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Режим игры'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ModeCard(
                  icon: Icons.all_inclusive_rounded,
                  title: 'Классика',
                  subtitle: 'Бесконечная игра: ешь яблоки, расти,\nставь рекорд.',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const GamePage()),
                  ),
                ),
                const SizedBox(height: 14),
                ValueListenableBuilder<int>(
                  valueListenable: gLevelProgress,
                  builder: (context, prog, _) => _ModeCard(
                    icon: Icons.terrain_rounded,
                    title: 'Уровни',
                    subtitle: 'Леса, каньоны и лабиринты: камни,\n'
                        'деревья и цель на каждом уровне.\n'
                        'Пройдено: ${prog.clamp(0, kLevels.length)}'
                        '/${kLevels.length}',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const LevelsPage()),
                    ),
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

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 360,
      child: Material(
        color: kPanel,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kPanelBorder, width: 1.5),
            ),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: const Color(0x2237E0C8),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: kAccent, size: 30),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          )),
                      const SizedBox(height: 4),
                      Text(subtitle,
                          style: const TextStyle(
                            color: Color(0xFF9FB6C6),
                            fontSize: 13,
                            height: 1.35,
                          )),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded,
                    color: Color(0xFF44586A), size: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Список уровней ────────────────────────────────────────────────────────────


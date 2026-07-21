import 'package:flutter/material.dart';

import '../models/level.dart';
import '../state/settings_store.dart';
import '../theme.dart';
import 'game_page.dart';

class LevelsPage extends StatelessWidget {
  const LevelsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Уровни'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: ValueListenableBuilder<int>(
          valueListenable: gLevelProgress,
          builder: (context, prog, _) => ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: kLevels.length,
            separatorBuilder: (_, i) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final lvl = kLevels[i];
              final unlocked = i <= prog;
              final done = i < prog;
              return _LevelCard(
                level: lvl,
                unlocked: unlocked,
                done: done,
                onTap: unlocked
                    ? () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => GamePage(level: lvl)))
                    : null,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard({
    required this.level,
    required this.unlocked,
    required this.done,
    required this.onTap,
  });
  final SnakeLevel level;
  final bool unlocked;
  final bool done;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: unlocked ? 1 : 0.45,
      child: Material(
        color: kPanel,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: done ? kAccent : kPanelBorder,
                width: done ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                // Номер уровня в кружке цвета его ландшафта.
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: level.floorB,
                    shape: BoxShape.circle,
                    border: Border.all(color: level.wall, width: 2),
                  ),
                  child: Center(
                    child: Text('${level.index + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        )),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(level.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          )),
                      const SizedBox(height: 3),
                      Text(
                        '${level.description}  ·  Цель: ${level.targetScore}',
                        style: const TextStyle(
                            color: Color(0xFF9FB6C6), fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                Icon(
                  done
                      ? Icons.check_circle_rounded
                      : (unlocked
                          ? Icons.play_circle_outline_rounded
                          : Icons.lock_rounded),
                  color: done ? kAccent : const Color(0xFF6C8296),
                  size: 26,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Игровой экран ─────────────────────────────────────────────────────────────


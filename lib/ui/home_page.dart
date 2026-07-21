import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../state/settings_store.dart';
import '../theme.dart';
import 'live_snake_preview.dart';
import 'mode_select_page.dart';
import 'settings_page.dart';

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
            colors: [Color(0xFF12263C), Color(0xFF0A1622)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('SNAKE',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 58,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 12,
                      )),
                  const SizedBox(height: 2),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: kAccent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text('3D',
                        style: TextStyle(
                          color: Color(0xFF06222A),
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 6,
                        )),
                  ),
                  const SizedBox(height: 10),
                  const Text('от 1-го и 3-го лица',
                      style: TextStyle(color: Color(0xFF7F9BB0), fontSize: 14)),
                  const SizedBox(height: 40),
                  // Живой предпросмотр выбранной змейки: НАСТОЯЩИЙ движок сверху
                  // (та же модель/рендер, что в игре) — змейка сама ползёт.
                  AnimatedBuilder(
                    animation: Listenable.merge([gSkinIndex, gCustomHsv]),
                    builder: (context, _) => LiveSnakePreview(
                        skin: currentSkin(),
                        // Адаптивная ширина: не шире экрана (минус отступы).
                        width:
                            math.min(320, MediaQuery.of(context).size.width - 56),
                        height: 160),
                  ),
                  const SizedBox(height: 40),
                  _MenuButton(
                    icon: Icons.play_arrow_rounded,
                    label: 'Играть',
                    filled: true,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ModeSelectPage()),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _MenuButton(
                    icon: Icons.tune_rounded,
                    label: 'Настройки',
                    filled: false,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsPage()),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({
    required this.icon,
    required this.label,
    required this.filled,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 260,
      height: 58,
      child: Material(
        color: filled ? kAccent : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: filled
                  ? null
                  : Border.all(color: kPanelBorder, width: 1.5),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon,
                    color: filled ? const Color(0xFF06222A) : kAccent,
                    size: 26),
                const SizedBox(width: 10),
                Text(label,
                    style: TextStyle(
                      color: filled ? const Color(0xFF06222A) : Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    )),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

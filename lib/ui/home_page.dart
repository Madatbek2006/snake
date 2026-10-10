import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/snake_view.dart';
import '../state/settings_store.dart';
import '../theme.dart';
import 'game_page.dart';
import 'live_snake_preview.dart';
import 'model_preview_page.dart';
import 'responsive.dart';
import 'settings_page.dart';
import 'widgets.dart';

/// Главный экран: небо классики, заголовок «как в игре», окно в саму карту —
/// парящий остров вживую, по поляне ползёт змейка, — и крупная кнопка игры.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final k = ui.s;
    return Scaffold(
      body: SkyBackdrop(
        seed: 3,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) {
              // Альбом/широкий экран: окно в карту слева, меню справа — карта
              // крупно, кнопки под рукой. Портрет: колонка.
              if (ui.twoColumns) {
                final mapW = math.min(c.maxWidth * 0.56, 760.0 * k);
                final mapH = math.min(c.maxHeight - 40, mapW * 0.62);
                return Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24 * k),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _MapWindow(width: mapW, height: mapH),
                        SizedBox(width: 32 * k),
                        Flexible(
                          child: SingleChildScrollView(
                            child: _Menu(compact: ui.short),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
              final mapW = math.min(c.maxWidth - 40, 560.0 * k);
              return Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16 * k,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _Title(),
                      SizedBox(height: 4 * k),
                      const _Subtitle(),
                      SizedBox(height: 18 * k),
                      // ── Окно в карту: настоящий движок, тот же остров ───────
                      _MapWindow(
                        width: mapW,
                        height: math.min(c.maxHeight * 0.36, mapW * 0.6),
                      ),
                      SizedBox(height: 22 * k),
                      const _Buttons(),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Правая колонка широкого экрана: заголовок и кнопки.
class _Menu extends StatelessWidget {
  const _Menu({required this.compact});

  /// Низкий экран (телефон в альбоме) — без подзаголовка и плотнее.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _Title(),
        if (!compact) ...[SizedBox(height: 4 * k), const _Subtitle()],
        SizedBox(height: (compact ? 12 : 26) * k),
        const _Buttons(),
      ],
    );
  }
}

class _Subtitle extends StatelessWidget {
  const _Subtitle();

  @override
  Widget build(BuildContext context) {
    // Одной строкой: в узкой колонке меню перенос оставлял «лица» сиротой —
    // лучше чуть мельче.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        'парящий остров  ·  от 1-го и 3-го лица',
        maxLines: 1,
        softWrap: false,
        style: rubik(14 * context.ui.s, weight: 700).copyWith(
          shadows: const [
            Shadow(color: Color(0x662B1A0E), offset: Offset(0, 1.5)),
          ],
        ),
      ),
    );
  }
}

/// «Играть» крупно и пара синих кнопок под ней.
class _Buttons extends StatelessWidget {
  const _Buttons();

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: ChunkyButton(
            label: 'ИГРАТЬ',
            icon: Icons.play_arrow_rounded,
            tone: Tone.gold,
            width: 280 * k,
            height: 72 * k,
            fontSize: 30 * k,
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const GamePage())),
          ),
        ),
        SizedBox(height: 14 * k),
        // Ужимается под доступную ширину, а не вылезает за край.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ChunkyButton(
                label: 'Настройки',
                icon: Icons.tune_rounded,
                tone: Tone.blue,
                width: 176 * k,
                height: 54 * k,
                fontSize: 16 * k,
                onTap: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const SettingsPage())),
              ),
              SizedBox(width: 12 * k),
              ChunkyButton(
                label: 'Превью',
                icon: Icons.view_in_ar_rounded,
                tone: Tone.blue,
                width: 146 * k,
                height: 54 * k,
                fontSize: 16 * k,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ModelPreviewPage()),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// «SNAKE» крупно, с обводкой, и зелёный значок «3D», чуть наклонённый.
class _Title extends StatelessWidget {
  const _Title();

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    // Ужимается под ширину колонки (в альбоме меню — узкая правая колонка).
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SNAKE',
            style: gameText(
              64 * k,
              letterSpacing: 3,
              color: const Color(0xFFFFF4C7),
            ),
          ),
          SizedBox(width: 6 * k),
          Transform.rotate(
            angle: 0.12,
            child: Container(
              margin: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF184510),
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.all(3),
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFA6EE64), Color(0xFF52BE31)],
                  ),
                  border: const Border(
                    bottom: BorderSide(color: Color(0xFF358A1F), width: 4),
                  ),
                ),
                child: Text(
                  '3D',
                  style: gameText(26 * k, outline: const Color(0xFF184510)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Окно в карту классики: живой демо-режим игры с ареной (тот же остров,
/// что в партии) в рамке из дерева и тёмной обводки.
class _MapWindow extends StatelessWidget {
  const _MapWindow({required this.width, required this.height});
  final double width, height;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: kOutline,
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 20,
            offset: Offset(0, 10),
          ),
        ],
      ),
      padding: const EdgeInsets.all(3),
      child: Container(
        decoration: BoxDecoration(
          color: kPanelEdge,
          borderRadius: BorderRadius.circular(23),
        ),
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 9),
        child: AnimatedBuilder(
          animation: Listenable.merge([gSkinIndex, gCustomHsv]),
          builder: (context, _) => LiveSnakePreview(
            skin: currentSkin(),
            width: width - 18,
            height: height,
            borderRadius: 18,
            view: SnakeView.thirdPerson,
            arena: true,
          ),
        ),
      ),
    );
  }
}

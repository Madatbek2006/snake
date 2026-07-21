import 'package:flutter/material.dart';
import 'package:tiny3d/engine/engine_view.dart';

import '../game/snake_game.dart';
import '../models/snake_skin.dart';
import '../models/snake_view.dart';

/// ============================================================================
/// LIVE SNAKE PREVIEW — живой предпросмотр змейки сверху (та же модель, что игра)
/// ============================================================================
///
/// Встраивает НАСТОЯЩИЙ [Engine3DView] в демо-режиме: змейка сама бесконечно
/// ползёт по петле, вид сверху, рендер тем же конвейером, что и партия, —
/// поэтому в меню/настройках и в игре змейка выглядит идентично (никаких
/// отрисованных картинок). [skin] можно менять на лету.
///
/// Обёрнут в [ExcludeFocus] (не крадёт клавиатурный фокус у кнопок) и
/// [IgnorePointer] (жесты/скролл проходят сквозь превью, а не гасятся движком).
class LiveSnakePreview extends StatefulWidget {
  const LiveSnakePreview({
    super.key,
    required this.skin,
    this.width,
    this.height,
    this.borderRadius = 14,
    this.view = SnakeView.topDown,
    this.arena = false,
  });

  final SnakeSkin skin;
  final double? width;
  final double? height;
  final double borderRadius;

  /// Ракурс камеры демо (для карточек «Вид камеры»).
  final SnakeView view;

  /// Показывать арену (поле/стены). false — только змейка на чистом фоне.
  final bool arena;

  @override
  State<LiveSnakePreview> createState() => _LiveSnakePreviewState();
}

class _LiveSnakePreviewState extends State<LiveSnakePreview> {
  late final SnakeGame _game = SnakeGame(
      skin: widget.skin,
      demo: true,
      demoView: widget.view,
      demoArena: widget.arena);
  // Engine3DView сам зовёт engine.onRemove в своём dispose — освобождать не надо.

  @override
  void didUpdateWidget(LiveSnakePreview old) {
    super.didUpdateWidget(old);
    final s = widget.skin, o = old.skin;
    if (s.bodyLight != o.bodyLight ||
        s.bodyDark != o.bodyDark ||
        s.head != o.head) {
      _game.applySkin(s);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: ExcludeFocus(
          child: IgnorePointer(
            child: Engine3DView(engine: _game),
          ),
        ),
      ),
    );
  }
}

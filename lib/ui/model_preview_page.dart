import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:tiny3d/engine/engine_view.dart';

import '../game/model_viewer.dart';
import '../state/model_store.dart';
import '../theme.dart';
import 'widgets.dart';

/// Раздел «Превью»: интерактивный осмотр модели робо-змеи со всех сторон.
/// Тяни — вращать орбиту; щипок/колесо мыши — приближать/отдалять.
class ModelPreviewPage extends StatefulWidget {
  const ModelPreviewPage({super.key});

  @override
  State<ModelPreviewPage> createState() => _ModelPreviewPageState();
}

class _ModelPreviewPageState extends State<ModelPreviewPage> {
  late final ModelViewerGame _viewer = ModelViewerGame();
  double _lastScale = 1.0;

  @override
  Widget build(BuildContext context) {
    return CartoonPage(
      title: 'Превью модели',
      child: Stack(
        children: [
          // Движок не ловит указатель — жесты обрабатывает обёртка ниже.
          Positioned.fill(
            child: ExcludeFocus(
              child: IgnorePointer(
                child: Engine3DView(engine: _viewer),
              ),
            ),
          ),
          // Орбита: тяни (вращение), щипок (зум), колесо мыши (зум).
          Positioned.fill(
            child: Listener(
              onPointerSignal: (e) {
                if (e is PointerScrollEvent) {
                  _viewer.zoomBy(e.scrollDelta.dy < 0 ? 1.1 : 1 / 1.1);
                }
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleStart: (_) => _lastScale = 1.0,
                onScaleUpdate: (d) {
                  if (d.pointerCount >= 2) {
                    // Щипок: приращение масштаба с прошлого события.
                    final f = d.scale / _lastScale;
                    _lastScale = d.scale;
                    _viewer.zoomBy(f);
                  } else {
                    _viewer.orbit(
                        d.focalPointDelta.dx * 0.01, d.focalPointDelta.dy * 0.01);
                  }
                },
              ),
            ),
          ),
          if (gSnakeModel == null)
            Center(
              child: Text('Модель ещё загружается…', style: gameText(18)),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 18,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xE6FFF7E6),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: kOutline, width: 2),
                  ),
                  child: Text(
                    'Тяни — вращать   ·   Щипок / колесо — приблизить',
                    style: rubik(13, weight: 700, color: kInk),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

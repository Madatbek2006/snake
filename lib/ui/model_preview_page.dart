import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:tiny3d/engine/engine_view.dart';

import '../game/model_viewer.dart';
import '../state/model_store.dart';
import '../theme.dart';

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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Превью модели'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Stack(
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
            const Center(
              child: Text('Модель ещё загружается…',
                  style: TextStyle(color: kMuted, fontSize: 16)),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 18,
            child: IgnorePointer(
              child: Text(
                'Тяни — вращать   ·   Щипок / колесо — приблизить',
                textAlign: TextAlign.center,
                style: TextStyle(color: kMuted.withValues(alpha: 0.8), fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

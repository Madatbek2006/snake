import 'package:flutter_test/flutter_test.dart';
import 'package:tiny3d/render/glb_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('robot snake GLBs load into parts', () async {
    for (final f in [
      'snake_head.glb',
      'snake_neck1.glb',
      'snake_neck2.glb',
      'snake_body_segment.glb',
      'snake_tail1.glb',
      'snake_tail.glb'
    ]) {
      final parts = await GlbLoader.loadAssetParts('assets/models/$f');
      final tris =
          parts.parts.fold<int>(0, (a, p) => a + p.mesh.triangles.length);
      // ignore: avoid_print
      print('$f: ${parts.parts.length} parts, $tris tris, '
          'bounds ${parts.boundsMin} .. ${parts.boundsMax}');
      for (var i = 0; i < parts.parts.length; i++) {
        // ignore: avoid_print
        print('   part$i: ${parts.parts[i].mesh.triangles.length} tris, '
            'tex=${parts.parts[i].texture != null}');
      }
      expect(parts.parts, isNotEmpty);
    }
  });
}

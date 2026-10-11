// Smoke-тест: приложение поднимается и показывает стартовый экран.

import 'package:flutter_test/flutter_test.dart';

import 'package:snake/app.dart';
import 'package:snake/ui/home_page.dart';

void main() {
  testWidgets('Home page shows Play and Settings', (WidgetTester tester) async {
    await tester.pumpWidget(const SnakeApp());
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.text('ИГРАТЬ'), findsOneWidget);
    expect(find.text('Настройки'), findsOneWidget);
    // Раздела «Превью» больше нет.
    expect(find.text('Превью'), findsNothing);
  });
}

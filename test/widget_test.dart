// Basit acilis testi: uygulama hatasiz kuruluyor ve ana bolumler gorunuyor.

import 'package:flutter_test/flutter_test.dart';

import 'package:robomunch/main.dart';

void main() {
  testWidgets('RoboMunch app builds and shows main sections',
      (WidgetTester tester) async {
    await tester.pumpWidget(const RoboMunchApp());

    expect(find.text('Art Studio'), findsOneWidget);
    expect(find.text('Chat Studio'), findsOneWidget);
    expect(find.text('colorize'), findsOneWidget);
  });
}

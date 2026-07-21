import 'package:app_salud_vegetal/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'La pantalla principal muestra el título de salud vegetal',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const AplicacionSaludVegetal(),
      );

      expect(
        find.text('Salud vegetal del plátano'),
        findsOneWidget,
      );

      expect(
        find.text('Escanee una hoja de plátano'),
        findsOneWidget,
      );
    },
  );
}
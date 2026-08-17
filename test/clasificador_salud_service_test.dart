import 'package:app_salud_vegetal/services/clasificador_salud_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ClasificadorSaludService.interpretarProbabilidades', () {
    late ClasificadorSaludService servicio;

    setUp(() {
      servicio = ClasificadorSaludService();
    });

    test('marca no_platano con confianza alta como imagen no reconocida', () {
      final Map<String, dynamic> resultado = servicio.interpretarProbabilidades(
        <double>[0.01, 0.02, 0.97],
      );

      expect(
        resultado['estado_salud_vegetal'],
        ClasificadorSaludService.estadoNoReconocida,
      );
      expect(
        resultado['clase_mas_probable'],
        ClasificadorSaludService.etiquetaNoPlatano,
      );
      expect(resultado['recomendacion'], isNull);
    });

    test('rechaza una clase de platano con confianza 0.49', () {
      final Map<String, dynamic> resultado = servicio.interpretarProbabilidades(
        <double>[0.49, 0.48, 0.03],
      );

      expect(
        resultado['estado_salud_vegetal'],
        ClasificadorSaludService.estadoNoReconocida,
      );
      expect(
        resultado['clase_mas_probable'],
        ClasificadorSaludService.etiquetaSaludable,
      );
      expect(resultado['recomendacion'], isNull);
    });

    test('acepta saludable con confianza 0.50', () {
      final Map<String, dynamic> resultado = servicio.interpretarProbabilidades(
        <double>[0.50, 0.49, 0.01],
      );

      expect(
        resultado['estado_salud_vegetal'],
        ClasificadorSaludService.etiquetaSaludable,
      );
      expect(resultado['recomendacion'], isNotNull);
    });

    test('acepta salud_comprometida con confianza mayor a 0.50', () {
      final Map<String, dynamic> resultado = servicio.interpretarProbabilidades(
        <double>[0.10, 0.70, 0.20],
      );

      expect(
        resultado['estado_salud_vegetal'],
        ClasificadorSaludService.etiquetaSaludComprometida,
      );
      expect(resultado['recomendacion'], isNotNull);
    });

    test('rechaza una salida invalida distinta de tres probabilidades', () {
      expect(
        () => servicio.interpretarProbabilidades(<double>[0.50, 0.50]),
        throwsStateError,
      );
    });
  });
}

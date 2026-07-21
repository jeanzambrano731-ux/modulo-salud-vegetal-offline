import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

/// Ejecuta localmente el modelo de salud vegetal del plátano.
///
/// El modelo V2 recibe una imagen RGB de 224 x 224 píxeles con valores
/// en el rango 0-255. La normalización de ImageNet está incorporada
/// dentro del propio modelo. La salida contiene las probabilidades de
/// las categorías saludable y salud_comprometida.
class ClasificadorSaludService {
  static const String _rutaModelo = 'assets/models/modelo_salud_vegetal.tflite';
  static const String _rutaEtiquetas = 'assets/models/labels.txt';

  static const int _anchoImagen = 224;
  static const int _altoImagen = 224;
  static const int _canalesImagen = 3;

  Interpreter? _interprete;
  IsolateInterpreter? _interpreteAislado;
  List<String> _etiquetas = <String>[];
  Future<void>? _procesoInicializacion;

  /// Carga el modelo y prepara un intérprete aislado.
  Future<void> inicializar() {
    return _procesoInicializacion ??= _cargarRecursos();
  }

  Future<void> _cargarRecursos() async {
    final String contenidoEtiquetas = await rootBundle.loadString(
      _rutaEtiquetas,
    );

    _etiquetas = contenidoEtiquetas
        .split(RegExp(r'\r?\n'))
        .map((String etiqueta) => etiqueta.trim())
        .where((String etiqueta) => etiqueta.isNotEmpty)
        .toList(growable: false);

    if (_etiquetas.length != 2) {
      throw StateError(
        'Se esperaban dos etiquetas, pero se encontraron '
        '${_etiquetas.length}.',
      );
    }

    final InterpreterOptions opciones = InterpreterOptions()..threads = 4;

    final Interpreter interprete = await Interpreter.fromAsset(
      _rutaModelo,
      options: opciones,
    );

    final List<int> formaEntrada = interprete.getInputTensor(0).shape;
    final List<int> formaSalida = interprete.getOutputTensor(0).shape;

    const List<int> formaEntradaEsperada = <int>[
      1,
      _altoImagen,
      _anchoImagen,
      _canalesImagen,
    ];

    final List<int> formaSalidaEsperada = <int>[1, _etiquetas.length];

    if (!_formasIguales(formaEntrada, formaEntradaEsperada)) {
      interprete.close();
      throw StateError(
        'La forma de entrada del modelo es $formaEntrada y se '
        'esperaba $formaEntradaEsperada.',
      );
    }

    if (!_formasIguales(formaSalida, formaSalidaEsperada)) {
      interprete.close();
      throw StateError(
        'La forma de salida del modelo es $formaSalida y se '
        'esperaba $formaSalidaEsperada.',
      );
    }

    _interprete = interprete;
    _interpreteAislado = await IsolateInterpreter.create(
      address: interprete.address,
      debugName: 'ClasificadorSaludVegetal',
    );
  }

  bool _formasIguales(List<int> primera, List<int> segunda) {
    if (primera.length != segunda.length) {
      return false;
    }

    for (int indice = 0; indice < primera.length; indice++) {
      if (primera[indice] != segunda[indice]) {
        return false;
      }
    }

    return true;
  }

  /// Analiza una fotografía sin utilizar Internet ni un servidor externo.
  Future<Map<String, dynamic>> analizar(
    Uint8List bytesImagen, {
    double umbralConfianza = 0.65,
  }) async {
    if (umbralConfianza <= 0 || umbralConfianza > 1) {
      throw ArgumentError.value(
        umbralConfianza,
        'umbralConfianza',
        'Debe ser mayor que cero y menor o igual que uno.',
      );
    }

    await inicializar();

    final IsolateInterpreter? interpreteAislado = _interpreteAislado;

    if (interpreteAislado == null) {
      throw StateError('El intérprete local no está inicializado.');
    }

    final Stopwatch cronometro = Stopwatch()..start();

    final List<List<List<List<double>>>> entrada = _preprocesarImagen(
      bytesImagen,
    );

    final List<List<double>> salida = <List<double>>[
      List<double>.filled(_etiquetas.length, 0.0),
    ];

    await interpreteAislado.run(entrada, salida);

    cronometro.stop();

    final List<double> probabilidades = salida.first;

    if (probabilidades.length != _etiquetas.length) {
      throw StateError(
        'La cantidad de probabilidades no coincide con '
        'las etiquetas configuradas.',
      );
    }

    int indiceMayor = 0;

    for (int indice = 1; indice < probabilidades.length; indice++) {
      if (probabilidades[indice] > probabilidades[indiceMayor]) {
        indiceMayor = indice;
      }
    }

    final String claseMasProbable = _etiquetas[indiceMayor];
    final double confianza = probabilidades[indiceMayor];
    final String estadoFinal = confianza < umbralConfianza
        ? 'no_determinada'
        : claseMasProbable;

    final Map<String, double> probabilidadesPorClase = <String, double>{};

    for (int indice = 0; indice < _etiquetas.length; indice++) {
      probabilidadesPorClase[_etiquetas[indice]] = probabilidades[indice];
    }

    return <String, dynamic>{
      'estado_salud_vegetal': estadoFinal,
      'clase_mas_probable': claseMasProbable,
      'confianza': confianza,
      'confianza_porcentaje': confianza * 100,
      'umbral_confianza': umbralConfianza,
      'probabilidades': probabilidadesPorClase,
      'recomendacion': _obtenerRecomendacion(estadoFinal),
      'advertencia':
          'Resultado generado por el modelo entrenado de salud vegetal. '
          'No sustituye la evaluación de un profesional agrícola.',
      'modo_procesamiento': 'offline',
      'version_modelo': 'v2-resnetvd34-dann',
      'tiempo_procesamiento_ms': cronometro.elapsedMilliseconds,
    };
  }

  List<List<List<List<double>>>> _preprocesarImagen(Uint8List bytesImagen) {
    final img.Image? imagenDecodificada = img.decodeImage(bytesImagen);

    if (imagenDecodificada == null) {
      throw const FormatException(
        'No fue posible interpretar la fotografía seleccionada.',
      );
    }

    final img.Image imagenRedimensionada = img.copyResize(
      imagenDecodificada,
      width: _anchoImagen,
      height: _altoImagen,
      interpolation: img.Interpolation.average,
    );

    final List<List<List<double>>> matriz = List<List<List<double>>>.generate(
      _altoImagen,
      (int y) => List<List<double>>.generate(_anchoImagen, (int x) {
        final img.Pixel pixel = imagenRedimensionada.getPixel(x, y);

        return <double>[
          pixel.r.toDouble(),
          pixel.g.toDouble(),
          pixel.b.toDouble(),
        ];
      }, growable: false),
      growable: false,
    );

    return <List<List<List<double>>>>[matriz];
  }

  String _obtenerRecomendacion(String estado) {
    if (estado == 'saludable') {
      return 'La hoja presenta características visuales compatibles '
          'con un estado saludable. Mantenga el monitoreo periódico.';
    }

    if (estado == 'salud_comprometida') {
      return 'La hoja presenta alteraciones visuales. Se recomienda '
          'realizar una revisión técnica de la planta y consultar '
          'los módulos especializados del sistema.';
    }

    return 'La confianza del modelo es insuficiente. Tome nuevamente '
        'la fotografía con buena iluminación, enfoque y una sola '
        'hoja dentro del encuadre.';
  }

  /// Libera los recursos utilizados por el intérprete.
  Future<void> cerrar() async {
    final IsolateInterpreter? interpreteAislado = _interpreteAislado;

    _interpreteAislado = null;

    if (interpreteAislado != null) {
      await interpreteAislado.close();
    }

    _interprete?.close();
    _interprete = null;
    _procesoInicializacion = null;
  }
}

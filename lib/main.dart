import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services/clasificador_salud_service.dart';

const String _claveHistorial = 'historial_diagnosticos';

void main() {
  runApp(const AplicacionSaludVegetal());
}

class AplicacionSaludVegetal extends StatelessWidget {
  const AplicacionSaludVegetal({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Salud Vegetal',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF237A3B),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF4F7F2),
      ),
      home: const PantallaDiagnostico(),
    );
  }
}

class RegistroDiagnostico {
  const RegistroDiagnostico({
    required this.fecha,
    required this.nombreArchivo,
    required this.estado,
    required this.confianza,
    required this.probabilidades,
    required this.recomendacion,
    required this.advertencia,
  });

  final DateTime fecha;
  final String nombreArchivo;
  final String estado;
  final double confianza;
  final Map<String, double> probabilidades;
  final String recomendacion;
  final String advertencia;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'fecha': fecha.toIso8601String(),
      'nombre_archivo': nombreArchivo,
      'estado': estado,
      'confianza': confianza,
      'probabilidades': probabilidades,
      'recomendacion': recomendacion,
      'advertencia': advertencia,
    };
  }

  factory RegistroDiagnostico.fromJson(Map<String, dynamic> json) {
    final Map<String, double> probabilidades = <String, double>{};
    final dynamic probabilidadesOriginales = json['probabilidades'];

    if (probabilidadesOriginales is Map) {
      for (final MapEntry<dynamic, dynamic> entrada
          in probabilidadesOriginales.entries) {
        probabilidades[entrada.key.toString()] = (entrada.value as num? ?? 0)
            .toDouble();
      }
    }

    return RegistroDiagnostico(
      fecha:
          DateTime.tryParse(json['fecha']?.toString() ?? '') ?? DateTime.now(),
      nombreArchivo:
          json['nombre_archivo']?.toString() ?? 'Fotografía sin nombre',
      estado: json['estado']?.toString() ?? 'no_determinada',
      confianza: (json['confianza'] as num? ?? 0).toDouble(),
      probabilidades: probabilidades,
      recomendacion: json['recomendacion']?.toString() ?? '',
      advertencia: json['advertencia']?.toString() ?? '',
    );
  }
}

String formatearEstado(String estado) {
  switch (estado) {
    case 'saludable':
      return 'Saludable';
    case 'salud_comprometida':
      return 'Salud comprometida';
    case 'no_platano':
      return 'No plátano';
    case 'no_determinada':
      return ClasificadorSaludService.textoNoReconocida;
    default:
      return estado.replaceAll('_', ' ');
  }
}

Color colorEstado(String estado) {
  switch (estado) {
    case 'saludable':
      return const Color(0xFF237A3B);
    case 'salud_comprometida':
      return const Color(0xFFB85000);
    default:
      return const Color(0xFF59636B);
  }
}

IconData iconoEstado(String estado) {
  switch (estado) {
    case 'saludable':
      return Icons.eco;
    case 'salud_comprometida':
      return Icons.warning_amber_rounded;
    default:
      return Icons.help_outline;
  }
}

String formatearFecha(DateTime fecha) {
  String dosDigitos(int valor) => valor.toString().padLeft(2, '0');

  return '${dosDigitos(fecha.day)}/${dosDigitos(fecha.month)}/${fecha.year} '
      '${dosDigitos(fecha.hour)}:${dosDigitos(fecha.minute)}';
}

class PantallaDiagnostico extends StatefulWidget {
  const PantallaDiagnostico({super.key});

  @override
  State<PantallaDiagnostico> createState() => _PantallaDiagnosticoState();
}

class _PantallaDiagnosticoState extends State<PantallaDiagnostico> {
  final ImagePicker _selectorImagen = ImagePicker();
  final ClasificadorSaludService _clasificador = ClasificadorSaludService();

  bool _modeloCargando = true;
  bool _modeloDisponible = false;

  XFile? _archivoImagen;
  Uint8List? _bytesImagen;
  Map<String, dynamic>? _resultado;

  bool _procesando = false;
  String? _mensajeError;

  @override
  void initState() {
    super.initState();
    _inicializarModelo();
  }

  Future<void> _inicializarModelo() async {
    try {
      await _clasificador.inicializar();

      if (!mounted) {
        return;
      }

      setState(() {
        _modeloCargando = false;
        _modeloDisponible = true;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _modeloCargando = false;
        _modeloDisponible = false;
        _mensajeError = 'No fue posible cargar el modelo local: $error';
      });
    }
  }

  @override
  void dispose() {
    _clasificador.cerrar();
    super.dispose();
  }

  Future<void> _seleccionarImagen(ImageSource origen) async {
    try {
      final XFile? imagen = await _selectorImagen.pickImage(
        source: origen,
        imageQuality: 90,
        maxWidth: 1800,
      );

      if (imagen == null) {
        return;
      }

      final Uint8List bytes = await imagen.readAsBytes();

      if (!mounted) {
        return;
      }

      setState(() {
        _archivoImagen = imagen;
        _bytesImagen = bytes;
        _resultado = null;
        _mensajeError = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _mensajeError = 'No fue posible obtener la fotografía: $error';
      });
    }
  }

  Map<String, double> _extraerProbabilidades(Map<String, dynamic> resultado) {
    final Map<String, double> probabilidades = <String, double>{};
    final dynamic probabilidadesOriginales = resultado['probabilidades'];

    if (probabilidadesOriginales is Map) {
      for (final MapEntry<dynamic, dynamic> entrada
          in probabilidadesOriginales.entries) {
        probabilidades[entrada.key.toString()] = (entrada.value as num? ?? 0)
            .toDouble();
      }
    }

    return probabilidades;
  }

  Future<void> _guardarResultadoEnHistorial(
    Map<String, dynamic> resultado,
  ) async {
    final SharedPreferences preferencias =
        await SharedPreferences.getInstance();

    final List<String> historial =
        preferencias.getStringList(_claveHistorial) ?? <String>[];

    final RegistroDiagnostico registro = RegistroDiagnostico(
      fecha: DateTime.now(),
      nombreArchivo: _archivoImagen?.name ?? 'Fotografía sin nombre',
      estado: resultado['estado_salud_vegetal']?.toString() ?? 'no_determinada',
      confianza: (resultado['confianza'] as num? ?? 0).toDouble(),
      probabilidades: _extraerProbabilidades(resultado),
      recomendacion: resultado['recomendacion']?.toString() ?? '',
      advertencia: resultado['advertencia']?.toString() ?? '',
    );

    final List<String> nuevoHistorial = <String>[
      jsonEncode(registro.toJson()),
      ...historial,
    ];

    if (nuevoHistorial.length > 30) {
      nuevoHistorial.removeRange(30, nuevoHistorial.length);
    }

    await preferencias.setStringList(_claveHistorial, nuevoHistorial);
  }

  Future<void> _analizarImagen() async {
    if (_archivoImagen == null || _bytesImagen == null) {
      setState(() {
        _mensajeError = 'Primero debe tomar o seleccionar una fotografía.';
      });
      return;
    }

    if (!_modeloDisponible) {
      setState(() {
        _mensajeError = 'El modelo local todavía no está disponible.';
      });
      return;
    }

    setState(() {
      _procesando = true;
      _mensajeError = null;
      _resultado = null;
    });

    try {
      final Map<String, dynamic> datos = await _clasificador.analizar(
        _bytesImagen!,
        umbralConfianza: ClasificadorSaludService.umbralConfianzaV3,
      );

      try {
        await _guardarResultadoEnHistorial(datos);
      } catch (_) {
        // El análisis se muestra aunque el historial no pueda guardarse.
      }

      if (!mounted) {
        return;
      }

      setState(() {
        _resultado = datos;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _mensajeError = 'No fue posible realizar el análisis local: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _procesando = false;
        });
      }
    }
  }

  void _nuevoAnalisis() {
    setState(() {
      _archivoImagen = null;
      _bytesImagen = null;
      _resultado = null;
      _mensajeError = null;
    });
  }

  Future<void> _abrirHistorial() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => const PantallaHistorial(),
      ),
    );
  }

  Widget _construirResultado() {
    final Map<String, dynamic>? resultado = _resultado;

    if (resultado == null) {
      return const SizedBox.shrink();
    }

    final String estado =
        resultado['estado_salud_vegetal']?.toString() ?? 'no_determinada';

    final double confianza = (resultado['confianza'] as num? ?? 0).toDouble();

    final Map<String, double> probabilidades = _extraerProbabilidades(
      resultado,
    );

    final Color color = colorEstado(estado);
    final String? recomendacion = resultado['recomendacion']?.toString();
    final bool mostrarRecomendacion =
        recomendacion != null && recomendacion.isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(top: 20),
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              'Resultado del análisis',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color.withValues(alpha: 0.35)),
              ),
              child: Column(
                children: <Widget>[
                  Icon(iconoEstado(estado), size: 46, color: color),
                  const SizedBox(height: 8),
                  Text(
                    formatearEstado(estado),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: color,
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Confianza: ${(confianza * 100).toStringAsFixed(2)} %',
                    style: const TextStyle(fontSize: 16),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Probabilidades',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            ...probabilidades.entries.map((MapEntry<String, double> entrada) {
              final double valor = entrada.value;

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${formatearEstado(entrada.key)}: '
                      '${(valor * 100).toStringAsFixed(2)} %',
                    ),
                    const SizedBox(height: 5),
                    LinearProgressIndicator(
                      value: valor.clamp(0.0, 1.0),
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ],
                ),
              );
            }),
            if (mostrarRecomendacion) ...<Widget>[
              const SizedBox(height: 8),
              const Text(
                'Recomendación',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(recomendacion, style: const TextStyle(height: 1.4)),
              const SizedBox(height: 15),
            ] else
              const SizedBox(height: 15),
            Text(
              resultado['advertencia']?.toString() ?? '',
              style: const TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _nuevoAnalisis,
              icon: const Icon(Icons.refresh),
              label: const Text('Realizar otro análisis'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Salud vegetal del plátano'),
        centerTitle: true,
        actions: <Widget>[
          IconButton(
            tooltip: 'Historial de análisis',
            onPressed: _abrirHistorial,
            icon: const Icon(Icons.history),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 650),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Text(
                    'Escanee una hoja de plátano',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Coloque una sola hoja dentro del encuadre, '
                    'utilice buena iluminación y evite movimientos.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black54, height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF237A3B).withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          _modeloDisponible
                              ? Icons.offline_bolt_outlined
                              : Icons.hourglass_top,
                          size: 19,
                          color: const Color(0xFF237A3B),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _modeloDisponible
                                ? 'Modo sin Internet disponible'
                                : 'Preparando el modelo local',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF237A3B),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    height: 330,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.black12),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _bytesImagen == null
                        ? const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Icon(
                                Icons.document_scanner_outlined,
                                size: 78,
                                color: Colors.black38,
                              ),
                              SizedBox(height: 12),
                              Text(
                                'No se ha seleccionado una fotografía',
                                style: TextStyle(color: Colors.black54),
                              ),
                            ],
                          )
                        : Image.memory(
                            _bytesImagen!,
                            fit: BoxFit.contain,
                            width: double.infinity,
                          ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _procesando
                              ? null
                              : () => _seleccionarImagen(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Cámara'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _procesando
                              ? null
                              : () => _seleccionarImagen(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Galería'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed:
                        _procesando ||
                            _bytesImagen == null ||
                            !_modeloDisponible
                        ? null
                        : _analizarImagen,
                    icon: _procesando
                        ? const SizedBox(
                            width: 19,
                            height: 19,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.analytics_outlined),
                    label: Text(
                      _modeloCargando
                          ? 'Cargando modelo local...'
                          : _procesando
                          ? 'Analizando sin Internet...'
                          : 'Analizar salud vegetal',
                    ),
                  ),
                  if (_mensajeError != null) ...<Widget>[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Text(
                        _mensajeError!,
                        style: TextStyle(color: Colors.red.shade800),
                      ),
                    ),
                  ],
                  _construirResultado(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PantallaHistorial extends StatefulWidget {
  const PantallaHistorial({super.key});

  @override
  State<PantallaHistorial> createState() => _PantallaHistorialState();
}

class _PantallaHistorialState extends State<PantallaHistorial> {
  late Future<List<RegistroDiagnostico>> _historial;

  @override
  void initState() {
    super.initState();
    _historial = _cargarHistorial();
  }

  Future<List<RegistroDiagnostico>> _cargarHistorial() async {
    final SharedPreferences preferencias =
        await SharedPreferences.getInstance();

    final List<String> registros =
        preferencias.getStringList(_claveHistorial) ?? <String>[];

    final List<RegistroDiagnostico> historial = <RegistroDiagnostico>[];

    for (final String registroCodificado in registros) {
      try {
        final dynamic datos = jsonDecode(registroCodificado);

        if (datos is Map<String, dynamic>) {
          historial.add(RegistroDiagnostico.fromJson(datos));
        }
      } catch (_) {
        // Los registros dañados se omiten sin cerrar la aplicación.
      }
    }

    return historial;
  }

  void _recargarHistorial() {
    setState(() {
      _historial = _cargarHistorial();
    });
  }

  Future<void> _eliminarHistorial() async {
    final bool? confirmar = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Eliminar historial'),
          content: const Text(
            '¿Está seguro de eliminar todos los análisis guardados?',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Eliminar'),
            ),
          ],
        );
      },
    );

    if (confirmar != true) {
      return;
    }

    final SharedPreferences preferencias =
        await SharedPreferences.getInstance();

    await preferencias.remove(_claveHistorial);

    if (!mounted) {
      return;
    }

    _recargarHistorial();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('El historial fue eliminado.')),
    );
  }

  Widget _construirRegistro(RegistroDiagnostico registro) {
    final Color color = colorEstado(registro.estado);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(iconoEstado(registro.estado), color: color),
        ),
        title: Text(
          formatearEstado(registro.estado),
          style: TextStyle(color: color, fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '${formatearFecha(registro.fecha)} · '
          '${(registro.confianza * 100).toStringAsFixed(2)} %',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Archivo: ${registro.nombreArchivo}',
            style: const TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 14),
          const Text(
            'Probabilidades',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          ...registro.probabilidades.entries.map((
            MapEntry<String, double> entrada,
          ) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '${formatearEstado(entrada.key)}: '
                '${(entrada.value * 100).toStringAsFixed(2)} %',
              ),
            );
          }),
          if (registro.recomendacion.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            const Text(
              'Recomendación',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(registro.recomendacion, style: const TextStyle(height: 1.4)),
          ],
          if (registro.advertencia.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              registro.advertencia,
              style: const TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: Colors.black54,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Historial de análisis'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Eliminar historial',
            onPressed: _eliminarHistorial,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<List<RegistroDiagnostico>>(
          future: _historial,
          builder:
              (
                BuildContext context,
                AsyncSnapshot<List<RegistroDiagnostico>> snapshot,
              ) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No fue posible cargar el historial.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                final List<RegistroDiagnostico> historial =
                    snapshot.data ?? <RegistroDiagnostico>[];

                if (historial.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(Icons.history, size: 72, color: Colors.black38),
                          SizedBox(height: 14),
                          Text(
                            'Todavía no existen análisis guardados.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 17,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: historial.length,
                  itemBuilder: (BuildContext context, int indice) {
                    return _construirRegistro(historial[indice]);
                  },
                );
              },
        ),
      ),
    );
  }
}

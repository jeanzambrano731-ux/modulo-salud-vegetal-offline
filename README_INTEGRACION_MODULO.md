# Integracion del modulo Salud Vegetal V3

Este repositorio contiene el modulo Flutter offline de Salud Vegetal para diagnosticar hojas de platano con el modelo ResNetVD34 + DANN V3. Esta preparado para integrarse en una aplicacion Flutter principal sin convertirlo en una aplicacion independiente.

## Contenido del modulo

- Pantalla principal: `lib/main.dart`, clase `PantallaDiagnostico`.
- Servicio clasificador: `lib/services/clasificador_salud_service.dart`.
- Modelo V3 candidato: `assets/models/modelo_salud_vegetal_v3_candidate.tflite`.
- Etiquetas V3: `assets/models/labels_v3_candidate.txt`.
- Pruebas: `test/clasificador_salud_service_test.dart` y `test/widget_test.dart`.
- Modelo V2 de respaldo conservado: `assets/models/modelo_salud_vegetal.tflite` y `assets/models/labels.txt`.

## Dependencias Flutter

Agrega estas dependencias si la aplicacion principal no las tiene:

```yaml
dependencies:
  image_picker: ^1.2.3
  shared_preferences: ^2.5.5
  tflite_flutter: ^0.12.1
  image: ^4.8.0
```

Registra los assets V3 y, si deseas mantener respaldo local, tambien los V2:

```yaml
flutter:
  assets:
    - assets/models/modelo_salud_vegetal.tflite
    - assets/models/labels.txt
    - assets/models/modelo_salud_vegetal_v3_candidate.tflite
    - assets/models/labels_v3_candidate.txt
```

## Permisos Android

El modulo funciona offline. Para camara y galeria, el permiso requerido en `android/app/src/main/AndroidManifest.xml` es:

```xml
<uses-permission android:name="android.permission.CAMERA" />

<uses-feature
    android:name="android.hardware.camera"
    android:required="false" />
```

No requiere `INTERNET` para inferencia. Si la aplicacion principal usa red por otros modulos, ese permiso debe justificarse en la app principal, no en este modulo offline.

## Abrir la pantalla desde la app principal

Importa la pantalla del modulo y navega con `MaterialPageRoute`:

```dart
import 'package:app_salud_vegetal/main.dart' show PantallaDiagnostico;

Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => const PantallaDiagnostico(),
  ),
);
```

Si la app principal ya tiene su propio `MaterialApp`, no uses `AplicacionSaludVegetal` como raiz. Usa directamente `PantallaDiagnostico`.

## Uso de camara, galeria y modo offline

La pantalla permite tomar una foto con la camara o seleccionar una imagen desde la galeria mediante `image_picker`. La imagen se procesa localmente a 224 x 224 RGB y se ejecuta con `tflite_flutter`, sin enviar datos a servidores y sin requerir Internet.

## Orden exacto de clases

El modelo V3 entrega exactamente tres probabilidades en este orden:

```text
0 saludable
1 salud_comprometida
2 no_platano
```

El servicio valida este orden al cargar `labels_v3_candidate.txt`. Si el archivo de etiquetas no coincide, el modulo detiene la inicializacion del modelo.

## Regla de decision V3

Umbral aprobado: `0.50`.

- Si la clase ganadora es `no_platano`, se muestra `Imagen no reconocida`.
- Si gana `saludable` o `salud_comprometida`, pero la confianza es menor que `0.50`, se muestra `Imagen no reconocida`.
- En los demas casos, se muestra el diagnostico y la confianza.
- Cuando el resultado es `Imagen no reconocida`, no se muestran recomendaciones de salud vegetal.

## Validacion local

Ultima validacion ejecutada antes de preparar el commit:

```text
flutter analyze
No issues found.

flutter test
All tests passed. 6 pruebas ejecutadas.
```

## Notas para integracion

- El modulo no depende de datasets, checkpoints, entornos virtuales ni rutas locales de entrenamiento.
- Los modelos `.tflite` deben versionarse con Git LFS.
- No incluir APK/AAB generados en el repositorio.
- El APK debug se genera localmente con `flutter build apk --debug` cuando el integrador necesite probar en telefono.

import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;
import '../models/detection_result.dart';
import '../models/model_info.dart';

/// Servicio para cargar y usar modelos YOLO TFLite
class YoloService {
  Interpreter? _interpreter;
  ModelInfo? _modelInfo;
  List<String> _labels = [];
  bool _isInitialized = false;

  bool get isInitialized => _isInitialized;
  ModelInfo? get modelInfo => _modelInfo;
  List<String> get labels => _labels;

  /// Inicializa un modelo YOLO
  Future<bool> initializeModel(String modelPath, String labelsPath) async {
    try {
      // Cerrar modelo anterior si existe
      await dispose();
      
      // Cargar etiquetas
      await _loadLabels(labelsPath);
      
      // Cargar modelo TFLite
      _interpreter = await Interpreter.fromAsset(modelPath);
      
      // Obtener información del modelo
      final inputShape = _interpreter!.getInputTensors()[0].shape;
      final outputShape = _interpreter!.getOutputTensors()[0].shape;

      // Extraer nombre del modelo desde la ruta
      final modelName = modelPath.split('/').last.replaceAll('.tflite', '');
      
      _modelInfo = ModelInfo(
        name: modelName,
        modelPath: modelPath,
        labelsPath: labelsPath,
        inputShape: inputShape,
        outputShape: outputShape,
        labels: _labels,
      );
      
      _isInitialized = true;
      print('✓ Modelo YOLO cargado: ${_modelInfo!.name}');
      print('  Input shape: $inputShape');
      print('  Output shape: $outputShape');
      print('  Clases: ${_labels.length}');

      return true;
    } catch (e) {
      print('✗ Error inicializando modelo: $e');
      _isInitialized = false;
      return false;
    }
  }

  /// Carga las etiquetas desde un archivo de texto
  Future<void> _loadLabels(String labelsPath) async {
    try {
      final labelsContent = await rootBundle.loadString(labelsPath);
      _labels = labelsContent
          .split('\n')
          .where((label) => label.trim().isNotEmpty)
          .toList();
    } catch (e) {
      print('Error cargando etiquetas: $e');
      _labels = [];
    }
  }

  /// Detecta objetos en una imagen
  Future<List<DetectionResult>> detectObjects(Uint8List imageBytes) async {
    if (!_isInitialized || _interpreter == null) {
      throw Exception('Modelo no inicializado');
    }

    try {
      // 1. Decodificar imagen
      final image = img.decodeImage(imageBytes);
      if (image == null) {
        print('Error: No se pudo decodificar la imagen');
        return [];
      }

      // 2. Preprocesar imagen (usar interpolación más rápida)
      final inputSize = _modelInfo!.inputShape[1]; // Típicamente 640
      final resizedImage = img.copyResize(
        image,
        width: inputSize,
        height: inputSize,
        interpolation: img.Interpolation.linear, // Más rápido que cubic
      );

      // 3. Convertir a tensor normalizado (RGB, valores 0-1)
      final inputTensor = _imageToTensor(resizedImage, inputSize);

      // 4. Preparar buffer de salida
      final outputShape = _modelInfo!.outputShape;
      var outputBuffer = _createOutputBuffer(outputShape);

      // 5. Ejecutar inferencia
      _interpreter!.run(inputTensor, outputBuffer);
      
      // 6. Procesar salidas
      final flatOutput = _flattenOutput(outputBuffer, outputShape);
      
      // Logging para debug
      print('📊 Información de salida del modelo:');
      print('   Output shape: $outputShape');
      print('   Tamaño flat output: ${flatOutput.length}');
      if (flatOutput.isNotEmpty) {
        print('   Primeros 10 valores: ${flatOutput.take(10).toList()}');
        print('   Valores máximos: ${flatOutput.reduce((a, b) => a > b ? a : b)}');
        print('   Valores mínimos: ${flatOutput.reduce((a, b) => a < b ? a : b)}');
      }
      
      final detections = _processOutputs(
        flatOutput,
        image.width,
        image.height,
        outputShape,
      );
      
      // 7. Aplicar NMS (Non-Maximum Suppression)
      final filteredDetections = applyNMS(detections, 0.45);

      return filteredDetections;
    } catch (e, stackTrace) {
      print('✗ Error en detección: $e');
      print('Stack trace: $stackTrace');
      return [];
    }
  }

  /// Convierte una imagen a tensor normalizado
  List<List<List<List<double>>>> _imageToTensor(img.Image image, int size) {
    final tensor = List.generate(
      1,
      (_) => List.generate(
        size,
        (_) => List.generate(
          size,
          (_) => List.filled(3, 0.0),
        ),
      ),
    );

    for (int y = 0; y < size; y++) {
      for (int x = 0; x < size; x++) {
        final pixel = image.getPixel(x, y);
        tensor[0][y][x][0] = pixel.r / 255.0; // R
        tensor[0][y][x][1] = pixel.g / 255.0; // G
        tensor[0][y][x][2] = pixel.b / 255.0; // B
      }
    }

    return tensor;
  }

  /// Crea el buffer de salida según el shape
  dynamic _createOutputBuffer(List<int> outputShape) {
    if (outputShape.length == 3) {
      final batch = outputShape[0];
      final attributes = outputShape[1];
      final predictions = outputShape[2];
      return List.generate(
        batch,
        (_) => List.generate(
          attributes,
          (_) => List.filled(predictions, 0.0),
        ),
      );
    } else {
      final outputSize = outputShape.reduce((a, b) => a * b);
      return [List.filled(outputSize, 0.0)];
    }
  }

  /// Aplana el output multidimensional
  List<double> _flattenOutput(dynamic output, List<int> shape) {
    final result = <double>[];
    
    void flatten(dynamic item) {
      if (item is List) {
        for (var element in item) {
          flatten(element);
        }
      } else {
        result.add((item as num).toDouble());
      }
    }
    
    flatten(output);
    return result;
  }

  /// Procesa las salidas del modelo YOLO
  List<DetectionResult> _processOutputs(
    List<double> output,
    int imageWidth,
    int imageHeight,
    List<int> outputShape,
  ) {
    final detections = <DetectionResult>[];
    final numClasses = _labels.length;
    
    print('🔍 Procesando salidas del modelo:');
    print('   Número de clases: $numClasses');
    print('   Output shape: $outputShape');
    print('   Tamaño output: ${output.length}');
    
    // Determinar número de predicciones y formato
    int numPredictions = 0;
    int attributesPerPrediction = 4 + numClasses; // x, y, w, h + scores de clases
    bool isAttributesFirstFormat = false; // [batch, attributes, predictions]
    
    if (outputShape.length >= 3) {
      // Formato: [batch, attributes, predictions] o [batch, predictions, attributes]
      if (outputShape[1] == attributesPerPrediction) {
        // Formato: [batch, attributes, predictions] - TU MODELO USA ESTE
        numPredictions = outputShape[2];
        isAttributesFirstFormat = true;
        print('   Formato detectado: [batch, attributes, predictions]');
        print('   Esto significa: ${outputShape[1]} atributos × ${outputShape[2]} predicciones');
      } else if (outputShape[2] == attributesPerPrediction) {
        // Formato: [batch, predictions, attributes] - MÁS COMÚN EN YOLO
        numPredictions = outputShape[1];
        isAttributesFirstFormat = false;
        print('   Formato detectado: [batch, predictions, attributes]');
      } else {
        numPredictions = outputShape[2];
        print('   Formato asumido: [batch, ?, predictions]');
      }
    } else {
      numPredictions = output.length ~/ attributesPerPrediction;
      print('   Formato plano, predicciones calculadas: $numPredictions');
    }
    
    if (numPredictions == 0 || numPredictions > 100000) {
      print('   ⚠️ Número de predicciones inválido: $numPredictions');
      return detections;
    }
    
    print('   Número de predicciones: $numPredictions');
    
    // Umbral de confianza inicial (ajustado para scores muy pequeños del modelo)
    // Los valores raw son ~0.000005, que son probabilidades extremadamente bajas
    // Reducimos el umbral para capturar estas detecciones, pero luego las filtramos por tamaño
    // NOTA: Este umbral es solo para pasar la primera fase; las validaciones geométricas filtran falsos positivos
    final confidenceThreshold = 0.0; // 0% - Sin umbral inicial, todas las predicciones pasan para validación geométrica
    
    // Detectar si es modelo APG (tiene desequilibrio de clases: NA tiene más ejemplos que LED)
    final isAPGModel = numClasses == 2 && 
                      _labels.length >= 2 &&
                      _labels.length > 0 && _labels[0].contains('APG_NA') && 
                      _labels.length > 1 && _labels[1].contains('APG_LED');
    
    if (isAPGModel) {
      print('   ⚖️ Modelo APG detectado - Aplicando compensación de desequilibrio de clases:');
      print('      - LED (índice 1): Multiplicador 2.5x, umbral muy bajo');
      print('      - NA (índice 0): Sin multiplicador, umbral ligeramente más alto');
    }

    // Intentar ambos formatos de procesamiento
    int detectionsFound = 0;
    int validPredictions = 0;
    int rejectedByThreshold = 0;
    int rejectedByBbox = 0;
    
    // FORMATO 1: [batch, attributes, predictions] - TU MODELO USA ESTE
    // Estructura aplanada: [x1...x8400, y1...y8400, w1...w8400, h1...h8400, class1_1...class1_8400, class2_1...class2_8400]
    if (isAttributesFirstFormat && outputShape.length >= 3) {
      print('   Procesando con formato [batch, attributes, predictions]');
      print('   Estructura: ${outputShape[1]} atributos × ${outputShape[2]} predicciones');
      
      // Mostrar algunos valores de ejemplo para debug
      if (numPredictions > 0) {
        print('   ⚠️⚠️⚠️ VALORES DE EJEMPLO (PRIMERA PREDICCIÓN) ⚠️⚠️⚠️');
        print('     x[0]: ${output[0]}');
        print('     y[0]: ${output[numPredictions]}');
        print('     w[0]: ${output[2 * numPredictions]}');
        print('     h[0]: ${output[3 * numPredictions]}');
        print('     class1[0]: ${output[4 * numPredictions]}');
        print('     class2[0]: ${output[5 * numPredictions]}');
        
        // Calcular valores normalizados y scores convertidos
        final inputSize = _modelInfo!.inputShape[1];
        final xNorm = output[0] / inputSize;
        final yNorm = output[numPredictions] / inputSize;
        final wNorm = output[2 * numPredictions] / inputSize;
        final hNorm = output[3 * numPredictions] / inputSize;
        final class1Raw = output[4 * numPredictions];
        final class2Raw = output[5 * numPredictions];
        
        // Determinar si son logits o probabilidades
        double class1Prob, class2Prob;
        if (class1Raw.abs() > 1.0 || class1Raw < 0) {
          class1Prob = 1.0 / (1.0 + math.exp(-class1Raw.clamp(-15.0, 15.0)));
        } else {
          class1Prob = class1Raw.clamp(0.0, 1.0);
        }
        if (class2Raw.abs() > 1.0 || class2Raw < 0) {
          class2Prob = 1.0 / (1.0 + math.exp(-class2Raw.clamp(-15.0, 15.0)));
        } else {
          class2Prob = class2Raw.clamp(0.0, 1.0);
        }
        
        print('   ⚠️⚠️⚠️ VALORES NORMALIZADOS Y SCORES ⚠️⚠️⚠️');
        print('     x normalizado: $xNorm');
        print('     y normalizado: $yNorm');
        print('     w normalizado: $wNorm');
        print('     h normalizado: $hNorm');
        print('     class1 RAW: $class1Raw → probabilidad: $class1Prob (${(class1Prob * 100).toStringAsFixed(1)}%)');
        print('     class2 RAW: $class2Raw → probabilidad: $class2Prob (${(class2Prob * 100).toStringAsFixed(1)}%)');
        print('   ⚠️⚠️⚠️ FIN VALORES ⚠️⚠️⚠️');
      }
      
      final inputSize = _modelInfo!.inputShape[1]; // Típicamente 640
      
      for (int i = 0; i < numPredictions; i++) {
        try {
          // En formato [batch, attributes, predictions], los datos están organizados así:
          // output[0 * numPredictions + i] = x de predicción i
          // output[1 * numPredictions + i] = y de predicción i
          // output[2 * numPredictions + i] = w de predicción i
          // output[3 * numPredictions + i] = h de predicción i
          // output[4 * numPredictions + i] = class1_score de predicción i
          // output[5 * numPredictions + i] = class2_score de predicción i
          
          final xIdx = 0 * numPredictions + i;
          final yIdx = 1 * numPredictions + i;
          final wIdx = 2 * numPredictions + i;
          final hIdx = 3 * numPredictions + i;
          
          if (xIdx >= output.length || yIdx >= output.length || 
              wIdx >= output.length || hIdx >= output.length) break;
          
          // Extraer coordenadas (pueden estar en píxeles o normalizadas)
          double xCenter = output[xIdx];
          double yCenter = output[yIdx];
          double width = output[wIdx];
          double height = output[hIdx];
          
          // SIEMPRE normalizar coordenadas (el modelo YOLO11 devuelve coordenadas en píxeles)
          // Convertir de píxeles (relativos a inputSize) a normalizado (0-1)
          xCenter = xCenter / inputSize;
          yCenter = yCenter / inputSize;
          width = width / inputSize;
          height = height / inputSize;
          
          // Validar que las coordenadas estén en rango razonable después de normalizar
          // Permitir un margen más amplio para errores de redondeo y valores extremos
          if (xCenter < -0.5 || xCenter > 1.5 || yCenter < -0.5 || yCenter > 1.5 ||
              width <= 0 || height <= 0 || width > 3.0 || height > 3.0) {
            // Coordenadas completamente fuera de rango, saltar esta predicción
            if (i < 3) {
              print('     Predicción $i rechazada: coordenadas fuera de rango (x:${xCenter.toStringAsFixed(3)}, y:${yCenter.toStringAsFixed(3)}, w:${width.toStringAsFixed(3)}, h:${height.toStringAsFixed(3)})');
            }
            continue;
          }
          
          // Asegurar que las coordenadas estén en rango [0, 1] para evitar problemas
          xCenter = xCenter.clamp(0.0, 1.0);
          yCenter = yCenter.clamp(0.0, 1.0);
          width = width.clamp(0.001, 1.0);
          height = height.clamp(0.001, 1.0);
          
          // Detectar si es modelo APG (tiene desequilibrio de clases: NA tiene más ejemplos que LED)
          final isAPGModel = numClasses == 2 && 
                            _labels.length >= 2 &&
                            _labels[0].contains('APG_NA') && 
                            _labels[1].contains('APG_LED');
          
          // Encontrar clase con mayor probabilidad
          double maxClassScore = 0.0;
          int bestClassIndex = 0;
          
          for (int c = 0; c < numClasses; c++) {
            final classIdx = (4 + c) * numPredictions + i;
            if (classIdx < output.length) {
              double classScore = output[classIdx];
              
              // Los valores muy pequeños (0.000005) probablemente son probabilidades ya normalizadas
              // pero muy bajas. NO aplicar sigmoid porque convertiría valores cercanos a 0 en ~0.5
              
              // Si el valor es muy pequeño (< 0.001), probablemente ya es una probabilidad
              // Si es negativo o muy grande, aplicar sigmoid
              if (classScore < 0 || classScore.abs() > 10.0) {
                // Es un logit, aplicar sigmoid
                classScore = 1.0 / (1.0 + math.exp(-classScore.clamp(-15.0, 15.0)));
              } else if (classScore > 1.0) {
                // Valor grande positivo, aplicar sigmoid
                classScore = 1.0 / (1.0 + math.exp(-classScore.clamp(-15.0, 15.0)));
              } else {
                // Ya es una probabilidad (0-1), usar directamente
                // Los valores muy pequeños (0.000005) son probabilidades muy bajas, no logits
                classScore = classScore.clamp(0.0, 1.0);
              }
              
              // COMPENSACIÓN DE DESEQUILIBRIO DE CLASES PARA MODELO APG
              // LED (índice 1) tuvo menos ejemplos en entrenamiento, aplicar multiplicador
              if (isAPGModel && c == 1) {
                // Multiplicador 2.5x para LED (índice 1) para compensar desequilibrio
                classScore = classScore * 2.5;
                // Limitar a 1.0 para no exceder el rango de probabilidad
                classScore = classScore.clamp(0.0, 1.0);
              }
              
              if (classScore > maxClassScore) {
                maxClassScore = classScore;
                bestClassIndex = c;
              }
            }
          }
          
          // Umbrales ajustados por clase para modelo APG - más estrictos para reducir falsos positivos
          double classThreshold = confidenceThreshold;
          if (isAPGModel) {
            if (bestClassIndex == 1) {
              // LED (índice 1): umbral más bajo pero no cero (después del multiplicador 2.5x)
              classThreshold = 0.0001; // 0.01% después del multiplicador
            } else if (bestClassIndex == 0) {
              // NA (índice 0): umbral más alto porque tuvo más ejemplos
              classThreshold = 0.0001; // 0.01% para NA también
            }
          }
          
          // Logging para las primeras predicciones
          if (i < 10) {
            final label = bestClassIndex < _labels.length ? _labels[bestClassIndex] : 'Unknown';
            final rawScore = output[(4 + bestClassIndex) * numPredictions + i];
            final multiplier = (isAPGModel && bestClassIndex == 1) ? ' (×2.5)' : '';
            print('     🔍 Predicción $i: $label score=${(maxClassScore * 100).toStringAsFixed(6)}%$multiplier (raw: ${rawScore.toStringAsFixed(8)})');
            print('        Coordenadas normalizadas: x=${xCenter.toStringAsFixed(3)}, y=${yCenter.toStringAsFixed(3)}, w=${width.toStringAsFixed(3)}, h=${height.toStringAsFixed(3)}');
            if (maxClassScore > classThreshold) {
              print('        ✅ PASA el umbral de clase (umbral: ${(classThreshold * 100).toStringAsFixed(6)}%)');
            } else {
              print('        ❌ NO PASA el umbral de clase (umbral: ${(classThreshold * 100).toStringAsFixed(6)}%)');
            }
          }
          
          // Filtrar por umbral de confianza (ajustado por clase para modelo APG)
          if (maxClassScore > classThreshold) {
            // Escalar coordenadas a píxeles
            final scaledX = xCenter * imageWidth;
            final scaledY = yCenter * imageHeight;
            final scaledW = width * imageWidth;
            final scaledH = height * imageHeight;
            
            // Validaciones geométricas MUY estrictas para evitar falsos positivos
            // Para postes de luz (APG), deben ser altos y delgados
            final bboxArea = scaledW * scaledH;
            final aspectRatio = scaledH / scaledW;
            final maxWidth = imageWidth * 0.5; // Reducido a 50% para evitar bboxes grandes
            final maxHeight = imageHeight * 0.7; // Reducido a 70%
            final imageArea = imageWidth * imageHeight;
            
            // Validaciones MUY estrictas para modelo APG - reducir falsos positivos
            bool passesValidation = false;
            if (isAPGModel) {
              // Para postes de luz: deben ser altos (aspect ratio > 2.0) y tener tamaño razonable
              // Validaciones más estrictas para reducir falsos positivos
              passesValidation = scaledW >= 40 && scaledH >= 80 && // Tamaño mínimo más grande (40x80)
                  scaledW <= maxWidth && scaledH <= maxHeight &&
                  aspectRatio >= 2.0 && aspectRatio <= 6.0 && // Aspect ratio más estricto (2.0-6.0)
                  bboxArea >= 3200 && // Área mínima más grande (3200 píxeles = 40x80)
                  bboxArea <= imageArea * 0.3; // Área máxima reducida a 30% (más estricto)
            } else {
              // Para otros modelos, validaciones estándar
              passesValidation = scaledW >= 20 && scaledH >= 20 &&
                  scaledW <= maxWidth && scaledH <= maxHeight &&
                  aspectRatio >= 0.2 && aspectRatio <= 5.0 &&
                  bboxArea >= 400 &&
                  bboxArea <= imageArea * 0.6;
            }
            
            if (passesValidation) {
              
              final left = (scaledX - scaledW / 2).clamp(0.0, imageWidth.toDouble());
              final top = (scaledY - scaledH / 2).clamp(0.0, imageHeight.toDouble());
              final right = (scaledX + scaledW / 2).clamp(0.0, imageWidth.toDouble());
              final bottom = (scaledY + scaledH / 2).clamp(0.0, imageHeight.toDouble());
              
              // Validar que el bbox sea válido y no cubra toda la imagen
              final finalWidth = right - left;
              final finalHeight = bottom - top;
              final finalArea = finalWidth * finalHeight;
              final imageArea = imageWidth * imageHeight;
              
              if (right > left && bottom > top &&
                  finalArea >= 400 && // Área mínima final
                  finalArea <= imageArea * 0.6) { // No más del 60% de la imagen
                
                final label = bestClassIndex < _labels.length ? _labels[bestClassIndex] : 'Unknown';
                if (detectionsFound < 5) {
                  print('     ✅ Detección ${detectionsFound + 1}: $label (${(maxClassScore * 100).toStringAsFixed(2)}%) - bbox: [${left.toStringAsFixed(0)}, ${top.toStringAsFixed(0)}, ${right.toStringAsFixed(0)}, ${bottom.toStringAsFixed(0)}] (área: ${finalArea.toStringAsFixed(0)})');
                }
                detections.add(DetectionResult(
                  label: label,
                  confidence: maxClassScore,
                  left: left,
                  top: top,
                  right: right,
                  bottom: bottom,
                ));
                detectionsFound++;
                validPredictions++;
              } else {
                rejectedByBbox++;
                if (i < 3) {
                  print('     ❌ Rechazada (bbox inválido): área=${finalArea.toStringAsFixed(0)}, imagen=${imageArea.toStringAsFixed(0)}, porcentaje=${(finalArea/imageArea*100).toStringAsFixed(1)}%');
                }
              }
            } else {
              rejectedByBbox++;
              if (i < 3) {
                print('     ❌ Rechazada (validación geométrica): w=${scaledW.toStringAsFixed(0)}, h=${scaledH.toStringAsFixed(0)}, aspect=${aspectRatio.toStringAsFixed(2)}, área=${bboxArea.toStringAsFixed(0)}');
              }
            }
          } else {
            rejectedByThreshold++;
            if (rejectedByThreshold <= 5 && maxClassScore > 0.0001) {
              final label = bestClassIndex < _labels.length ? _labels[bestClassIndex] : 'Unknown';
              print('     Rechazada (umbral): $label (${(maxClassScore * 100).toStringAsFixed(3)}% < ${(confidenceThreshold * 100).toStringAsFixed(2)}%)');
            }
          }
        } catch (e) {
          if (i < 5) print('     Error procesando predicción $i: $e');
          continue;
        }
      }
    }
    // FORMATO 2: [batch, predictions, attributes] - Formato estándar YOLO alternativo
    else if (outputShape.length >= 3 && outputShape[2] == attributesPerPrediction) {
      print('   Procesando con formato estándar YOLO [batch, predictions, attributes]');
      for (int i = 0; i < numPredictions; i++) {
        try {
          final baseIdx = i * attributesPerPrediction;
          if (baseIdx + attributesPerPrediction > output.length) break;
          
          // Extraer coordenadas (normalizadas 0-1)
          final xCenter = output[baseIdx];
          final yCenter = output[baseIdx + 1];
          final width = output[baseIdx + 2];
          final height = output[baseIdx + 3];
          
          // Encontrar clase con mayor probabilidad
          double maxClassScore = 0.0;
          int bestClassIndex = 0;
          
          for (int c = 0; c < numClasses; c++) {
            final classScore = output[baseIdx + 4 + c];
            if (classScore > maxClassScore) {
              maxClassScore = classScore;
              bestClassIndex = c;
            }
          }
          
          // Filtrar por umbral de confianza
          if (maxClassScore > confidenceThreshold) {
            // Escalar coordenadas a píxeles
            final scaledX = xCenter * imageWidth;
            final scaledY = yCenter * imageHeight;
            final scaledW = width * imageWidth;
            final scaledH = height * imageHeight;
            
            // Validar bbox
            if (scaledW > 5 && scaledH > 5 &&
                scaledW < imageWidth * 1.5 && scaledH < imageHeight * 1.5) {
              final left = (scaledX - scaledW / 2).clamp(0.0, imageWidth.toDouble());
              final top = (scaledY - scaledH / 2).clamp(0.0, imageHeight.toDouble());
              final right = (scaledX + scaledW / 2).clamp(0.0, imageWidth.toDouble());
              final bottom = (scaledY + scaledH / 2).clamp(0.0, imageHeight.toDouble());
              
              if (right > left && bottom > top) {
                detections.add(DetectionResult(
                  label: bestClassIndex < _labels.length
                      ? _labels[bestClassIndex]
                      : 'Unknown',
                  confidence: maxClassScore,
                  left: left,
                  top: top,
                  right: right,
                  bottom: bottom,
                ));
                detectionsFound++;
              }
            }
          }
        } catch (e) {
          continue;
        }
      }
    } else {
      // FORMATO 2: Formato por filas (fallback)
      print('   Procesando con formato por filas (fallback)');
      for (int i = 0; i < numPredictions; i++) {
        try {
          // Extraer coordenadas (normalizadas 0-1)
          final xCenter = output[i];
          final yCenter = output[numPredictions + i];
          final width = output[2 * numPredictions + i];
          final height = output[3 * numPredictions + i];
          
          // Encontrar clase con mayor probabilidad
          double maxClassScore = 0.0;
          int bestClassIndex = 0;
          
          for (int c = 0; c < numClasses; c++) {
            final idx = (4 + c) * numPredictions + i;
            if (idx < output.length) {
              final classScore = output[idx];
              if (classScore > maxClassScore) {
                maxClassScore = classScore;
                bestClassIndex = c;
              }
            }
          }
          
          // Filtrar por umbral de confianza
          if (maxClassScore > confidenceThreshold) {
            // Escalar coordenadas a píxeles
            final scaledX = xCenter * imageWidth;
            final scaledY = yCenter * imageHeight;
            final scaledW = width * imageWidth;
            final scaledH = height * imageHeight;
            
            // Validar bbox
            if (scaledW > 5 && scaledH > 5 &&
                scaledW < imageWidth * 1.5 && scaledH < imageHeight * 1.5) {
              final left = (scaledX - scaledW / 2).clamp(0.0, imageWidth.toDouble());
              final top = (scaledY - scaledH / 2).clamp(0.0, imageHeight.toDouble());
              final right = (scaledX + scaledW / 2).clamp(0.0, imageWidth.toDouble());
              final bottom = (scaledY + scaledH / 2).clamp(0.0, imageHeight.toDouble());
              
              if (right > left && bottom > top) {
                detections.add(DetectionResult(
                  label: bestClassIndex < _labels.length
                      ? _labels[bestClassIndex]
                      : 'Unknown',
                  confidence: maxClassScore,
                  left: left,
                  top: top,
                  right: right,
                  bottom: bottom,
                ));
                detectionsFound++;
              }
            }
          }
        } catch (e) {
          continue;
        }
      }
    }
    
    print('   ✅ Detecciones encontradas antes de NMS: $detectionsFound');
    if (isAttributesFirstFormat && outputShape.length >= 3) {
      print('   📊 Estadísticas:');
      print('     Válidas: $validPredictions');
      print('     Rechazadas por umbral: $rejectedByThreshold');
      print('     Rechazadas por bbox: $rejectedByBbox');
      print('     Total procesadas: ${validPredictions + rejectedByThreshold + rejectedByBbox}');
    }
    
    return detections;
  }

  /// Aplica Non-Maximum Suppression para eliminar duplicados
  List<DetectionResult> applyNMS(
    List<DetectionResult> detections, 
    double iouThreshold,
  ) {
    if (detections.isEmpty) return [];
    
    // Ordenar por confianza descendente
    final sorted = List<DetectionResult>.from(detections)
      ..sort((a, b) => b.confidence.compareTo(a.confidence));
    
    final selected = <DetectionResult>[];
    final suppressed = List<bool>.filled(sorted.length, false);
    
    for (int i = 0; i < sorted.length; i++) {
      if (suppressed[i]) continue;
      
      selected.add(sorted[i]);
      
      // Suprimir detecciones superpuestas
      for (int j = i + 1; j < sorted.length; j++) {
        if (suppressed[j]) continue;
        
        final iou = _calculateIOU(sorted[i], sorted[j]);
        if (iou > iouThreshold) {
          suppressed[j] = true;
        }
      }
    }
    
    return selected;
  }

  /// Calcula Intersection over Union (IoU)
  double _calculateIOU(DetectionResult a, DetectionResult b) {
    final intersectLeft = math.max(a.left, b.left);
    final intersectTop = math.max(a.top, b.top);
    final intersectRight = math.min(a.right, b.right);
    final intersectBottom = math.min(a.bottom, b.bottom);
    
    if (intersectRight < intersectLeft || intersectBottom < intersectTop) {
      return 0.0;
    }
    
    final intersectArea =
        (intersectRight - intersectLeft) * (intersectBottom - intersectTop);
    final areaA = a.width * a.height;
    final areaB = b.width * b.height;
    final unionArea = areaA + areaB - intersectArea;
    
    return unionArea > 0 ? intersectArea / unionArea : 0.0;
  }

  /// Libera recursos del modelo
  Future<void> dispose() async {
    _interpreter?.close();
    _interpreter = null;
    _modelInfo = null;
    _labels = [];
    _isInitialized = false;
  }
}


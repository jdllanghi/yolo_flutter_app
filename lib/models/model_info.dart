/// Información sobre un modelo YOLO cargado
class ModelInfo {
  final String name;                    // Nombre del modelo
  final String modelPath;               // Ruta al archivo .tflite
  final String labelsPath;              // Ruta al archivo de etiquetas
  final List<int> inputShape;          // Shape de entrada [batch, height, width, channels]
  final List<int> outputShape;          // Shape de salida
  final List<String> labels;            // Lista de clases que detecta
  final int numClasses;                 // Número de clases

  ModelInfo({
    required this.name,
    required this.modelPath,
    required this.labelsPath,
    required this.inputShape,
    required this.outputShape,
    required this.labels,
  }) : numClasses = labels.length;

  @override
  String toString() {
    return '$name (${numClasses} clases)';
  }
}


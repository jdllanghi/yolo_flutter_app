/// Modelo que representa una detección de objeto
class DetectionResult {
  final String label;           // Nombre de la clase detectada
  final double confidence;      // Confianza (0.0 a 1.0)
  final double left;            // Coordenada X izquierda
  final double top;             // Coordenada Y superior
  final double right;           // Coordenada X derecha
  final double bottom;          // Coordenada Y inferior

  DetectionResult({
    required this.label,
    required this.confidence,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  /// Ancho del bounding box
  double get width => right - left;

  /// Alto del bounding box
  double get height => bottom - top;

  /// Centro X del bounding box
  double get centerX => (left + right) / 2;

  /// Centro Y del bounding box
  double get centerY => (top + bottom) / 2;

  /// Confianza como porcentaje
  String get confidencePercent => '${(confidence * 100).toStringAsFixed(1)}%';

  @override
  String toString() {
    return '$label: $confidencePercent';
  }
}


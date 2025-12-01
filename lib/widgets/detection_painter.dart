import 'package:flutter/material.dart';
import '../models/detection_result.dart';

/// CustomPainter para dibujar bounding boxes y etiquetas
class DetectionPainter extends CustomPainter {
  final List<DetectionResult> detections;
  final Size imageSize;
  final Size displaySize;

  DetectionPainter({
    required this.detections,
    required this.imageSize,
    required this.displaySize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (detections.isEmpty) return;

    // Calcular escala considerando el aspect ratio
    final imageAspect = imageSize.width / imageSize.height;
    final displayAspect = displaySize.width / displaySize.height;
    
    double scaleX, scaleY;
    double offsetX = 0, offsetY = 0;
    
    if (imageAspect > displayAspect) {
      // Imagen más ancha - ajustar por altura
      scaleY = displaySize.height / imageSize.height;
      scaleX = scaleY;
      offsetX = (displaySize.width - imageSize.width * scaleX) / 2;
    } else {
      // Imagen más alta - ajustar por ancho
      scaleX = displaySize.width / imageSize.width;
      scaleY = scaleX;
      offsetY = (displaySize.height - imageSize.height * scaleY) / 2;
    }

    const expansionRatio = 0.08; // Expandir ligeramente los bounding boxes

    for (final detection in detections) {
      // Escalar coordenadas y aplicar offset
      final left = detection.left * scaleX + offsetX;
      final top = detection.top * scaleY + offsetY;
      final right = detection.right * scaleX + offsetX;
      final bottom = detection.bottom * scaleY + offsetY;

      // Obtener color según la clase
      final color = _getColorForClass(detection.label);

      // Dibujar bounding box
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0;

      var rect = Rect.fromLTRB(left, top, right, bottom);

      if (rect.width > 0 && rect.height > 0) {
        final expandedRect = Rect.fromLTRB(
          rect.left - rect.width * expansionRatio,
          rect.top - rect.height * expansionRatio,
          rect.right + rect.width * expansionRatio,
          rect.bottom + rect.height * expansionRatio,
        );

        final canvasBounds = Rect.fromLTWH(0, 0, displaySize.width, displaySize.height);
        rect = expandedRect.intersect(canvasBounds);
      }

      canvas.drawRect(rect, paint);

      // Dibujar fondo para el texto
      final textSpan = TextSpan(
        text: '${detection.label} ${detection.confidencePercent}',
        style: TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      );

      final textPainter = TextPainter(
        text: textSpan,
        textDirection: TextDirection.ltr,
      );

      textPainter.layout();

      // Fondo del texto
      final textBackground = Rect.fromLTWH(
        rect.left,
        rect.top - textPainter.height - 4,
        textPainter.width + 8,
        textPainter.height + 4,
      );

      final backgroundPaint = Paint()
        ..color = color.withOpacity(0.8)
        ..style = PaintingStyle.fill;

      canvas.drawRect(textBackground, backgroundPaint);

      // Dibujar texto
      textPainter.paint(
        canvas,
        Offset(rect.left + 4, rect.top - textPainter.height),
      );
    }
  }

  /// Obtiene un color único para cada clase
  Color _getColorForClass(String className) {
    // Colores predefinidos para clases comunes
    final colorMap = {
      'APG_LED': Colors.green,
      'APG_NA': Colors.orange,
      'person': Colors.blue,
      'car': Colors.red,
      'bicycle': Colors.cyan,
      'motorcycle': Colors.purple,
      'bus': Colors.brown,
      'truck': Colors.indigo,
      'traffic light': Colors.yellow,
      'stop sign': Colors.redAccent,
    };

    if (colorMap.containsKey(className)) {
      return colorMap[className]!;
    }

    // Generar color basado en hash para otras clases
    final hash = className.hashCode;
    return Color.fromRGBO(
      (hash & 0xFF0000) >> 16,
      (hash & 0x00FF00) >> 8,
      hash & 0x0000FF,
      1.0,
    );
  }

  @override
  bool shouldRepaint(DetectionPainter oldDelegate) {
    return detections != oldDelegate.detections ||
        imageSize != oldDelegate.imageSize ||
        displaySize != oldDelegate.displaySize;
  }
}


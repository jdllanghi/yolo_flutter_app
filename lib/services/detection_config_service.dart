import 'package:shared_preferences/shared_preferences.dart';

/// Servicio para gestionar la configuración de detección
class DetectionConfigService {
  static const String _keyConfidenceThreshold = 'confidence_threshold';
  static const String _keyNmsEnabled = 'nms_enabled';
  static const String _keyNmsIouThreshold = 'nms_iou_threshold';
  static const String _keyMaxDetections = 'max_detections';

  // Valores por defecto
  // NOTA: Balanceados para detectar objetos sin demasiados falsos positivos
  static const double defaultConfidenceThreshold = 0.0001; // 0.01% - Permite detectar objetos
  static const bool defaultNmsEnabled = true;
  static const double defaultNmsIouThreshold = 0.65; // 65% - Balanceado para eliminar duplicados
  static const int defaultMaxDetections = 20; // Permite ver más detecciones

  // Valores actuales en memoria
  double _confidenceThreshold = defaultConfidenceThreshold;
  bool _nmsEnabled = defaultNmsEnabled;
  double _nmsIouThreshold = defaultNmsIouThreshold;
  int _maxDetections = defaultMaxDetections;

  // Getters
  double get confidenceThreshold => _confidenceThreshold;
  bool get nmsEnabled => _nmsEnabled;
  double get nmsIouThreshold => _nmsIouThreshold;
  int get maxDetections => _maxDetections;

  /// Carga la configuración desde SharedPreferences
  Future<void> loadConfig() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _confidenceThreshold = prefs.getDouble(_keyConfidenceThreshold) ?? defaultConfidenceThreshold;
      _nmsEnabled = prefs.getBool(_keyNmsEnabled) ?? defaultNmsEnabled;
      _nmsIouThreshold = prefs.getDouble(_keyNmsIouThreshold) ?? defaultNmsIouThreshold;
      _maxDetections = prefs.getInt(_keyMaxDetections) ?? defaultMaxDetections;
    } catch (e) {
      print('Error cargando configuración: $e');
      // Usar valores por defecto si hay error
      _confidenceThreshold = defaultConfidenceThreshold;
      _nmsEnabled = defaultNmsEnabled;
      _nmsIouThreshold = defaultNmsIouThreshold;
      _maxDetections = defaultMaxDetections;
    }
  }

  /// Guarda el umbral de confianza
  Future<void> setConfidenceThreshold(double value) async {
    _confidenceThreshold = value.clamp(0.0, 1.0);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyConfidenceThreshold, _confidenceThreshold);
    } catch (e) {
      print('Error guardando umbral de confianza: $e');
    }
  }

  /// Guarda el estado de NMS
  Future<void> setNmsEnabled(bool enabled) async {
    _nmsEnabled = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyNmsEnabled, _nmsEnabled);
    } catch (e) {
      print('Error guardando estado de NMS: $e');
    }
  }

  /// Guarda el umbral IoU de NMS
  Future<void> setNmsIouThreshold(double value) async {
    _nmsIouThreshold = value.clamp(0.0, 1.0);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyNmsIouThreshold, _nmsIouThreshold);
    } catch (e) {
      print('Error guardando umbral IoU de NMS: $e');
    }
  }

  /// Guarda el máximo de detecciones
  Future<void> setMaxDetections(int value) async {
    _maxDetections = value.clamp(1, 100);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyMaxDetections, _maxDetections);
    } catch (e) {
      print('Error guardando máximo de detecciones: $e');
    }
  }

  /// Resetea todos los valores a los por defecto
  Future<void> resetToDefaults() async {
    await setConfidenceThreshold(defaultConfidenceThreshold);
    await setNmsEnabled(defaultNmsEnabled);
    await setNmsIouThreshold(defaultNmsIouThreshold);
    await setMaxDetections(defaultMaxDetections);
  }
}


/// Modelo para representar una foto guardada con sus detecciones
class SavedPhoto {
  final String id;
  final String imagePath;
  final String thumbnailPath;
  final List<Map<String, dynamic>> detections;
  final String modelName;
  final DateTime dateTime;
  final int detectionCount;
  final String? firebaseStoragePath; // Ruta en Firebase Storage
  final String? firebaseDocumentId; // ID del documento en Firestore
  final String? firebaseDownloadUrl; // URL de descarga de Firebase

  SavedPhoto({
    required this.id,
    required this.imagePath,
    required this.thumbnailPath,
    required this.detections,
    required this.modelName,
    required this.dateTime,
    required this.detectionCount,
    this.firebaseStoragePath,
    this.firebaseDocumentId,
    this.firebaseDownloadUrl,
  });

  /// Convierte a Map para guardar en JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'imagePath': imagePath,
      'thumbnailPath': thumbnailPath,
      'detections': detections,
      'modelName': modelName,
      'dateTime': dateTime.toIso8601String(),
      'detectionCount': detectionCount,
      'firebaseStoragePath': firebaseStoragePath,
      'firebaseDocumentId': firebaseDocumentId,
      'firebaseDownloadUrl': firebaseDownloadUrl,
    };
  }

  /// Crea desde Map (JSON)
  factory SavedPhoto.fromJson(Map<String, dynamic> json) {
    return SavedPhoto(
      id: json['id'] as String,
      imagePath: json['imagePath'] as String,
      thumbnailPath: json['thumbnailPath'] as String,
      detections: List<Map<String, dynamic>>.from(json['detections'] as List),
      modelName: json['modelName'] as String,
      dateTime: DateTime.parse(json['dateTime'] as String),
      detectionCount: json['detectionCount'] as int,
      firebaseStoragePath: json['firebaseStoragePath'] as String?,
      firebaseDocumentId: json['firebaseDocumentId'] as String?,
      firebaseDownloadUrl: json['firebaseDownloadUrl'] as String?,
    );
  }
}


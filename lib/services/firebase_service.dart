import 'dart:io';
import 'dart:typed_data';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/detection_result.dart';

/// Servicio para manejar Firebase Storage y Firestore
class FirebaseService {
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  bool _initialized = false;

  /// Inicializa Firebase
  Future<bool> initialize() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _initialized = true;
      print('✓ Firebase inicializado');
      return true;
    } catch (e) {
      print('✗ Error inicializando Firebase: $e');
      _initialized = false;
      return false;
    }
  }

  /// Sube una imagen a Firebase Storage y guarda metadata en Firestore
  Future<Map<String, dynamic>?> uploadDetection({
    required Uint8List imageBytes,
    required String modelName,
    required List<DetectionResult> detections,
  }) async {
    // Intentar inicializar si no está inicializado
    if (!_initialized) {
      print('⚠️ Firebase no inicializado, intentando inicializar...');
      final initResult = await initialize();
      if (!initResult) {
        print('❌ No se pudo inicializar Firebase');
        return null;
      }
    }

    try {
      print('📤 Iniciando subida a Firebase...');
      print('   Tamaño imagen: ${imageBytes.length} bytes');
      print('   Modelo: $modelName');
      print('   Detecciones: ${detections.length}');
      
      // 1. Generar nombre único para el archivo
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = 'deteccion_$timestamp.jpg';
      final storagePath = 'detecciones/$fileName';

      print('📁 Subiendo a Storage: $storagePath');
      
      // 2. Subir imagen a Firebase Storage
      final storageRef = _storage.ref().child(storagePath);
      final uploadTask = storageRef.putData(
        imageBytes,
        SettableMetadata(
          contentType: 'image/jpeg',
          customMetadata: {
            'model': modelName,
            'timestamp': timestamp.toString(),
          },
        ),
      );

      print('⏳ Esperando subida a Storage...');
      final snapshot = await uploadTask;
      print('✅ Imagen subida a Storage exitosamente');
      
      final downloadUrl = await snapshot.ref.getDownloadURL();
      print('🔗 URL de descarga obtenida: $downloadUrl');

      // 3. Preparar metadata para Firestore
      final metadata = {
        'modelo_usado': modelName,
        'clases_detectadas': detections.map((d) => d.label).toList(),
        'numero_objetos': detections.length,
        'fecha_hora': FieldValue.serverTimestamp(),
        'path_storage': storagePath,
        'url_download': downloadUrl,
        'timestamp': timestamp,
        'detalles': detections.map((d) => {
              'clase': d.label,
              'confianza': d.confidence,
              'bbox': {
                'left': d.left,
                'top': d.top,
                'right': d.right,
                'bottom': d.bottom,
              },
            }).toList(),
      };

      // 4. Guardar metadata en Firestore
      print('📝 Guardando metadata en Firestore...');
      final docRef = await _firestore.collection('detecciones').add(metadata);

      print('✅ Imagen subida: $storagePath');
      print('✅ Metadata guardada en Firestore con ID: ${docRef.id}');

      return {
        'success': true,
        'storagePath': storagePath,
        'downloadUrl': downloadUrl,
        'documentId': docRef.id, // ID del documento en Firestore
        'timestamp': timestamp.toString(),
      };
    } catch (e, stackTrace) {
      print('✗ Error subiendo detección: $e');
      print('Stack trace: $stackTrace');
      return null;
    }
  }

  /// Obtiene todas las detecciones guardadas
  Future<List<Map<String, dynamic>>> getDetections() async {
    if (!_initialized) {
      return [];
    }

    try {
      final snapshot = await _firestore
          .collection('detecciones')
          .orderBy('timestamp', descending: true)
          .limit(50)
          .get();

      return snapshot.docs.map((doc) => {
            'id': doc.id,
            ...doc.data(),
          }).toList();
    } catch (e) {
      print('✗ Error obteniendo detecciones: $e');
      return [];
    }
  }

  /// Elimina una detección de Storage y Firestore
  Future<bool> deleteDetection(String storagePath, String documentId) async {
    if (!_initialized) {
      return false;
    }

    try {
      // Eliminar de Storage
      await _storage.ref().child(storagePath).delete();

      // Buscar y eliminar de Firestore por timestamp o path
      try {
        // Intentar buscar por timestamp
        final timestamp = int.tryParse(documentId);
        if (timestamp != null) {
          final querySnapshot = await _firestore
              .collection('detecciones')
              .where('timestamp', isEqualTo: timestamp)
              .limit(1)
              .get();

          if (querySnapshot.docs.isNotEmpty) {
            await querySnapshot.docs.first.reference.delete();
          }
        } else {
          // Si no es timestamp, buscar por path_storage
          final querySnapshot = await _firestore
              .collection('detecciones')
              .where('path_storage', isEqualTo: storagePath)
              .limit(1)
              .get();

          if (querySnapshot.docs.isNotEmpty) {
            await querySnapshot.docs.first.reference.delete();
          }
        }
      } catch (e) {
        print('⚠️ Error buscando documento en Firestore: $e');
      }

      print('✓ Detección eliminada de Firebase');
      return true;
    } catch (e) {
      print('✗ Error eliminando detección: $e');
      return false;
    }
  }
}


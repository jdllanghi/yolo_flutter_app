import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:image/image.dart' as img;
import '../models/saved_photo.dart';
import '../models/detection_result.dart';
import 'firebase_service.dart';

/// Servicio para guardar y cargar fotos en la galería local
/// También sincroniza automáticamente con Firebase
class GalleryService {
  static const String _photosDirName = 'yolo_photos';
  static const String _thumbnailsDirName = 'thumbnails';
  static const String _metadataFileName = 'photos_metadata.json';
  
  FirebaseService? _firebaseService;
  
  /// Inicializa el servicio de Firebase
  Future<void> _ensureFirebaseInitialized() async {
    if (_firebaseService == null) {
      _firebaseService = FirebaseService();
      await _firebaseService!.initialize();
    }
  }

  /// Obtiene el directorio de fotos
  Future<Directory> _getPhotosDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    final photosDir = Directory('${appDir.path}/$_photosDirName');
    if (!await photosDir.exists()) {
      await photosDir.create(recursive: true);
    }
    return photosDir;
  }

  /// Obtiene el directorio de thumbnails
  Future<Directory> _getThumbnailsDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    final thumbnailsDir = Directory('${appDir.path}/$_thumbnailsDirName');
    if (!await thumbnailsDir.exists()) {
      await thumbnailsDir.create(recursive: true);
    }
    return thumbnailsDir;
  }

  /// Guarda una foto con sus detecciones (localmente y en Firebase)
  Future<SavedPhoto> savePhoto({
    required Uint8List imageBytes,
    required List<DetectionResult> detections,
    required String modelName,
    bool syncToFirebase = true, // Por defecto sincroniza con Firebase
  }) async {
    try {
      print('📁 Iniciando guardado local de foto...');
      
      // Generar ID único
      final id = DateTime.now().millisecondsSinceEpoch.toString();
      print('   ID generado: $id');
      
      // Obtener directorios
      print('   Obteniendo directorios...');
      final photosDir = await _getPhotosDirectory();
      final thumbnailsDir = await _getThumbnailsDirectory();
      print('   Directorio fotos: ${photosDir.path}');
      print('   Directorio thumbnails: ${thumbnailsDir.path}');
      
      // Guardar imagen original localmente
      final imageFile = File('${photosDir.path}/photo_$id.jpg');
      print('   Guardando imagen original: ${imageFile.path}');
      await imageFile.writeAsBytes(imageBytes);
      
      // Verificar que el archivo se guardó correctamente
      final fileExists = await imageFile.exists();
      final fileSize = fileExists ? await imageFile.length() : 0;
      print('   ✅ Imagen original guardada');
      print('     Existe: $fileExists');
      print('     Tamaño guardado: $fileSize bytes');
      print('     Tamaño esperado: ${imageBytes.length} bytes');
      
      if (!fileExists || fileSize != imageBytes.length) {
        throw Exception('Error: El archivo no se guardó correctamente');
      }
      
      // Crear y guardar thumbnail (200x200)
      print('   Creando thumbnail...');
      final originalImage = img.decodeImage(imageBytes);
      if (originalImage != null) {
        final thumbnail = img.copyResize(
          originalImage,
          width: 200,
          height: 200,
          interpolation: img.Interpolation.linear,
        );
        final thumbnailBytes = img.encodeJpg(thumbnail, quality: 85);
        final thumbnailFile = File('${thumbnailsDir.path}/thumb_$id.jpg');
        await thumbnailFile.writeAsBytes(thumbnailBytes);
        print('   ✅ Thumbnail guardado (${thumbnailBytes.length} bytes)');
      } else {
        print('   ⚠️ No se pudo decodificar imagen para thumbnail');
      }
      
      // Convertir detecciones a JSON
      final detectionsJson = detections.map((d) => {
        'label': d.label,
        'confidence': d.confidence,
        'left': d.left,
        'top': d.top,
        'right': d.right,
        'bottom': d.bottom,
      }).toList();
      
      // Guardar metadata local PRIMERO (antes de Firebase)
      print('   Guardando metadata local...');
      final savedPhoto = SavedPhoto(
        id: id,
        imagePath: imageFile.path,
        thumbnailPath: '${thumbnailsDir.path}/thumb_$id.jpg',
        detections: detectionsJson,
        modelName: modelName,
        dateTime: DateTime.now(),
        detectionCount: detections.length,
        firebaseStoragePath: null, // Se actualizará después si Firebase funciona
        firebaseDocumentId: null,
        firebaseDownloadUrl: null,
      );
      
      try {
        await _saveMetadata(savedPhoto);
        print('   ✅ Metadata guardada localmente');
      } catch (e) {
        print('❌ ERROR: No se pudo guardar metadata, pero la imagen está guardada');
        print('   La foto está en: ${imageFile.path}');
        print('   Puedes recargar la galería manualmente');
        // No relanzamos para que la foto al menos se guarde
      }
      
      // Verificar que todo se guardó correctamente
      final imageExists = await imageFile.exists();
      final thumbnailPath = '${thumbnailsDir.path}/thumb_$id.jpg';
      final thumbnailExists = await File(thumbnailPath).exists();
      final appDir = await getApplicationDocumentsDirectory();
      final metadataExists = await File('${appDir.path}/$_metadataFileName').exists();
      
      print('✅ Foto guardada completamente en local');
      print('   Verificación final:');
      print('     Imagen existe: $imageExists (${imageFile.path})');
      print('     Thumbnail existe: $thumbnailExists (${thumbnailPath})');
      print('     Metadata existe: $metadataExists');
      
      if (!imageExists) {
        throw Exception('Error: La imagen no se guardó correctamente en ${imageFile.path}');
      }
      
      // AHORA intentar Firebase (después de guardar localmente)
      String? firebaseStoragePath;
      String? firebaseDocumentId;
      String? firebaseDownloadUrl;
      
      if (syncToFirebase) {
        try {
          print('📤 Intentando subir foto a Firebase (después de guardado local)...');
          // Asegurar que Firebase esté inicializado
          await _ensureFirebaseInitialized();
          
          final firebaseResult = await _firebaseService!.uploadDetection(
            imageBytes: imageBytes,
            modelName: modelName,
            detections: detections,
          );
          
          if (firebaseResult != null && firebaseResult['success'] == true) {
            firebaseStoragePath = firebaseResult['storagePath'] as String?;
            firebaseDownloadUrl = firebaseResult['downloadUrl'] as String?;
            firebaseDocumentId = firebaseResult['timestamp'] as String? ?? firebaseResult['documentId'] as String?;
            print('✅ Foto sincronizada con Firebase exitosamente');
            
            // Actualizar metadata con información de Firebase
            final updatedPhoto = SavedPhoto(
              id: savedPhoto.id,
              imagePath: savedPhoto.imagePath,
              thumbnailPath: savedPhoto.thumbnailPath,
              detections: savedPhoto.detections,
              modelName: savedPhoto.modelName,
              dateTime: savedPhoto.dateTime,
              detectionCount: savedPhoto.detectionCount,
              firebaseStoragePath: firebaseStoragePath,
              firebaseDocumentId: firebaseDocumentId,
              firebaseDownloadUrl: firebaseDownloadUrl,
            );
            
            // Actualizar metadata con info de Firebase
            await _updatePhotoMetadata(updatedPhoto);
          } else {
            print('⚠️ Firebase retornó null o success=false');
          }
        } catch (e, stackTrace) {
          print('❌ Error subiendo a Firebase (foto ya guardada localmente): $e');
          print('Stack trace: $stackTrace');
          // No relanzamos el error porque la foto ya está guardada localmente
        }
      }
      
      return savedPhoto;
    } catch (e, stackTrace) {
      print('❌ Error guardando foto: $e');
      print('Stack trace: $stackTrace');
      rethrow;
    }
  }

  /// Actualiza metadata de una foto existente (para agregar info de Firebase)
  Future<void> _updatePhotoMetadata(SavedPhoto updatedPhoto) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final metadataFile = File('${appDir.path}/$_metadataFileName');
      
      if (!await metadataFile.exists()) {
        print('⚠️ No existe metadata para actualizar');
        return;
      }
      
      final content = await metadataFile.readAsString();
      final jsonList = jsonDecode(content) as List;
      
      // Buscar y actualizar la foto
      final updatedList = jsonList.map((json) {
        final photo = SavedPhoto.fromJson(json as Map<String, dynamic>);
        if (photo.id == updatedPhoto.id) {
          return updatedPhoto.toJson();
        }
        return json;
      }).toList();
      
      await metadataFile.writeAsString(jsonEncode(updatedList));
      print('✅ Metadata actualizada con info de Firebase');
    } catch (e) {
      print('⚠️ Error actualizando metadata: $e');
    }
  }

  /// Guarda metadata en JSON
  Future<void> _saveMetadata(SavedPhoto photo) async {
    try {
      print('   📝 Guardando metadata para foto ${photo.id}...');
      final appDir = await getApplicationDocumentsDirectory();
      final metadataFile = File('${appDir.path}/$_metadataFileName');
      print('   📄 Archivo metadata: ${metadataFile.path}');
      
      List<SavedPhoto> photos = [];
      
      // Cargar metadata existente
      if (await metadataFile.exists()) {
        print('   📖 Cargando metadata existente...');
        try {
          final content = await metadataFile.readAsString();
          if (content.isNotEmpty) {
            final jsonList = jsonDecode(content) as List;
            photos = jsonList.map((json) {
              try {
                return SavedPhoto.fromJson(json as Map<String, dynamic>);
              } catch (e) {
                print('   ⚠️ Error parseando foto en metadata: $e');
                return null;
              }
            }).whereType<SavedPhoto>().toList();
            print('   ✅ Fotos existentes cargadas: ${photos.length}');
          } else {
            print('   ⚠️ Archivo metadata está vacío');
          }
        } catch (e) {
          print('   ⚠️ Error leyendo metadata existente: $e');
          print('   📝 Creando nuevo archivo de metadata');
        }
      } else {
        print('   📝 No hay metadata existente, creando nuevo archivo');
      }
      
      // Agregar nueva foto al inicio (evitar duplicados)
      photos.removeWhere((p) => p.id == photo.id);
      photos.insert(0, photo);
      print('   📊 Total de fotos después de agregar: ${photos.length}');
      
      // Guardar metadata actualizada
      final jsonList = photos.map((p) => p.toJson()).toList();
      final jsonString = jsonEncode(jsonList);
      print('   💾 Escribiendo metadata (${jsonString.length} bytes)...');
      await metadataFile.writeAsString(jsonString);
      
      // Verificar que se guardó
      final saved = await metadataFile.readAsString();
      if (saved.isEmpty) {
        throw Exception('Error: El archivo de metadata quedó vacío después de guardar');
      }
      
      print('   ✅ Metadata guardada correctamente (${saved.length} bytes)');
      print('   ✅ Verificación: Archivo existe y tiene contenido');
    } catch (e, stackTrace) {
      print('❌ ERROR CRÍTICO guardando metadata: $e');
      print('Stack trace: $stackTrace');
      // Relanzamos el error para que se vea
      rethrow;
    }
  }

  /// Carga todas las fotos guardadas
  Future<List<SavedPhoto>> loadPhotos() async {
    try {
      print('📂 Cargando fotos de la galería...');
      final appDir = await getApplicationDocumentsDirectory();
      final metadataFile = File('${appDir.path}/$_metadataFileName');
      
      print('   Directorio app: ${appDir.path}');
      print('   Archivo metadata: ${metadataFile.path}');
      
      if (!await metadataFile.exists()) {
        print('   ⚠️ No existe archivo de metadata');
        return [];
      }
      
      print('   ✅ Archivo de metadata existe');
      final content = await metadataFile.readAsString();
      print('   Tamaño del archivo: ${content.length} bytes');
      
      if (content.isEmpty) {
        print('   ⚠️ Archivo de metadata está vacío');
        return [];
      }
      
      final jsonList = jsonDecode(content) as List;
      print('   Fotos en metadata: ${jsonList.length}');
      
      // Filtrar fotos que aún existen
      final photos = <SavedPhoto>[];
      int processedCount = 0;
      int existingCount = 0;
      int missingCount = 0;
      
      for (var json in jsonList) {
        try {
          processedCount++;
          final photo = SavedPhoto.fromJson(json as Map<String, dynamic>);
          final imageFile = File(photo.imagePath);
          final exists = await imageFile.exists();
          
          if (processedCount <= 5) { // Solo mostrar logs de las primeras 5 para no saturar
            print('   Foto ${photo.id}:');
            print('     Ruta: ${photo.imagePath}');
            print('     Existe: $exists');
          }
          
          if (exists) {
            photos.add(photo);
            existingCount++;
            if (processedCount <= 5) {
              print('     ✅ Agregada a la lista');
            }
          } else {
            missingCount++;
            if (processedCount <= 5) {
              print('     ❌ Archivo no existe, omitida');
            }
          }
        } catch (e) {
          print('   ❌ Error procesando foto: $e');
        }
      }
      
      print('   📊 Resumen:');
      print('     Procesadas: $processedCount');
      print('     Existentes: $existingCount');
      print('     No encontradas: $missingCount');
      
      print('✅ Total de fotos cargadas: ${photos.length}');
      return photos;
    } catch (e, stackTrace) {
      print('❌ Error cargando fotos: $e');
      print('Stack trace: $stackTrace');
      return [];
    }
  }

  /// Elimina una foto (localmente y de Firebase si está sincronizada)
  Future<bool> deletePhoto(SavedPhoto photo) async {
    try {
      // Eliminar de Firebase si está sincronizada
      if (photo.firebaseStoragePath != null && photo.firebaseDocumentId != null) {
        try {
          await _ensureFirebaseInitialized();
          await _firebaseService!.deleteDetection(
            photo.firebaseStoragePath!,
            photo.firebaseDocumentId!,
          );
          print('✓ Foto eliminada de Firebase');
        } catch (e) {
          print('⚠️ Error eliminando de Firebase: $e');
          // Continúa con eliminación local
        }
      }
      
      // Eliminar imagen original local
      final imageFile = File(photo.imagePath);
      if (await imageFile.exists()) {
        await imageFile.delete();
      }
      
      // Eliminar thumbnail local
      final thumbnailFile = File(photo.thumbnailPath);
      if (await thumbnailFile.exists()) {
        await thumbnailFile.delete();
      }
      
      // Actualizar metadata local
      final appDir = await getApplicationDocumentsDirectory();
      final metadataFile = File('${appDir.path}/$_metadataFileName');
      
      if (await metadataFile.exists()) {
        final content = await metadataFile.readAsString();
        final jsonList = jsonDecode(content) as List;
        final photos = jsonList
            .map((json) => SavedPhoto.fromJson(json as Map<String, dynamic>))
            .where((p) => p.id != photo.id)
            .toList();
        
        await metadataFile.writeAsString(jsonEncode(photos.map((p) => p.toJson()).toList()));
      }
      
      return true;
    } catch (e) {
      print('Error eliminando foto: $e');
      return false;
    }
  }

  /// Método de diagnóstico: muestra información sobre el guardado
  Future<Map<String, dynamic>> getDiagnosticInfo() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final photosDir = await _getPhotosDirectory();
      final thumbnailsDir = await _getThumbnailsDirectory();
      final metadataFile = File('${appDir.path}/$_metadataFileName');
      
      // Contar archivos
      int photoCount = 0;
      int thumbnailCount = 0;
      if (await photosDir.exists()) {
        await for (var entity in photosDir.list()) {
          if (entity is File) photoCount++;
        }
      }
      if (await thumbnailsDir.exists()) {
        await for (var entity in thumbnailsDir.list()) {
          if (entity is File) thumbnailCount++;
        }
      }
      
      // Leer metadata
      int metadataCount = 0;
      if (await metadataFile.exists()) {
        try {
          final content = await metadataFile.readAsString();
          if (content.isNotEmpty) {
            final jsonList = jsonDecode(content) as List;
            metadataCount = jsonList.length;
          }
        } catch (e) {
          print('Error leyendo metadata en diagnóstico: $e');
        }
      }
      
      return {
        'appDir': appDir.path,
        'photosDir': photosDir.path,
        'thumbnailsDir': thumbnailsDir.path,
        'metadataFile': metadataFile.path,
        'photoFiles': photoCount,
        'thumbnailFiles': thumbnailCount,
        'metadataEntries': metadataCount,
        'metadataExists': await metadataFile.exists(),
      };
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  /// Obtiene el tamaño total de la galería
  Future<int> getGallerySize() async {
    try {
      final photosDir = await _getPhotosDirectory();
      final thumbnailsDir = await _getThumbnailsDirectory();
      
      int totalSize = 0;
      
      if (await photosDir.exists()) {
        await for (var entity in photosDir.list()) {
          if (entity is File) {
            totalSize += await entity.length();
          }
        }
      }
      
      if (await thumbnailsDir.exists()) {
        await for (var entity in thumbnailsDir.list()) {
          if (entity is File) {
            totalSize += await entity.length();
          }
        }
      }
      
      return totalSize;
    } catch (e) {
      print('Error calculando tamaño: $e');
      return 0;
    }
  }
}


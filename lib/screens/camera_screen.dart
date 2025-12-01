import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import '../services/yolo_service.dart';
import '../services/gallery_service.dart';
import '../services/detection_config_service.dart';
import '../models/detection_result.dart';
import '../widgets/detection_painter.dart';
import 'gallery_screen.dart';
import 'detection_config_screen.dart';

/// Widget de cámara con zoom interactivo usando InteractiveViewer
class _CameraPreviewWithZoom extends StatefulWidget {
  final CameraController controller;
  final ValueChanged<double>? onZoomChanged;

  const _CameraPreviewWithZoom({
    required this.controller,
    this.onZoomChanged,
  });

  @override
  State<_CameraPreviewWithZoom> createState() => _CameraPreviewWithZoomState();
}

class _CameraPreviewWithZoomState extends State<_CameraPreviewWithZoom> {
  final TransformationController _transformationController = TransformationController();
  double _currentScale = 1.0;

  @override
  void initState() {
    super.initState();
    _transformationController.addListener(() {
      if (mounted) {
        final newScale = _transformationController.value.getMaxScaleOnAxis();
      setState(() {
          _currentScale = newScale;
      });
        widget.onZoomChanged?.call(newScale);
      }
    });
  }

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        SizedBox.expand(
          child: InteractiveViewer(
          transformationController: _transformationController,
          minScale: 1.0,
          maxScale: 4.0,
          child: CameraPreview(widget.controller),
          ),
        ),
        // Indicador de zoom
        if (_currentScale > 1.0)
          Positioned(
            top: 16,
            left: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${_currentScale.toStringAsFixed(1)}x',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  bool _isInitialized = false;
  bool _isProcessing = false;
  List<DetectionResult> _detections = [];
  
  final YoloService _yoloService = YoloService();
  final GalleryService _galleryService = GalleryService();
  final DetectionConfigService _configService = DetectionConfigService();
  
  int _currentModelIndex = 0;
  int _currentCameraIndex = 0;
  double _zoomLevel = 1.0;
  bool _isImagePickerOpen = false;
  bool _isNavigatingToGallery = false;

  // Modelos disponibles
  final List<Map<String, String>> _availableModels = [
    {
      'name': 'YOLOv11 APG',
      'model': 'assets/models/best_AP_YV11_float16.tflite',
      'labels': 'assets/labels/labels_yv11.txt',
    },
    {
      'name': 'YOLOv8 APG',
      'model': 'assets/models/best_AP_YV8_float16.tflite',
      'labels': 'assets/labels/labels_yv8.txt',
    },
    {
      'name': 'YOLOv11 Estructuras',
      'model': 'assets/models/Estructuras_yolo11n_float16.tflite',
      'labels': 'assets/labels/labels_estructuras.txt',
    },
  ];

  @override
  void initState() {
    super.initState();
    _configService.loadConfig();
    _initialize();
  }

  Future<void> _initialize() async {
    // Solicitar permisos
    final cameraStatus = await Permission.camera.request();
    if (!cameraStatus.isGranted) {
      setState(() {
        _isInitialized = false;
      });
      return;
    }

    // Inicializar cámara
    await _initializeCamera();

    // Cargar modelo inicial
    await _loadModel(_currentModelIndex);
  }

  Future<void> _initializeCamera() async {
    try {
      print('📷 Inicializando cámara...');
      final cameras = await availableCameras();
      print('   Cámaras disponibles: ${cameras.length}');
      
      if (cameras.isEmpty) {
        print('❌ No se encontraron cámaras');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Error: No se encontraron cámaras disponibles'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      // Usar resolución low para mejor rendimiento y evitar problemas de inicialización
      print('   Configurando cámara con resolución low...');
      _controller = CameraController(
        cameras[_currentCameraIndex],
        ResolutionPreset.low,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );

      print('   Inicializando controlador de cámara...');
      await _controller!.initialize();
      print('   ✅ Cámara inicializada correctamente');
      print('   Estado del controlador:');
      print('     - isInitialized: ${_controller!.value.isInitialized}');
      print('     - previewSize: ${_controller!.value.previewSize}');
      print('     - hasError: ${_controller!.value.hasError}');
      if (_controller!.value.hasError) {
        print('     - errorDescription: ${_controller!.value.errorDescription}');
      }
      
      if (!_controller!.value.isInitialized) {
        print('   ⚠️ La cámara no se inicializó correctamente');
        throw Exception('La cámara no se inicializó correctamente');
      }
      
      setState(() {
        _isInitialized = true;
      });
    } catch (e, stackTrace) {
      print('❌ Error inicializando cámara: $e');
      print('Stack trace: $stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error inicializando cámara: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
      setState(() {
        _isInitialized = false;
      });
    }
  }

  Future<void> _loadModel(int index) async {
    setState(() {
      _isProcessing = true;
      _detections = [];
    });

    try {
      final model = _availableModels[index];
      final success = await _yoloService.initializeModel(
        model['model']!,
        model['labels']!,
      );

      if (success) {
        print('✓ Modelo cargado: ${model['name']}');
      } else {
        print('✗ Error cargando modelo');
      }
    } catch (e) {
      print('Error cargando modelo: $e');
    }

    setState(() {
      _isProcessing = false;
    });
  }

  /// Selecciona una imagen de la galería y detecta objetos
  Future<void> _pickImageFromGallery() async {
    try {
      final ImagePicker picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
      
      if (image == null) {
        if (mounted) {
          setState(() {
            _isImagePickerOpen = false;
          });
        } else {
          _isImagePickerOpen = false;
        }
        return;
      }

      if (mounted) {
        setState(() {
          _isProcessing = true;
          _isImagePickerOpen = false;
        });
      } else {
        _isProcessing = true;
        _isImagePickerOpen = false;
      }

      final imageBytes = await image.readAsBytes();

      // Verificar que el modelo esté inicializado
      if (!_yoloService.isInitialized) {
        print('⚠️ Modelo no inicializado, intentando cargar...');
        await _loadModel(_currentModelIndex);
        if (!_yoloService.isInitialized) {
          print('❌ No se pudo inicializar el modelo');
          setState(() {
            _isProcessing = false;
          });
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Error: Modelo no cargado'),
                backgroundColor: Colors.red,
              ),
            );
          }
          return;
        }
      }

      print('🔍 Iniciando detección en imagen de galería...');
      print('   Tamaño imagen: ${imageBytes.length} bytes');
      print('   Modelo inicializado: ${_yoloService.isInitialized}');
      
      // Validar tamaño de imagen
      if (imageBytes.isEmpty) {
        throw Exception('La imagen está vacía');
      }
      
      // Validar que la imagen se pueda decodificar
      final testDecode = img.decodeImage(imageBytes);
      if (testDecode == null) {
        throw Exception('No se pudo decodificar la imagen. Verifica que sea un formato válido (JPG, PNG)');
      }
      
      print('   Dimensiones imagen: ${testDecode.width}x${testDecode.height}');
      
      // Redimensionar si es muy grande (más de 4MP puede causar problemas)
      Uint8List processedBytes = imageBytes;
      if (testDecode.width * testDecode.height > 4000000) {
        print('   ⚠️ Imagen muy grande, redimensionando...');
        final maxDimension = 2000;
        final ratio = testDecode.width > testDecode.height
            ? maxDimension / testDecode.width
            : maxDimension / testDecode.height;
        final newWidth = (testDecode.width * ratio).round();
        final newHeight = (testDecode.height * ratio).round();
        final resized = img.copyResize(testDecode, width: newWidth, height: newHeight);
        processedBytes = Uint8List.fromList(img.encodeJpg(resized, quality: 90));
        print('   ✅ Redimensionada a: ${newWidth}x${newHeight}');
      }
      
      List<DetectionResult> filteredDetections;
      try {
        filteredDetections = await _processImageDetections(processedBytes);
      } catch (e) {
        print('❌ Error en procesamiento de detecciones: $e');
        if (mounted) {
          setState(() {
            _isProcessing = false;
            _isImagePickerOpen = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error procesando imagen: ${e.toString()}'),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 4),
            ),
          );
        } else {
          _isProcessing = false;
          _isImagePickerOpen = false;
        }
        return;
      }

      setState(() {
        _detections = filteredDetections;
        _isProcessing = false;
      });

      // Guardar foto en galería local
      try {
        print('💾 Guardando foto procesada...');
        final modelName = _availableModels[_currentModelIndex]['name']!;
        final savedPhoto = await _galleryService.savePhoto(
          imageBytes: imageBytes,
          detections: filteredDetections,
          modelName: modelName,
          syncToFirebase: true,
        );
        
        print('✅ Foto guardada exitosamente');
        print('   ID: ${savedPhoto.id}');
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ Imagen procesada y guardada'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 2),
            ),
          );
        }
      } catch (e, stackTrace) {
        print('❌ Error guardando foto: $e');
        print('Stack trace: $stackTrace');
      }
    } catch (e) {
      print('Error seleccionando imagen: $e');
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _isImagePickerOpen = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      } else {
        _isProcessing = false;
        _isImagePickerOpen = false;
      }
    }
  }

  /// Toma una foto y detecta objetos (método simple y directo)
  Future<void> _takePhoto() async {
    if (_controller == null || !_controller!.value.isInitialized || _isProcessing) {
      return;
    }

    setState(() {
      _isProcessing = true;
    });

    try {
      // Tomar foto directamente (método simple)
      final image = await _controller!.takePicture();
      final imageBytes = await image.readAsBytes();

      // Verificar que el modelo esté inicializado
      if (!_yoloService.isInitialized) {
        print('⚠️ Modelo no inicializado en cámara, intentando cargar...');
        await _loadModel(_currentModelIndex);
        if (!_yoloService.isInitialized) {
          print('❌ No se pudo inicializar el modelo');
          setState(() {
            _isProcessing = false;
          });
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Error: Modelo no cargado'),
                backgroundColor: Colors.red,
              ),
            );
          }
          return;
        }
      }

      print('🔍 Iniciando detección en cámara...');
      print('   Tamaño imagen: ${imageBytes.length} bytes');
      print('   Modelo inicializado: ${_yoloService.isInitialized}');

      // Validar tamaño de imagen
      if (imageBytes.isEmpty) {
        throw Exception('La imagen está vacía');
      }

      List<DetectionResult> filteredDetections;
      try {
        filteredDetections = await _processImageDetections(imageBytes);
      } catch (e) {
        print('❌ Error en procesamiento de detecciones: $e');
        if (mounted) {
          setState(() {
            _isProcessing = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error procesando imagen: ${e.toString()}'),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 4),
            ),
          );
        } else {
          _isProcessing = false;
        }
        return;
      }

      setState(() {
        _detections = filteredDetections;
        _isProcessing = false;
      });

      // Guardar foto en galería local (también sincroniza con Firebase automáticamente)
      try {
        print('💾 Iniciando guardado de foto...');
        print('   Tamaño imagen: ${imageBytes.length} bytes');
        print('   Detecciones: ${filteredDetections.length}');
        
        final modelName = _availableModels[_currentModelIndex]['name']!;
        final savedPhoto = await _galleryService.savePhoto(
          imageBytes: imageBytes,
          detections: filteredDetections,
          modelName: modelName,
          syncToFirebase: true, // Sincroniza automáticamente con Firebase
        );
        
        print('✅ Foto guardada exitosamente');
        print('   ID: ${savedPhoto.id}');
        print('   Ruta: ${savedPhoto.imagePath}');
        print('   Thumbnail: ${savedPhoto.thumbnailPath}');
        
        // Verificar que realmente se guardó
        final imageFile = File(savedPhoto.imagePath);
        final imageExists = await imageFile.exists();
        final thumbnailFile = File(savedPhoto.thumbnailPath);
        final thumbnailExists = await thumbnailFile.exists();
        
        print('🔍 Verificación post-guardado:');
        print('   Imagen existe: $imageExists');
        print('   Thumbnail existe: $thumbnailExists');
        
        if (mounted) {
          if (imageExists) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('✅ Foto guardada en galería'),
                backgroundColor: Colors.green,
                duration: Duration(seconds: 2),
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('⚠️ Error: Foto no se guardó correctamente'),
                backgroundColor: Colors.red,
                duration: Duration(seconds: 3),
              ),
            );
          }
        }
      } catch (e, stackTrace) {
        print('❌ Error guardando foto en galería: $e');
        print('Stack trace: $stackTrace');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error guardando foto: $e'),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    } catch (e) {
      print('Error tomando foto: $e');
      setState(() {
        _isProcessing = false;
      });
    }
  }


  Future<void> _changeModel(int newIndex) async {
    if (newIndex == _currentModelIndex) return;

    // Liberar modelo anterior
    await _yoloService.dispose();

    // Cambiar índice
    setState(() {
      _currentModelIndex = newIndex;
      _detections = [];
    });

    // Cargar nuevo modelo
    await _loadModel(newIndex);
  }

  void _showModelSelector() {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Seleccionar Modelo',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            ...List.generate(_availableModels.length, (index) {
              final model = _availableModels[index];
              final isSelected = index == _currentModelIndex;
              return ListTile(
                title: Text(model['name']!),
                subtitle: Text(_getModelDescription(model['name']!)),
                trailing: isSelected
                    ? const Icon(Icons.check, color: Colors.blue)
                    : null,
                selected: isSelected,
                onTap: () {
                  Navigator.pop(context);
                  _changeModel(index);
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  String _getModelDescription(String name) {
    if (name.contains('APG')) {
      return 'Detecta postes de luz (APG_LED, APG_NA)';
    } else if (name.contains('Estructuras')) {
      return 'Detecta 81 clases COCO (personas, vehículos, etc.)';
    }
    return 'Modelo YOLO';
  }

  void _showButtonGuide() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.info_outline, color: Colors.blue),
            SizedBox(width: 8),
            Text('Guía de Botones'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildGuideItem(
                Icons.swap_horiz,
                'Cambiar Modelo',
                'Permite seleccionar entre los diferentes modelos YOLO disponibles (YOLOv11 APG, YOLOv8 APG, YOLOv11 Estructuras).',
              ),
              const SizedBox(height: 16),
              _buildGuideItem(
                Icons.cameraswitch,
                'Cambiar Cámara',
                'Alterna entre la cámara frontal y trasera del dispositivo.',
              ),
              const SizedBox(height: 16),
              _buildGuideItem(
                Icons.camera_alt,
                'Capturar Foto',
                'Toma una foto con la cámara y analiza la imagen para detectar objetos automáticamente.',
              ),
              const SizedBox(height: 16),
              _buildGuideItem(
                Icons.image,
                'Seleccionar de Galería',
                'Abre el selector de imágenes para elegir una foto de tu galería y analizarla.',
              ),
              const SizedBox(height: 16),
              _buildGuideItem(
                Icons.photo_library,
                'Ver Galería',
                'Muestra todas las fotos que has analizado y guardado, con sus detecciones.',
              ),
              const SizedBox(height: 16),
              _buildGuideItem(
                Icons.settings,
                'Configuración',
                'Ajusta los parámetros de detección: umbral de confianza, NMS, máximo de detecciones, etc.',
              ),
              const SizedBox(height: 16),
              _buildGuideItem(
                Icons.info_outline,
                'Guía de Botones',
                'Muestra esta ayuda explicando la función de cada botón.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Widget _buildGuideItem(IconData icon, String title, String description) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.blue.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: Colors.blue, size: 24),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: const TextStyle(
                  fontSize: 14,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<List<DetectionResult>> _processImageDetections(Uint8List imageBytes) async {
    try {
      await _configService.loadConfig();

      final confidenceThreshold = _configService.confidenceThreshold;
      final maxDetections = _configService.maxDetections;
      final nmsEnabled = _configService.nmsEnabled;
      final nmsIouThreshold = _configService.nmsIouThreshold;

      // Validar que la imagen se pueda decodificar
      final decodedImage = img.decodeImage(imageBytes);
      if (decodedImage == null) {
        throw Exception('No se pudo decodificar la imagen. Verifica que sea un formato válido (JPG, PNG)');
      }

      print('   📐 Dimensiones: ${decodedImage.width}x${decodedImage.height}');

      // Validar dimensiones mínimas
      if (decodedImage.width < 32 || decodedImage.height < 32) {
        throw Exception('La imagen es demasiado pequeña (mínimo 32x32 píxeles)');
      }

      // Validar dimensiones máximas
      if (decodedImage.width > 10000 || decodedImage.height > 10000) {
        throw Exception('La imagen es demasiado grande (máximo 10000x10000 píxeles)');
      }

      final detections = await _yoloService.detectObjects(imageBytes);
      print('   📊 Detecciones encontradas (sin filtrar): ${detections.length}');

      if (detections.isNotEmpty) {
        print('   📊 Primeras 5 detecciones (sin filtrar):');
        for (var i = 0; i < detections.length && i < 5; i++) {
          final d = detections[i];
          print(
            '      ${i + 1}. ${d.label}: ${(d.confidence * 100).toStringAsFixed(4)}% - '
            'Pos: (${d.left.toStringAsFixed(0)}, ${d.top.toStringAsFixed(0)}) '
            'Tamaño: ${(d.right - d.left).toStringAsFixed(0)}x${(d.bottom - d.top).toStringAsFixed(0)}',
          );
        }
      } else {
        print('   ⚠️ No se encontraron detecciones del modelo');
      }

      final filteredDetections = _applyDetectionFilters(
        detections: detections,
        confidenceThreshold: confidenceThreshold,
        maxDetections: maxDetections,
        nmsEnabled: nmsEnabled,
        nmsIouThreshold: nmsIouThreshold,
        imageWidth: decodedImage.width,
        imageHeight: decodedImage.height,
      );

      return filteredDetections;
    } catch (e, stackTrace) {
      print('❌ Error procesando imagen: $e');
      print('Stack trace: $stackTrace');
      rethrow; // Re-lanzar para que se maneje en el nivel superior
    }
  }

  List<DetectionResult> _applyDetectionFilters({
    required List<DetectionResult> detections,
    required double confidenceThreshold,
    required int maxDetections,
    required bool nmsEnabled,
    required double nmsIouThreshold,
    required int imageWidth,
    required int imageHeight,
  }) {
    final imageArea = (imageWidth * imageHeight).toDouble();
    const minArea = 1500.0; // ~30x50 px - Balanceado para detectar objetos
    const maxAreaFactor = 0.7; // 70% de la imagen - Más permisivo
    const minDimension = 25.0; // px - Balanceado
    const minAspectRatio = 0.8; // Más flexible para postes
    const maxAspectRatio = 12.0; // Más flexible

    print('   📊 Aplicando filtros:');
    print('      - Umbral de confianza: ${(confidenceThreshold * 100).toStringAsFixed(4)}%');
    print('      - NMS habilitado: $nmsEnabled (IoU: ${(nmsIouThreshold * 100).toStringAsFixed(0)}%)');
    print('      - Máximo de detecciones: $maxDetections');
    print('      - Área mínima: ${minArea.toStringAsFixed(0)} px²');
    print('      - Área máxima: ${(maxAreaFactor * 100).toStringAsFixed(0)}% de la imagen');
    print('      - Dimensión mínima: ${minDimension.toStringAsFixed(0)} px');
    print('      - Aspect ratio permitido: $minAspectRatio - $maxAspectRatio');

    int rejectedByConfidence = 0;
    int rejectedByGeometry = 0;

    final filteredDetections = <DetectionResult>[];

    for (final detection in detections) {
      if (detection.confidence < confidenceThreshold) {
        rejectedByConfidence++;
        continue;
      }

      final bboxWidth = detection.right - detection.left;
      final bboxHeight = detection.bottom - detection.top;
      final bboxArea = bboxWidth * bboxHeight;
      final aspectRatio = bboxHeight / (bboxWidth == 0 ? 1 : bboxWidth);

      final isTooBig = bboxArea > imageArea * maxAreaFactor;
      final isTooSmall = bboxArea < minArea;
      final isDimensionSmall = bboxWidth < minDimension || bboxHeight < minDimension;
      final isAspectInvalid = aspectRatio < minAspectRatio || aspectRatio > maxAspectRatio;

      if (isTooBig || isTooSmall || isDimensionSmall || isAspectInvalid) {
        rejectedByGeometry++;
        continue;
      }

      filteredDetections.add(detection);
    }

    print('   📊 Después de filtros geométricos: ${filteredDetections.length} detecciones');
    print('      - Rechazadas por confianza: $rejectedByConfidence');
    print('      - Rechazadas por geometría: $rejectedByGeometry');

    var dedupDetections = filteredDetections;

    if (nmsEnabled && dedupDetections.isNotEmpty) {
      final beforeNMS = filteredDetections.length;
      dedupDetections = _yoloService.applyNMS(filteredDetections, nmsIouThreshold);
      print('   📊 Después de NMS: ${dedupDetections.length} detecciones (antes: $beforeNMS)');
    }

    dedupDetections = _suppressCloseDetections(
      dedupDetections,
      imageWidth.toDouble(),
      imageHeight.toDouble(),
    );

    // Filtro final: ordenar por confianza y mantener solo las mejores
    dedupDetections.sort((a, b) => b.confidence.compareTo(a.confidence));

    // Eliminar detecciones con confianza muy baja (menos de 0.05% después de todos los filtros)
    const finalMinConfidence = 0.0005; // 0.05% - Balanceado para permitir detecciones
    final beforeFinalFilter = dedupDetections.length;
    dedupDetections = dedupDetections
        .where((d) => d.confidence >= finalMinConfidence)
        .toList();
    
    if (beforeFinalFilter != dedupDetections.length) {
      print('   📊 Filtro final de confianza: ${beforeFinalFilter - dedupDetections.length} eliminadas (umbral: ${(finalMinConfidence * 100).toStringAsFixed(2)}%)');
    }

    final beforeLimit = dedupDetections.length;
    if (beforeLimit > maxDetections) {
      dedupDetections = dedupDetections.take(maxDetections).toList();
      print('   ⚠️ Limitado a $maxDetections detecciones (había $beforeLimit)');
    }

    print('   ✅ Detecciones finales: ${dedupDetections.length}');
    if (dedupDetections.isNotEmpty) {
      print('   📊 Confianza de detecciones finales:');
      for (var i = 0; i < dedupDetections.length && i < 5; i++) {
        final d = dedupDetections[i];
        print('      ${i + 1}. ${d.label}: ${(d.confidence * 100).toStringAsFixed(2)}%');
      }
    }
    return dedupDetections;
  }

  List<DetectionResult> _suppressCloseDetections(
    List<DetectionResult> detections,
    double imageWidth,
    double imageHeight,
  ) {
    if (detections.length <= 1) {
      return detections;
    }

    final sorted = List<DetectionResult>.from(detections)
      ..sort((a, b) => b.confidence.compareTo(a.confidence));

    final result = <DetectionResult>[];

    for (final detection in sorted) {
      final isDuplicate = result.any(
        (existing) => _areBoxesTooClose(
          detection,
          existing,
          imageWidth,
          imageHeight,
        ),
      );

      if (!isDuplicate) {
        result.add(detection);
      }
    }

    if (result.length != detections.length) {
      print('   📊 Deducción adicional por proximidad: ${detections.length - result.length} eliminadas');
    }

    return result;
  }

  bool _areBoxesTooClose(
    DetectionResult a,
    DetectionResult b,
    double imageWidth,
    double imageHeight,
  ) {
    if (a.label != b.label) {
      return false;
    }

    final iou = _calculateIoU(a, b);
    // Balanceado: si hay más de 25% de overlap, son duplicados
    if (iou > 0.25) {
      return true;
    }

    final centerAx = (a.left + a.right) / 2;
    final centerAy = (a.top + a.bottom) / 2;
    final centerBx = (b.left + b.right) / 2;
    final centerBy = (b.top + b.bottom) / 2;

    final normDx = ((centerAx - centerBx).abs()) / imageWidth;
    final normDy = ((centerAy - centerBy).abs()) / imageHeight;

    final heightA = (a.bottom - a.top).abs();
    final heightB = (b.bottom - b.top).abs();
    final heightDiff = (heightA - heightB).abs() / imageHeight;

    // Balanceado: solo si están muy cerca (dentro del 4% de la imagen) y tienen altura similar
    return (normDx < 0.04 && normDy < 0.06 && heightDiff < 0.10);
  }

  double _calculateIoU(DetectionResult a, DetectionResult b) {
    final left = math.max(a.left, b.left);
    final top = math.max(a.top, b.top);
    final right = math.min(a.right, b.right);
    final bottom = math.min(a.bottom, b.bottom);

    final intersectionWidth = math.max(0, right - left);
    final intersectionHeight = math.max(0, bottom - top);
    final intersectionArea = intersectionWidth * intersectionHeight;

    if (intersectionArea <= 0) {
      return 0;
    }

    final areaA = (a.right - a.left) * (a.bottom - a.top);
    final areaB = (b.right - b.left) * (b.bottom - b.top);
    final unionArea = areaA + areaB - intersectionArea;

    if (unionArea <= 0) {
      return 0;
    }

    return intersectionArea / unionArea;
  }

  Future<void> _switchCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.length < 2) return;
      
      final newIndex = (_currentCameraIndex + 1) % cameras.length;
      await _controller?.dispose();
      
      _controller = CameraController(
        cameras[newIndex],
        ResolutionPreset.low,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      
      await _controller!.initialize();
      
      setState(() {
        _currentCameraIndex = newIndex;
      });
    } catch (e) {
      print('Error cambiando cámara: $e');
    }
  }

  String _formatShape(List<int> shape) {
    return shape.join('x');
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    _yoloService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              const Text('Inicializando cámara...'),
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: _initialize,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Vista de cámara con zoom (ocupa toda la pantalla)
          if (_controller != null && _controller!.value.isInitialized)
            Positioned.fill(
              child: SizedBox.expand(
                child: _CameraPreviewWithZoom(
                  controller: _controller!,
                  onZoomChanged: (zoom) {
                    setState(() {
                      _zoomLevel = zoom;
                    });
                  },
                ),
              ),
            )
          else if (_controller != null && !_controller!.value.isInitialized)
            const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Inicializando vista de cámara...', style: TextStyle(color: Colors.white)),
                ],
              ),
            ),

          // Overlay de detecciones
          if (_detections.isNotEmpty && _controller != null)
            Positioned.fill(
              child: CustomPaint(
                painter: DetectionPainter(
                  detections: _detections,
                  imageSize: Size(
                    _controller!.value.previewSize?.width ?? 640,
                    _controller!.value.previewSize?.height ?? 480,
                  ),
                  displaySize: MediaQuery.of(context).size,
                ),
              ),
            ),

          // Panel superior con información del modelo
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withOpacity(0.7),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Título "Modo Simulado"
                    const Text(
                      'Modo Simulado',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Información del modelo
                    if (_yoloService.modelInfo != null) ...[
                      _buildInfoRow('Modelo:', _yoloService.modelInfo!.name),
                      _buildInfoRow('Entrada:', _formatShape(_yoloService.modelInfo!.inputShape)),
                      _buildInfoRow('Salidas:', _formatShape(_yoloService.modelInfo!.outputShape)),
                      _buildInfoRow('Clases:', '${_yoloService.modelInfo!.numClasses}'),
                      _buildInfoRow('Detecciones:', '${_detections.length}'),
                    ] else ...[
                      _buildInfoRow('Modelo:', 'Cargando...'),
                      _buildInfoRow('Entrada:', '-'),
                      _buildInfoRow('Salidas:', '-'),
                      _buildInfoRow('Clases:', '-'),
                      _buildInfoRow('Detecciones:', '${_detections.length}'),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // Botón superior derecho (Zoom e Información)
          Positioned(
            top: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Botón de información
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: IconButton(
                        icon: const Icon(Icons.info_outline, color: Colors.white, size: 20),
                        onPressed: _showButtonGuide,
                        tooltip: 'Guía de botones',
                        padding: const EdgeInsets.all(8),
                        constraints: const BoxConstraints(),
                      ),
                    ),
                    // Indicador de zoom
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Q ${_zoomLevel.toStringAsFixed(1)}x',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                ),
              ),
            ),

          // Indicador de procesamiento
          if (_isProcessing)
            Positioned(
              top: 100,
              right: 16,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                ),
              ),
            ),

          // Barra de controles inferior
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withOpacity(0.8),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // Botón cambiar modelo
                    IconButton(
                      icon: const Icon(Icons.swap_horiz, color: Colors.white, size: 28),
                      onPressed: _showModelSelector,
                      tooltip: 'Cambiar modelo',
                    ),
                    // Botón cambiar cámara
                    IconButton(
                      icon: const Icon(Icons.cameraswitch, color: Colors.white, size: 28),
                      onPressed: _switchCamera,
                      tooltip: 'Cambiar cámara',
                    ),
                    // Botón capturar (grande, blanco)
                    GestureDetector(
                      onTap: _isProcessing ? null : _takePhoto,
            child: Container(
                        width: 80,
                        height: 80,
              decoration: BoxDecoration(
                          color: _isProcessing ? Colors.grey : Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                        ),
                        child: _isProcessing
                            ? const Center(
                                child: SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                  ),
                                ),
                              )
                            : const Icon(Icons.camera_alt, color: Colors.black, size: 36),
                      ),
                    ),
                    // Botón seleccionar de galería
                    Opacity(
                      opacity: (_isProcessing || _isImagePickerOpen) ? 0.5 : 1.0,
                      child: IconButton(
                        icon: _isImagePickerOpen
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              )
                            : const Icon(Icons.image, color: Colors.white, size: 28),
                        onPressed: (_isProcessing || _isImagePickerOpen)
                            ? null
                            : () {
                                // Feedback inmediato antes de abrir el selector
                                setState(() {
                                  _isImagePickerOpen = true;
                                });
                                // Ejecutar de forma asíncrona
                                Future.microtask(() => _pickImageFromGallery());
                              },
                        tooltip: 'Seleccionar de galería',
                      ),
                    ),
                    // Botón ver galería
                    Opacity(
                      opacity: (_isProcessing || _isNavigatingToGallery) ? 0.5 : 1.0,
                      child: IconButton(
                        icon: _isNavigatingToGallery
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              )
                            : const Icon(Icons.photo_library, color: Colors.white, size: 28),
                        onPressed: (_isProcessing || _isNavigatingToGallery)
                            ? null
                            : () {
                                // Feedback inmediato
                                setState(() {
                                  _isNavigatingToGallery = true;
                                });
                                
                                // Navegar de forma asíncrona sin bloquear
                                Future.microtask(() async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => const GalleryScreen(),
                                    ),
                                  );
                                  
                                  // Resetear estado al regresar
                                  if (mounted) {
                                    setState(() {
                                      _isNavigatingToGallery = false;
                                    });
                                  } else {
                                    _isNavigatingToGallery = false;
                                  }
                                });
                              },
                        tooltip: 'Ver galería',
                      ),
                    ),
                    // Botón configuración
                    IconButton(
                      icon: const Icon(Icons.settings, color: Colors.white, size: 28),
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const DetectionConfigScreen()),
                        );
                      },
                      tooltip: 'Configuración de detección',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

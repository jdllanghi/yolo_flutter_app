import 'dart:typed_data';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../services/yolo_service.dart';
import '../services/gallery_service.dart';
import '../models/detection_result.dart';
import '../models/model_info.dart';
import '../widgets/detection_painter.dart';

class ModelTestScreen extends StatefulWidget {
  const ModelTestScreen({super.key});

  @override
  State<ModelTestScreen> createState() => _ModelTestScreenState();
}

class _ModelTestScreenState extends State<ModelTestScreen> {
  bool _isInitialized = false;
  bool _isProcessing = false;
  List<DetectionResult> _detections = [];
  
  final YoloService _yoloService = YoloService();
  final GalleryService _galleryService = GalleryService();
  
  int _currentModelIndex = 0;
  File? _selectedImage;
  Uint8List? _selectedImageBytes; // Bytes de la imagen seleccionada de galería
  bool _isImageAnalyzed = false; // Indica si la imagen de galería ya fue analizada
  final ImagePicker _imagePicker = ImagePicker();
  
  // Para calcular el tamaño de la imagen mostrada
  Size? _displayedImageSize;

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
    _initialize();
  }

  Future<void> _initialize() async {
    setState(() {
      _isInitialized = false;
    });
    
    // Solo cargar el modelo, sin cámara
    final success = await _loadModel(_currentModelIndex);
    
    if (success && _yoloService.isInitialized) {
      setState(() {
        _isInitialized = true;
      });
      print('✅ Pantalla de prueba inicializada correctamente');
    } else {
      print('❌ Error inicializando pantalla de prueba');
      setState(() {
        _isInitialized = false;
      });
    }
  }

  Future<bool> _loadModel(int index) async {
    setState(() {
      _isProcessing = true;
      _detections = [];
    });

    try {
      final model = _availableModels[index];
      print('📦 Cargando modelo: ${model['name']}');
      print('   Ruta modelo: ${model['model']}');
      print('   Ruta labels: ${model['labels']}');
      
      final success = await _yoloService.initializeModel(
        model['model']!,
        model['labels']!,
      );

      if (success) {
        print('✅ Modelo cargado exitosamente: ${model['name']}');
        print('   Modelo inicializado: ${_yoloService.isInitialized}');
        if (_yoloService.modelInfo != null) {
          print('   Clases: ${_yoloService.modelInfo!.numClasses}');
          print('   Labels: ${_yoloService.labels}');
        }
      } else {
        print('❌ Error cargando modelo: ${model['name']}');
      }
      
      setState(() {
        _isProcessing = false;
      });
      
      return success;
    } catch (e, stackTrace) {
      print('❌ Excepción cargando modelo: $e');
      print('Stack trace: $stackTrace');
      setState(() {
        _isProcessing = false;
      });
      return false;
    }
  }


  Future<void> _selectImageFromGallery() async {
    // Prevenir múltiples aperturas simultáneas del picker
    if (_isProcessing) {
      return;
    }
    
    try {
      setState(() {
        _isProcessing = true;
      });
      
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );

      if (image != null) {
        final imageBytes = await image.readAsBytes();
        
        // Obtener tamaño real de la imagen
        final codec = await ui.instantiateImageCodec(imageBytes);
        final frame = await codec.getNextFrame();
        _displayedImageSize = Size(frame.image.width.toDouble(), frame.image.height.toDouble());
        frame.image.dispose();

        // Solo cargar la imagen, NO analizar todavía
        setState(() {
          _selectedImage = File(image.path);
          _selectedImageBytes = imageBytes;
          _detections = []; // Limpiar detecciones anteriores
          _isImageAnalyzed = false; // Marcar que aún no está analizada
          _isProcessing = false;
        });
      }
    } catch (e) {
      print('Error seleccionando imagen: $e');
      setState(() {
        _isProcessing = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error seleccionando imagen: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// Analiza la imagen seleccionada de galería
  Future<void> _analyzeSelectedImage() async {
    if (_selectedImageBytes == null || _isProcessing) {
      return;
    }

    // Verificar que el modelo esté inicializado
    if (!_yoloService.isInitialized) {
      print('⚠️ Modelo no inicializado, intentando cargar...');
      final success = await _loadModel(_currentModelIndex);
      if (!success) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Error: Modelo no cargado. Intenta cambiar de modelo.'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }
    }

    setState(() {
      _isProcessing = true;
    });

    try {
      print('🔍 Iniciando análisis de imagen...');
      print('   Tamaño imagen: ${_selectedImageBytes!.length} bytes');
      print('   Modelo inicializado: ${_yoloService.isInitialized}');
      
      // Detectar objetos
      final detections = await _yoloService.detectObjects(_selectedImageBytes!);
      print('   Detecciones encontradas (sin filtrar): ${detections.length}');
      
      // Filtrar por umbral de confianza y validaciones adicionales
      // NOTA: Validaciones MUY estrictas para reducir falsos positivos
      final filteredDetections = detections
          .where((d) {
            // Filtrar por confianza mínima (más estricto)
            if (d.confidence < 0.0001) return false; // 0.01% mínimo - más estricto
            
            // Filtrar bboxes muy grandes (falsos positivos)
            final bboxArea = (d.right - d.left) * (d.bottom - d.top);
            final imageArea = (_displayedImageSize?.width ?? 1000) * (_displayedImageSize?.height ?? 1000);
            if (bboxArea > imageArea * 0.3) return false; // No más del 30% de la imagen (más estricto)
            
            // Filtrar bboxes muy pequeños
            if (bboxArea < 3200) return false; // Mínimo 3200 píxeles cuadrados (40x80)
            
            // Validar aspect ratio para postes (deben ser altos)
            final bboxWidth = d.right - d.left;
            final bboxHeight = d.bottom - d.top;
            if (bboxWidth < 40 || bboxHeight < 80) return false; // Tamaño mínimo absoluto
            final aspectRatio = bboxHeight / bboxWidth;
            if (aspectRatio < 2.0 || aspectRatio > 6.0) return false; // Aspect ratio más estricto (2.0-6.0)
            
            return true;
          })
          .take(20)
          .toList();

      print('   Detecciones después de filtrar (confianza >= 0.00001%): ${filteredDetections.length}');
      
      if (filteredDetections.isNotEmpty) {
        print('   ✅ Primeras detecciones:');
        for (var i = 0; i < filteredDetections.length && i < 3; i++) {
          final d = filteredDetections[i];
          print('     - ${d.label}: ${(d.confidence * 100).toStringAsFixed(1)}%');
        }
      } else if (detections.isNotEmpty) {
        print('   ⚠️ Se encontraron ${detections.length} detecciones pero todas fueron filtradas por umbral bajo');
        print('   Detecciones encontradas (sin filtrar):');
        for (var i = 0; i < detections.length && i < 5; i++) {
          final d = detections[i];
          print('     - ${d.label}: ${(d.confidence * 100).toStringAsFixed(1)}% (muy bajo)');
        }
      } else {
        print('   ❌ No se encontraron detecciones en la imagen');
      }

      setState(() {
        _detections = filteredDetections;
        _isImageAnalyzed = true;
        _isProcessing = false; // Asegurar que se detenga el indicador de carga
      });

      // Guardar automáticamente en galería local y Firebase
      try {
        print('💾 Analizando y guardando imagen de galería...');
        print('   Tamaño imagen: ${_selectedImageBytes!.length} bytes');
        print('   Detecciones: ${filteredDetections.length}');
        
        final modelName = _availableModels[_currentModelIndex]['name']!;
        final savedPhoto = await _galleryService.savePhoto(
          imageBytes: _selectedImageBytes!,
          detections: filteredDetections,
          modelName: modelName,
          syncToFirebase: true, // Sincroniza automáticamente con Firebase
        );
        
        print('✅ Imagen analizada y guardada exitosamente');
        print('   ID: ${savedPhoto.id}');
        print('   Ruta: ${savedPhoto.imagePath}');
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ Imagen analizada y guardada en galería'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 2),
            ),
          );
        }
      } catch (e) {
        print('⚠️ Error guardando imagen: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('⚠️ Imagen analizada pero error al guardar: $e'),
              backgroundColor: Colors.orange,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }

      setState(() {
        _isProcessing = false;
      });
    } catch (e, stackTrace) {
      print('❌ Error analizando imagen: $e');
      print('Stack trace: $stackTrace');
      setState(() {
        _isProcessing = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error analizando imagen: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  }


  Future<void> _changeModel(int newIndex) async {
    if (newIndex == _currentModelIndex) return;

    await _yoloService.dispose();

    setState(() {
      _currentModelIndex = newIndex;
      _detections = [];
      _selectedImage = null;
      _selectedImageBytes = null;
      _isImageAnalyzed = false;
      _displayedImageSize = null;
    });

    await _loadModel(newIndex);
  }
  
  /// Guarda la foto actual con sus detecciones

  @override
  void dispose() {
    _yoloService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return Scaffold(
        appBar: AppBar(title: const Text('Prueba de Modelos')),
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

    final modelInfo = _yoloService.modelInfo;
    final labels = _yoloService.labels;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Prueba de Modelos'),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: Text(_availableModels[_currentModelIndex]['name']!),
                  content: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (modelInfo != null) ...[
                          Text('Modelo: ${modelInfo.name}'),
                          const SizedBox(height: 8),
                          Text('Clases: ${modelInfo.numClasses}'),
                          const SizedBox(height: 8),
                          Text('Input Shape: ${modelInfo.inputShape}'),
                          const SizedBox(height: 8),
                          Text('Output Shape: ${modelInfo.outputShape}'),
                          const SizedBox(height: 16),
                          const Text('Clases que detecta:', style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          ...labels.asMap().entries.map((entry) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text('${entry.key + 1}. ${entry.value}'),
                            );
                          }),
                        ],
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
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Selector de modelo
          Container(
            padding: const EdgeInsets.all(8),
            color: Colors.blue.shade50,
            child: Row(
              children: [
                const Text('Modelo:', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButton<int>(
                    value: _currentModelIndex,
                    isExpanded: true,
                    items: List.generate(_availableModels.length, (index) {
                      return DropdownMenuItem(
                        value: index,
                        child: Text(_availableModels[index]['name']!),
                      );
                    }),
                    onChanged: (value) {
                      if (value != null) {
                        _changeModel(value);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),

          // Vista de imagen seleccionada
          Expanded(
            flex: 2,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Stack(
                  children: [
                    if (_selectedImage != null)
                      Positioned.fill(
                        child: Image.file(
                          _selectedImage!,
                          fit: BoxFit.contain,
                        ),
                      )
                    else
                      const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.photo_library,
                              size: 64,
                              color: Colors.grey,
                            ),
                            SizedBox(height: 16),
                            Text(
                              'Selecciona una imagen de la galería',
                              style: TextStyle(
                                color: Colors.grey,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                      ),
                    
                    // Overlay de detecciones
                    if (_detections.isNotEmpty && _displayedImageSize != null && _selectedImage != null)
                      Positioned.fill(
                        child: CustomPaint(
                          painter: DetectionPainter(
                            detections: _detections,
                            imageSize: _displayedImageSize!,
                            displaySize: Size(constraints.maxWidth, constraints.maxHeight),
                          ),
                        ),
                      ),
                    
                    if (_isProcessing)
                      const Center(
                        child: CircularProgressIndicator(),
                      ),
                  ],
                );
              },
            ),
          ),

          // Información del modelo
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.grey.shade100,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (modelInfo != null) ...[
                  Text(
                    'Modelo: ${modelInfo.name}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 4),
                  Text('Total de clases: ${modelInfo.numClasses}'),
                ],
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: _isProcessing ? null : _selectImageFromGallery,
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Seleccionar de Galería'),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 50),
                  ),
                ),
                // Botón "Analizar" que aparece cuando hay imagen de galería seleccionada pero no analizada
                if (_selectedImage != null && !_isImageAnalyzed) ...[
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: _isProcessing ? null : _analyzeSelectedImage,
                    icon: const Icon(Icons.analytics),
                    label: const Text('Analizar Imagen'),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Resultados de detección
          Expanded(
            flex: 1,
            child: Container(
              padding: const EdgeInsets.all(16),
              color: Colors.white,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Resultados de Detección (${_detections.length})',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _detections.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (!_yoloService.isInitialized)
                                  const Icon(
                                    Icons.error_outline,
                                    color: Colors.red,
                                    size: 48,
                                  )
                                else if (_selectedImage == null)
                                  const Icon(
                                    Icons.photo_library_outlined,
                                    color: Colors.grey,
                                    size: 48,
                                  )
                                else if (!_isImageAnalyzed)
                                  const Icon(
                                    Icons.analytics_outlined,
                                    color: Colors.blue,
                                    size: 48,
                                  )
                                else
                                  const Icon(
                                    Icons.search_off,
                                    color: Colors.orange,
                                    size: 48,
                                  ),
                                const SizedBox(height: 16),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                                  child: Text(
                                    !_yoloService.isInitialized
                                        ? 'El modelo no está listo.\nCambia de modelo e intenta de nuevo.'
                                        : _selectedImage == null
                                            ? 'Selecciona una imagen\nde la galería para analizar'
                                            : _isImageAnalyzed
                                                ? 'No se encontraron objetos\nen esta imagen'
                                                : 'Presiona "Analizar Imagen"\npara procesar la imagen',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.black87,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w500,
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.builder(
                            itemCount: _detections.length,
                            itemBuilder: (context, index) {
                              final det = _detections[index];
                              return Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: _getColorForLabel(det.label),
                                    child: Text(
                                      det.label.substring(0, 1).toUpperCase(),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    det.label,
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                  subtitle: Text(
                                    'Confianza: ${(det.confidence * 100).toStringAsFixed(1)}%',
                                  ),
                                  trailing: Text(
                                    '${(det.confidence * 100).toStringAsFixed(0)}%',
                                    style: TextStyle(
                                      color: _getColorForLabel(det.label),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _getColorForLabel(String label) {
    // Colores diferentes para cada clase
    final colors = [
      Colors.red,
      Colors.blue,
      Colors.green,
      Colors.orange,
      Colors.purple,
      Colors.teal,
      Colors.pink,
      Colors.indigo,
    ];
    final index = label.hashCode % colors.length;
    return colors[index.abs()];
  }
}


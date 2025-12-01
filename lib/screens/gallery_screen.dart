import 'dart:io';
import 'package:flutter/material.dart';
import '../models/saved_photo.dart';
import '../services/gallery_service.dart';
import '../models/detection_result.dart';
import '../widgets/detection_painter.dart';

class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key});

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  final GalleryService _galleryService = GalleryService();
  List<SavedPhoto> _photos = [];
  bool _isLoading = true;
  SavedPhoto? _selectedPhoto;
  bool _isSelectionMode = false;
  Set<String> _selectedPhotoIds = {};

  @override
  void initState() {
    super.initState();
    _loadPhotos();
  }


  Future<void> _loadPhotos() async {
    setState(() {
      _isLoading = true;
    });

    try {
      print('🔄 Recargando fotos en la galería...');
      final photos = await _galleryService.loadPhotos();
      print('📸 Fotos obtenidas: ${photos.length}');
      
      setState(() {
        _photos = photos;
        _isLoading = false;
      });
      
      if (photos.isEmpty) {
        print('⚠️ No se encontraron fotos en la galería');
      }
    } catch (e, stackTrace) {
      print('❌ Error cargando fotos: $e');
      print('Stack trace: $stackTrace');
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _toggleSelectionMode() {
    setState(() {
      _isSelectionMode = !_isSelectionMode;
      if (!_isSelectionMode) {
        _selectedPhotoIds.clear();
      }
    });
  }

  void _togglePhotoSelection(SavedPhoto photo) {
    setState(() {
      if (_selectedPhotoIds.contains(photo.id)) {
        _selectedPhotoIds.remove(photo.id);
      } else {
        _selectedPhotoIds.add(photo.id);
      }
    });
  }

  Future<void> _deleteSelectedPhotos() async {
    if (_selectedPhotoIds.isEmpty) return;

    final count = _selectedPhotoIds.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar fotos'),
        content: Text('¿Estás seguro de que quieres eliminar $count foto(s)?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      int deletedCount = 0;
      for (var photo in _photos) {
        if (_selectedPhotoIds.contains(photo.id)) {
          print('🗑️ Eliminando foto: ${photo.id}');
          final success = await _galleryService.deletePhoto(photo);
          if (success) {
            deletedCount++;
            print('   ✅ Foto eliminada');
            } else {
            print('   ❌ Error eliminando foto');
          }
        }
      }

      setState(() {
        _selectedPhotoIds.clear();
        _isSelectionMode = false;
      });

      // Recargar fotos después de eliminar
      await _loadPhotos();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$deletedCount foto(s) eliminada(s)')),
        );
      }
    }
  }

  Future<void> _deletePhoto(SavedPhoto photo) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar foto'),
        content: const Text('¿Estás seguro de que quieres eliminar esta foto?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await _galleryService.deletePhoto(photo);
      if (success) {
        _loadPhotos();
        if (_selectedPhoto?.id == photo.id) {
          setState(() {
            _selectedPhoto = null;
          });
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Foto eliminada')),
          );
        }
      }
    }
  }

  void _showPhotoDetail(SavedPhoto photo) {
    setState(() {
      _selectedPhoto = photo;
    });
  }

  void _closePhotoDetail() {
      setState(() {
      _selectedPhoto = null;
      });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: _isSelectionMode
            ? Text('${_selectedPhotoIds.length} seleccionada(s)')
            : const Text('Galería'),
        actions: [
          // Botón de recargar siempre visible
            IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadPhotos,
            tooltip: 'Recargar galería',
            ),
          if (_photos.isNotEmpty) ...[
            if (_isSelectionMode) ...[
              IconButton(
                icon: const Icon(Icons.select_all),
                onPressed: () {
                  setState(() {
                    if (_selectedPhotoIds.length == _photos.length) {
                      _selectedPhotoIds.clear();
                    } else {
                      _selectedPhotoIds = _photos.map((p) => p.id).toSet();
                    }
                  });
                },
                tooltip: 'Seleccionar todas',
              ),
              if (_selectedPhotoIds.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.delete),
                  onPressed: _deleteSelectedPhotos,
                  tooltip: 'Eliminar seleccionadas',
                ),
          ],
          IconButton(
              icon: Icon(_isSelectionMode ? Icons.close : Icons.checklist),
              onPressed: _toggleSelectionMode,
              tooltip: _isSelectionMode ? 'Cancelar selección' : 'Seleccionar',
            ),
          ],
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _photos.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.photo_library_outlined, size: 64, color: Colors.grey),
                      const SizedBox(height: 16),
                      const Text(
                        'No hay fotos guardadas',
                        style: TextStyle(fontSize: 18, color: Colors.grey),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Toma fotos desde la cámara para verlas aquí',
                        style: TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton.icon(
                        onPressed: _loadPhotos,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Recargar galería'),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: () async {
                          final info = await _galleryService.getDiagnosticInfo();
                          if (mounted) {
                            showDialog(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Información de Diagnóstico'),
                                content: SingleChildScrollView(
                                  child: Text(
                                    'Directorio App: ${info['appDir']}\n\n'
                                    'Directorio Fotos: ${info['photosDir']}\n'
                                    'Archivos de fotos: ${info['photoFiles']}\n\n'
                                    'Directorio Thumbnails: ${info['thumbnailsDir']}\n'
                                    'Archivos thumbnails: ${info['thumbnailFiles']}\n\n'
                                    'Archivo Metadata: ${info['metadataFile']}\n'
                                    'Metadata existe: ${info['metadataExists']}\n'
                                    'Entradas en metadata: ${info['metadataEntries']}',
                                    style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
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
                        },
                        icon: const Icon(Icons.info),
                        label: const Text('Ver diagnóstico'),
                      ),
                    ],
                  ),
                )
              : Stack(
                  children: [
                    // Grid de thumbnails
                    RefreshIndicator(
                      onRefresh: _loadPhotos,
                      child: GridView.builder(
                  padding: const EdgeInsets.all(8),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                        itemCount: _photos.length,
                  itemBuilder: (context, index) {
                          final photo = _photos[index];
                          final isSelected = _selectedPhotoIds.contains(photo.id);
                          return GestureDetector(
                            onTap: () {
                              if (_isSelectionMode) {
                                _togglePhotoSelection(photo);
                              } else {
                                _showPhotoDetail(photo);
                              }
                            },
                            onLongPress: () {
                              if (!_isSelectionMode) {
                                _toggleSelectionMode();
                              }
                              _togglePhotoSelection(photo);
                            },
        child: Stack(
                              fit: StackFit.expand,
          children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.file(
                                    File(photo.thumbnailPath),
                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) {
                                      return Container(
                                        color: Colors.grey[300],
                                        child: const Icon(Icons.broken_image),
                                      );
                                    },
                                  ),
                                ),
                                // Overlay de selección
                                if (_isSelectionMode)
                                  Container(
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? Colors.blue.withOpacity(0.5)
                                          : Colors.black.withOpacity(0.3),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: isSelected
                                        ? const Center(
                                            child: Icon(
                                              Icons.check_circle,
                                              color: Colors.white,
                                              size: 40,
                                            ),
                                          )
                                        : null,
                                  ),
                                // Badge con número de detecciones
                                if (photo.detectionCount > 0 && !_isSelectionMode)
                                  Positioned(
                                    top: 4,
                                    right: 4,
                            child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                        color: Colors.red,
                                        borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                        '${photo.detectionCount}',
                                style: const TextStyle(
                                  color: Colors.white,
                                          fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                                  ),
                                // Indicador de sincronización con Firebase
                                if (photo.firebaseDownloadUrl != null && !_isSelectionMode)
                                  Positioned(
                                    bottom: 4,
                                    right: 4,
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: Colors.green,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.cloud_done,
                                        color: Colors.white,
                                        size: 12,
                                      ),
                    ),
                  ),
                ],
              ),
                          );
                        },
                      ),
                    ),
                    // Vista detallada de foto
                    if (_selectedPhoto != null)
                      _buildPhotoDetail(_selectedPhoto!),
                  ],
      ),
    );
  }

  Widget _buildPhotoDetail(SavedPhoto photo) {
    // Convertir detecciones JSON a DetectionResult
    final detections = photo.detections.map((json) {
      return DetectionResult(
        label: json['label'] as String,
        confidence: json['confidence'] as double,
        left: (json['left'] as num).toDouble(),
        top: (json['top'] as num).toDouble(),
        right: (json['right'] as num).toDouble(),
        bottom: (json['bottom'] as num).toDouble(),
      );
    }).toList();

    return Container(
      color: Colors.black,
      child: Stack(
            children: [
              // Imagen con detecciones
          Center(
            child: InteractiveViewer(
                  child: Stack(
                    children: [
                  Image.file(
                    File(photo.imagePath),
                    fit: BoxFit.contain,
                  ),
                  if (detections.isNotEmpty)
                    CustomPaint(
                      painter: DetectionPainter(
                        detections: detections,
                        imageSize: Size(
                          File(photo.imagePath).existsSync()
                              ? 1000.0 // Tamaño aproximado
                              : 640,
                          1000.0,
                        ),
                        displaySize: MediaQuery.of(context).size,
                ),
              ),
            ],
          ),
        ),
      ),
          // Botón cerrar
          Positioned(
            top: 40,
            right: 16,
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: _closePhotoDetail,
            ),
          ),
          // Información en la parte inferior
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withOpacity(0.8),
                  ],
                ),
              ),
              child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
                  Row(
                    children: [
                      Text(
                        'Modelo: ${photo.modelName}',
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                      ),
                      if (photo.firebaseDownloadUrl != null) ...[
                        const SizedBox(width: 8),
                        const Icon(Icons.cloud_done, color: Colors.green, size: 16),
                        const SizedBox(width: 4),
              const Text(
                          'Sincronizado',
                          style: TextStyle(color: Colors.green, fontSize: 12),
              ),
            ],
          ],
        ),
                  const SizedBox(height: 4),
                  Text(
                    'Fecha: ${_formatDateTime(photo.dateTime)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Detecciones: ${photo.detectionCount}',
                    style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  if (detections.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 100,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: detections.length,
                        itemBuilder: (context, index) {
                          final det = detections[index];
                          return Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  det.label,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  '${(det.confidence * 100).toStringAsFixed(1)}%',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton.icon(
                        onPressed: () => _deletePhoto(photo),
                        icon: const Icon(Icons.delete, color: Colors.red),
                        label: const Text('Eliminar', style: TextStyle(color: Colors.red)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
  }
}


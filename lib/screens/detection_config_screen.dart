import 'package:flutter/material.dart';
import '../services/detection_config_service.dart';

class DetectionConfigScreen extends StatefulWidget {
  const DetectionConfigScreen({super.key});

  @override
  State<DetectionConfigScreen> createState() => _DetectionConfigScreenState();
}

class _DetectionConfigScreenState extends State<DetectionConfigScreen> {
  final DetectionConfigService _configService = DetectionConfigService();
  
  late double _confidenceThreshold;
  late bool _nmsEnabled;
  late double _nmsIouThreshold;
  late int _maxDetections;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    await _configService.loadConfig();
    setState(() {
      _confidenceThreshold = _configService.confidenceThreshold;
      _nmsEnabled = _configService.nmsEnabled;
      _nmsIouThreshold = _configService.nmsIouThreshold;
      _maxDetections = _configService.maxDetections;
    });
  }

  Future<void> _refreshConfig() async {
    await _loadConfig();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Configuración actualizada'),
          duration: Duration(seconds: 1),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('Configuración de Detección'),
        backgroundColor: const Color(0xFFE8E8F5),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refreshConfig,
            tooltip: 'Actualizar',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Manual de Configuración
            _buildManualSection(),
            const SizedBox(height: 16),
            
            // Umbral de Confianza
            _buildConfidenceThresholdCard(),
            const SizedBox(height: 16),
            
            // NMS
            _buildNmsCard(),
            const SizedBox(height: 16),
            
            // Máximo de Detecciones
            _buildMaxDetectionsCard(),
            const SizedBox(height: 16),
            
            // Configuración Actual
            _buildCurrentConfigCard(),
            const SizedBox(height: 16),
            
            // Guía de Solución de Problemas
            _buildTroubleshootingCard(),
            const SizedBox(height: 16),
            
            // Mejores Prácticas
            _buildBestPracticesCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildManualSection() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.menu_book, color: Colors.blue, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Manual de Configuración',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Ajusta los parámetros de detección según tus necesidades. Cada parámetro incluye instrucciones detalladas para su uso.',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[700],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConfidenceThresholdCard() {
    return Card(
      elevation: 2,
      color: Colors.grey[100],
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.tune, color: Colors.blue, size: 24),
                const SizedBox(width: 8),
                const Text(
                  'Umbral de Confianza',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            // ¿Qué es?
            _buildSectionTitle('¿Qué es?', Colors.blue),
            const SizedBox(height: 8),
            const Text(
              'El umbral de confianza determina la certeza mínima que el modelo necesita para considerar válida una detección. Se expresa como un valor entre 0.0 (0%) y 1.0 (100%).',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 16),
            
            // ¿Cómo ajustarlo?
            _buildSectionTitle('¿Cómo ajustarlo?', Colors.blue),
            const SizedBox(height: 8),
            _buildBulletPoint(
              'Valores bajos (0.20-0.30): Detecta más objetos, incluyendo algunos con menor certeza. Útil cuando necesitas capturar todos los objetos posibles, pero puede generar detecciones falsas.',
            ),
            _buildBulletPoint(
              'Valores medios (0.30-0.40): Balance entre precisión y cantidad de detecciones. Recomendado para uso general.',
            ),
            _buildBulletPoint(
              'Valores altos (0.50-0.70): Solo detecta objetos con alta certeza. Reduce detecciones falsas pero puede omitir objetos válidos.',
            ),
            const SizedBox(height: 16),
            
            // Ajustar Valor
            const Text(
              'Ajustar Valor',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Valor actual: ${(_confidenceThreshold * 100).toStringAsFixed(0)}%',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[700],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Slider(
                    value: _confidenceThreshold,
                    min: 0.0,
                    max: 1.0,
                    divisions: 100,
                    activeColor: Colors.purple,
                    onChanged: (value) {
                      setState(() {
                        _confidenceThreshold = value;
                      });
                      _configService.setConfidenceThreshold(value);
                    },
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 50,
                  child: Text(
                    _confidenceThreshold.toStringAsFixed(2),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                const Icon(Icons.lightbulb_outline, size: 16, color: Colors.amber),
                const SizedBox(width: 4),
                Text(
                  'Recomendado: 0.002-0.01 (0.2%-1%)',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[600],
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNmsCard() {
    return Card(
      elevation: 2,
      color: Colors.grey[100],
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.filter_alt, color: Colors.green, size: 24),
                const SizedBox(width: 8),
                const Text(
                  'Non-Maximum Suppression (NMS)',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            // ¿Qué es?
            _buildSectionTitle('¿Qué es?', Colors.blue),
            const SizedBox(height: 8),
            const Text(
              'NMS es un algoritmo que elimina detecciones duplicadas o superpuestas del mismo objeto. Cuando el modelo detecta múltiples cuadros alrededor de un mismo objeto, NMS mantiene solo el cuadro con mayor confianza y elimina los demás.',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 16),
            
            // ¿Cuándo usarlo?
            _buildSectionTitle('¿Cuándo usarlo?', Colors.blue),
            const SizedBox(height: 8),
            _buildBulletPoint(
              'Activar NMS: Siempre recomendado. Evita ver múltiples cuadros alrededor del mismo objeto, mejorando la claridad visual.',
            ),
            _buildBulletPoint(
              'Desactivar NMS: Solo si necesitas ver todas las detecciones posibles (útil para debugging o análisis técnico).',
            ),
            const SizedBox(height: 16),
            
            // Habilitar NMS
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Habilitar NMS',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Recomendado: Activado para uso normal',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
                Switch(
                  value: _nmsEnabled,
                  onChanged: (value) {
                    setState(() {
                      _nmsEnabled = value;
                    });
                    _configService.setNmsEnabled(value);
                  },
                  activeColor: Colors.purple,
                ),
              ],
            ),
            
            if (_nmsEnabled) ...[
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 16),
              
              // Umbral IoU de NMS
              const Text(
                'Umbral IoU de NMS',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'El umbral IoU (Intersection over Union) determina qué tan superpuestas deben estar dos detecciones para considerarse duplicadas.',
                style: TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 12),
              _buildBulletPoint(
                'Valores bajos (0.20-0.35): Elimina más duplicados, incluso si están ligeramente superpuestos. Útil cuando hay muchos objetos cercanos.',
              ),
              _buildBulletPoint(
                'Valores medios (0.40-0.50): Balance estándar. Recomendado para la mayoría de casos.',
              ),
              _buildBulletPoint(
                'Valores altos (0.60-0.80): Solo elimina duplicados muy superpuestos. Útil cuando los objetos están muy juntos y no quieres perder detecciones.',
              ),
              const SizedBox(height: 16),
              Text(
                'Valor actual: ${(_nmsIouThreshold * 100).toStringAsFixed(0)}%',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey[700],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: _nmsIouThreshold,
                      min: 0.0,
                      max: 1.0,
                      divisions: 100,
                      activeColor: Colors.purple,
                      onChanged: (value) {
                        setState(() {
                          _nmsIouThreshold = value;
                        });
                        _configService.setNmsIouThreshold(value);
                      },
                    ),
                  ),
                  const SizedBox(width: 16),
                  SizedBox(
                    width: 50,
                    child: Text(
                      _nmsIouThreshold.toStringAsFixed(2),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  const Icon(Icons.lightbulb_outline, size: 16, color: Colors.amber),
                  const SizedBox(width: 4),
                  Text(
                  'Recomendado: 0.50-0.70 (50%-70%)',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMaxDetectionsCard() {
    return Card(
      elevation: 2,
      color: Colors.grey[100],
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.speed, color: Colors.orange, size: 24),
                const SizedBox(width: 8),
                const Text(
                  'Límites y Rendimiento',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Máximo de Detecciones',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Este parámetro limita la cantidad máxima de objetos que se mostrarán en una sola imagen. Esto ayuda a mantener el rendimiento y la claridad visual.',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 12),
            _buildBulletPoint(
              'Valores bajos (10-30): Mejor rendimiento, ideal para dispositivos más lentos o cuando hay pocos objetos.',
            ),
            _buildBulletPoint(
              'Valores medios (40-60): Balance entre rendimiento y cantidad de detecciones. Recomendado para uso general.',
            ),
            _buildBulletPoint(
              'Valores altos (70-100): Muestra más objetos, útil en escenas con muchos elementos. Puede afectar el rendimiento en dispositivos menos potentes.',
            ),
            const SizedBox(height: 16),
            const Text(
              'Ajustar Máximo de Detecciones',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Valor actual: $_maxDetections objetos',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[700],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Slider(
                    value: _maxDetections.toDouble(),
                    min: 1,
                    max: 100,
                    divisions: 99,
                    activeColor: Colors.purple,
                    label: '$_maxDetections',
                    onChanged: (value) {
                      setState(() {
                        _maxDetections = value.round();
                      });
                      _configService.setMaxDetections(_maxDetections);
                    },
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 50,
                  child: Text(
                    '$_maxDetections',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentConfigCard() {
    return Card(
      elevation: 2,
      color: const Color(0xFFE3F2FD),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.bar_chart, color: Colors.blue, size: 24),
                const SizedBox(width: 8),
                const Text(
                  'Configuración Actual',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildConfigRow('Umbral de Confianza', '${(_confidenceThreshold * 100).toStringAsFixed(0)}%'),
            _buildConfigRow('NMS Habilitado', _nmsEnabled ? 'Sí' : 'No'),
            _buildConfigRow('Umbral NMS (IoU)', '${(_nmsIouThreshold * 100).toStringAsFixed(0)}%'),
            _buildConfigRow('Máx. Detecciones', '$_maxDetections'),
          ],
        ),
      ),
    );
  }

  Widget _buildTroubleshootingCard() {
    return Card(
      elevation: 2,
      color: const Color(0xFFFFF9C4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.help_outline, color: Colors.orange, size: 24),
                const SizedBox(width: 8),
                const Text(
                  'Guía de Solución de Problemas',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildTroubleshootingItem(
              'No detecta objetos',
              'Reduce el umbral de confianza (0.20-0.30)',
            ),
            _buildTroubleshootingItem(
              'Demasiadas detecciones falsas',
              'Aumenta el umbral de confianza (0.50-0.60)',
            ),
            _buildTroubleshootingItem(
              'Múltiples cuadros en el mismo objeto',
              'Activa NMS y ajusta el umbral IoU (0.40-0.50)',
            ),
            _buildTroubleshootingItem(
              'Se pierden objetos cercanos',
              'Aumenta el umbral IoU de NMS (0.60-0.70)',
            ),
            _buildTroubleshootingItem(
              'La aplicación va lenta',
              'Reduce el máximo de detecciones (20-30)',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBestPracticesCard() {
    return Card(
      elevation: 2,
      color: const Color(0xFFE8F5E9),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.lightbulb, color: Colors.green, size: 24),
                const SizedBox(width: 8),
                const Text(
                  'Mejores Prácticas',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildPracticeItem('Usa buena iluminación para mejores resultados'),
            _buildPracticeItem('Mantén la cámara estable durante la captura'),
            _buildPracticeItem('Acércate a los objetos para mejor detección'),
            _buildPracticeItem('Usa zoom para objetos lejanos'),
            _buildPracticeItem('Limpia la lente de la cámara regularmente'),
            _buildPracticeItem('Evita reflejos y sombras fuertes'),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, Color color) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: color,
      ),
    );
  }

  Widget _buildBulletPoint(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• ', style: TextStyle(fontSize: 16)),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfigRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 14),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTroubleshootingItem(String problem, String solution) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.close, color: Colors.red, size: 16),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Problema: $problem',
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.check_circle, color: Colors.green, size: 16),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Solución: $solution',
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPracticeItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.camera_alt, color: Colors.green, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}


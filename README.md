# YOLO Flutter Detection App

Aplicación Flutter completa para detección en tiempo real con tres modelos YOLO TFLite.

## 🎯 Características

- ✅ **Tres modelos YOLO** intercambiables en tiempo real
- ✅ **Detección en tiempo real** desde la cámara
- ✅ **Bounding boxes** con colores por clase
- ✅ **Subida automática a Firebase** (Storage + Firestore)
- ✅ **Optimizado para móviles** (Float16, procesamiento eficiente)

## 📦 Modelos Incluidos

### 1. YOLOv11 APG
- **Archivo:** `best_AP_YV11_float16.tflite`
- **Clases:** APG_NA, APG_LED
- **Uso:** Detección de postes de luz

### 2. YOLOv8 APG
- **Archivo:** `best_AP_YV8_float16.tflite`
- **Clases:** APG_NA, APG_LED
- **Uso:** Alternativa a YOLOv11

### 3. YOLOv11 Estructuras
- **Archivo:** `Estructuras_yolo11n_float16.tflite`
- **Clases:** 81 clases COCO
- **Uso:** Detección general de objetos

## 🚀 Instalación

1. **Instalar dependencias:**
```bash
flutter pub get
```

2. **Configurar Firebase:**
   - Asegúrate de tener `google-services.json` en `android/app/`
   - Firebase se inicializa automáticamente al iniciar la app

3. **Ejecutar:**
```bash
flutter run
```

## 📱 Uso

1. **Iniciar la app:** Se solicitará permiso de cámara
2. **Seleccionar modelo:** Toca el botón de cambio (↔️) en la barra superior
3. **Ver detecciones:** Los objetos detectados aparecerán con bounding boxes
4. **Subida automática:** Las imágenes con detecciones se suben a Firebase cada 5 segundos

## 🏗️ Estructura del Proyecto

```
lib/
├── main.dart                 # Punto de entrada
├── models/
│   ├── detection_result.dart # Modelo de detección
│   └── model_info.dart      # Información del modelo
├── screens/
│   └── camera_screen.dart    # Pantalla principal con cámara
├── services/
│   ├── yolo_service.dart     # Servicio YOLO
│   └── firebase_service.dart # Servicio Firebase
└── widgets/
    └── detection_painter.dart # CustomPainter para bounding boxes
```

## 🔧 Configuración

### Cambiar umbral de confianza
Edita `lib/screens/camera_screen.dart` línea 163:
```dart
.where((d) => d.confidence >= 0.35)  // Cambiar 0.35 por el valor deseado
```

### Cambiar frecuencia de detección
Edita `lib/screens/camera_screen.dart` línea 129:
```dart
Timer.periodic(const Duration(milliseconds: 500), ...)  // Cambiar 500ms
```

## 📊 Firebase

### Estructura en Firestore
```
detecciones/
  └── {documentId}
      ├── modelo_usado: string
      ├── clases_detectadas: array
      ├── numero_objetos: number
      ├── fecha_hora: timestamp
      ├── path_storage: string
      ├── url_download: string
      └── detalles: array
```

### Estructura en Storage
```
detecciones/
  └── deteccion_{timestamp}.jpg
```

## 🐛 Solución de Problemas

- **Cámara no inicia:** Verifica permisos en configuración del dispositivo
- **Modelo no carga:** Verifica que los archivos .tflite estén en `assets/models/`
- **Firebase no funciona:** Verifica `google-services.json` en `android/app/`

## 📝 Notas

- La app procesa frames cada 500ms para balance entre rendimiento y detección
- Las imágenes se suben a Firebase máximo cada 5 segundos para evitar spam
- Los modelos se cargan dinámicamente y se liberan de memoria al cambiar


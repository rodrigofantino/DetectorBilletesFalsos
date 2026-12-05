# Migración desde 2.108

## Procedencia

- Rama: `vscode`, creada desde `master` / `a2c7a05`.
- Versión base: 2.108; versión Flutter: 2.112 / código Android 2112.
- `newversion` es demasiado antigua; `bill_scaner` ya coincide con `v3.0`.
- No se copiaron las modificaciones locales ni los commits posteriores de v3.
- La nueva aplicación queda en `flutter_app/`; los proyectos anteriores se
  conservan para referencia. La aplicación Flutter no carga código de Godot.

## Validación

Análisis Flutter sin incidencias y 21 pruebas automatizadas aprobadas.

- Catálogo: 334 registros, 101 países, 62 idiomas y 334 archivos de imagen.
- JSON e imágenes verificados por SHA-256 contra los blobs de `a2c7a05`.
- El SVG oficial islandés conserva sus bytes; su MIME de imagen embebida se
  normaliza sólo en memoria para el decodificador Flutter y tiene prueba visual.
- Validador de compatibilidad original: aprobado, esquema 2, 334 registros,
  proyección legacy SHA-256
  `38a609d5514c612a4dedcfd822207ef395ca3e2c5bc915cbc19c6f776eb35b62`.
- Pruebas de contenido: todos los campos de billetes y pasos de revisión
  mantienen valores en cada idioma activo.
- Pruebas de estado: importación Godot, favoritos, biblioteca, límites,
  guardado, recambio de día, tercera revisión e invitación optativa a reseñar.
- Pruebas de plataforma: identidad y unidades de anuncios, errores de tienda,
  ausencia de derecho durante pago pendiente, filtros de analítica y banners
  descartados al ocultar una ruta o llegar respuestas tardías en la migración
  original. El flujo actual conserva las cargas durante la navegación mediante
  una caché acotada, con una sola vista por anuncio y descarte al quitar anuncios
  o cerrar el servicio.
- Pruebas UI: selección manual completa hasta resultado único, pantallas de
  320/390/768 px, referencia visual del inicio y herramientas de luz con texto
  ampliado al 200%, pausa, reanudación y salida.
- Android: compilación Kotlin nativa y APK debug aprobadas. Instalación nueva
  en emulador API 35 `DBF_Flutter_Check`, lanzado con `-no-window`.
- En el emulador se verificaron inicio, consentimiento Firebase, banner de
  prueba y flujo completo del billete argentino de 20000: dos observaciones,
  resultado y aviso de autenticidad. No se observaron cierres del proceso.

## Integraciones conservadas

El paquete sigue siendo `com.appsimple.DetectorBilleteFalso2`, el producto es
`remove_ads` y los IDs de AdMob son los de la base anterior. Firebase usa los
valores locales del mismo proyecto mediante un archivo ignorado. No hay
configuración de cuenta nueva ni dependencia de un backend inventado.

La cámara conserva el código CameraX/ML Kit de la base y el algoritmo de
coincidencias por texto. No incluye AR, seguimiento ni comparaciones de las
mejoras posteriores a la base elegida.

## Verificaciones de publicación pendientes

Las pruebas locales no sustituyen una actualización firmada y distribuida por
Google Play. Antes de publicar corresponde comprobar en un dispositivo físico
la cámara frente a billetes reales, brillo/ciclo de vida, restauración y compra
del producto real, reconocimiento del pago, SDK de anuncios en producción,
reseñas y continuidad de datos al actualizar el APK anterior con la misma
firma. No se realizaron compras, modificaciones de Play Console ni subidas.

El empaquetado del prototipo HTML auxiliar de 12ui falló por una ruta Windows;
la generación de referencias y sus cuatro conversiones HTML sí terminaron.
La interfaz entregada y validada es Flutter.

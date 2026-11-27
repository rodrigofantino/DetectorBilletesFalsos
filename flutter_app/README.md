# Guía de Seguridad de Billetes · Flutter

Aplicación Android migrada desde **master `a2c7a05`, versión 2.108**.
La rama `vscode` nace de ese commit. No incorpora los tres commits posteriores
de `bill_scaner/v3.0` ni los cambios locales pendientes de esa rama.

La versión Flutter es **2.113** (Android versionCode **2113**). El número supera
la última versión versionada del repositorio; no indica que se haya usado v3
como base. Flutter requiere SemVer, por eso pubspec declara `2.113.0+2113`.

## Abrir en VS Code

Abrir esta carpeta `flutter_app/`, instalar las extensiones Dart y Flutter
recomendadas y seleccionar un dispositivo Android. Se verificó con Flutter
3.47.5 / Dart 3.13.4, Java 21 y SDK Android 36.1.

```powershell
flutter pub get
flutter run
```

La configuración **Android · debug** de F5 sirve para empezar.
La carpeta local `.codex/` y `run_codex_full_permisions.bat` están en la raíz
padre del repositorio, junto a `flutter_app/`. El BAT usa su propia ubicación
como directorio de Codex mediante `%~dp0`; ambos quedan fuera de Git.
**Android · Firebase local** usa el archivo de configuración ignorado explicado
más abajo. **Web · UI preview** permite revisar la interfaz; cámara, anuncios,
compras y brillo son integraciones Android.

## Funciones conservadas

| Función de 2.108 | Implementación Flutter |
| --- | --- |
| Catálogo por país, denominación y serie | Catálogo offline, búsqueda de países, fichas y visor con anterior/siguiente |
| Referencias oficiales | 334 billetes, 101 países, 334 imágenes sin recomprimir, enlaces al emisor |
| Idiomas | Los mismos 62 idiomas, selector persistente, idioma del teléfono y dirección RTL |
| Guía asistida | Confirmación del billete, pasos oficiales o guía genérica, tres respuestas y resultado |
| Reconocimiento por texto | Activity CameraX + ML Kit original; análisis local y confirmación manual de candidatos |
| Biblioteca | Favoritos, diez billetes recientes, historial de hasta cincuenta revisiones y limpieza del historial |
| Luz violeta | Ayuda visual, brillo máximo y pantalla encendida; no emite UV real |
| Marca de agua | Ciclo de color y pausa/reanudación; restaura el estado de pantalla al salir |
| Publicidad | Mismos IDs de AdMob y ubicaciones; banners con espacio reservado sólo al cargar |
| Intersticial | Una oportunidad cada tercera revisión terminada por día local |
| Compras | Mismo producto no consumible `remove_ads`, precio de Play y restauración |
| Reseñas | Acción manual nativa con alternativa Play; feedback optativo en segunda revisión |
| Analítica | Mismo proyecto Firebase, consentimiento explícito y lista limitada de eventos |
| Sonido de menú | Archivo original `button.wav` |

La aplicación registra observaciones; no certifica autenticidad. Las imágenes
de Maldivas conservan la indicación SPECIMEN. El visor limita el tamaño físico
de las imágenes a su resolución original, incluso en pantallas de alta densidad.

## Datos anteriores y compras

Se conserva el applicationId **com.appsimple.DetectorBilleteFalso2**.
El puente Android lee los cinco ConfigFile anteriores sin cambiarlos ni
borrarlos. La importación copia idioma, favoritos, biblioteca, contadores de
revisión, preferencia de reseñas, consentimiento y derecho de quitar anuncios
a las preferencias Flutter. El archivo original queda disponible.

Para actualizar una instalación existente se necesita la firma Android
correspondiente. No desinstalar la app para probar una actualización: eso
eliminaría los datos que se quieren migrar. Una instalación de depuración
nueva no demuestra compatibilidad con la firma de producción.

Google Play reconcilia `remove_ads` al conectar. Una caída de red conserva el
derecho guardado; un pago pendiente no lo otorga. No se consume el producto y
las transacciones confirmadas se reconocen. En depuración sólo se usan
anuncios de prueba; en release se conservan los IDs originales.

## Firebase local

La app funciona offline sin configuración Firebase. La analítica queda
desactivada si no se proporciona la configuración válida del proyecto
original. Para reutilizarla sin guardar valores locales en Git:

```powershell
python tool/prepare_local_config.py PATH_TO_EXISTING/firebase_options.json
flutter run --dart-define-from-file=config/local-defines.json
```

`config/local-defines.json` está ignorado. Ya se preparó en el checkout de
migración usando la configuración existente de esta máquina. El archivo
original no se modificó. La recopilación sigue apagada hasta aceptar el
consentimiento; no se envían fotografías, texto OCR, número de serie,
billete elegido ni respuestas.

## Compilar Android

```powershell
flutter build apk --debug --dart-define-from-file=config/local-defines.json
flutter build appbundle --release --dart-define-from-file=config/local-defines.json
```

El APK de prueba se genera en `build/app/outputs/flutter-apk/app-debug.apk`.
Para release, configurar el archivo ignorado `android/key.properties` con
`storeFile`, `storePassword`, `keyAlias` y `keyPassword`, usando la clave
anterior o la clave de carga de Play App Signing. La compilación release
exige ese archivo y nunca firma automáticamente con la clave de depuración.
No se incluyeron claves ni contraseñas y no se publicó ningún artefacto.

## Código y comprobaciones

- `lib/core/`: catálogo, traducciones, preferencias, importación y reglas.
- `lib/services/`: anuncios, compras, cámara, luz, reseñas, sonido y Firebase.
- `lib/ui/`: navegación, pantallas y estilo Flutter.
- `android/`: puente nativo, cámara original y configuración de publicación.
- `assets/data/`: catálogo, traducciones exportadas y manifiesto SHA-256.
- `assets/bills_runtime/`: imágenes oficiales exactas de la base anterior.
- `design/references/`: referencias visuales; no se usan como billetes del catálogo.
- `test/`: integridad, idiomas, reglas, migración, anuncios y navegación.

```powershell
flutter analyze
flutter test
python tool/import_baseline.py
```

El importador obtiene los blobs del commit local fijado `a2c7a05`, no la copia
actual de otra rama. Las pruebas de procedencia requieren el repositorio Git
completo; la aplicación en ejecución es independiente de Godot. El validador
de compatibilidad original también puede comprobar el JSON importado:

```powershell
./tools/validate_currencyinfo.ps1 -CatalogPath flutter_app/assets/data/currencyinfo.json -Mode compat
```

Ese último comando se ejecuta desde la raíz del repositorio usando
`tools/validate_currencyinfo.ps1` (ajustar el prefijo según el directorio actual).

Ver [MIGRATION.md](MIGRATION.md) para la evidencia de validación y los límites
de las pruebas de tienda/dispositivo, y [design/README.md](design/README.md)
para las referencias y el vector generado.

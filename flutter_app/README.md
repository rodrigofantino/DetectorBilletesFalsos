# Guía de Seguridad de Billetes · Flutter

Aplicación Android migrada desde **master `a2c7a05`, versión 2.108**.
La rama `vscode` nace de ese commit. No incorpora los tres commits posteriores
de `bill_scaner/v3.0` ni los cambios locales pendientes de esa rama.

La versión Flutter es **2.128** (Android versionCode **2128**). El número supera
la última versión versionada del repositorio; no indica que se haya usado v3
como base. Flutter requiere SemVer, por eso pubspec declara `2.128.0+2128`.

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
**Android · Analítica local** usa `config/local-defines.json`.
**Android · IA local** e **iOS · IA local** usan respectivamente los archivos
ignorados `config/android-auth-defines.json` y `config/ios-auth-defines.json`.
**Web · UI preview** permite revisar la interfaz y las herramientas manuales
en el navegador.

## Probar y exportar para iOS

1. Abrir `flutter_app/` en VS Code. Desde la terminal integrada ejecutar
   `flutter pub get` y `open ios/Runner.xcworkspace`.
2. En Xcode, seleccionar **Runner → Signing & Capabilities**, activar
   **Automatically manage signing** y elegir el equipo de Apple Developer.
   El identificador es `com.appsimple.fakebanknotedetector`. Usar ese mismo
   identificador al crear la ficha en App Store Connect.
3. Seleccionar el iPhone conectado en la barra de estado de VS Code, elegir
   **iOS · debug** en **Run and Debug** y presionar F5. Para el simulador,
   abrirlo desde Xcode y seleccionarlo en la misma barra de estado.
4. Para TestFlight o App Store, registrar el bundle ID y crear la ficha de la
   app en App Store Connect. Ejecutar `flutter build ipa --release` en la
   terminal de VS Code. El archivo queda en `build/ios/archive/` y el IPA
   en `build/ios/ipa/`. Se puede subir el IPA desde Transporter o abrir el
   archivo en Xcode y usar **Distribute App**.

La configuración de iOS requiere iOS 15 o superior y usa Swift Package Manager.
La primera compilación descarga las dependencias nativas. La cámara del flujo
de IA tiene permiso de iOS y requiere un backend configurado para el análisis.
Las funciones de Google Play, ML Kit, brillo y analítica de Android quedan
pendientes de integración en iOS. Los anuncios iOS usan unidades propias para
el menú, las herramientas, IA, selección e información de billetes y la
revisión manual, además del intersticial de revisión manual.

## Funciones conservadas

| Función de 2.108 | Implementación Flutter |
| --- | --- |
| Catálogo por país, denominación y serie | Catálogo offline, búsqueda de países, fichas y visor con anterior/siguiente |
| Referencias oficiales | 347 billetes, 101 países, 350 imágenes sin recomprimir, enlaces al emisor |
| Idiomas | Los mismos 62 idiomas, selector persistente, idioma del teléfono y dirección RTL |
| Guía asistida | Confirmación del billete, pasos oficiales o guía genérica, tres respuestas y resultado |
| Reconocimiento por texto | Activity CameraX + ML Kit original; análisis local y confirmación manual de candidatos |
| Biblioteca | Favoritos, diez billetes recientes, historial de hasta cincuenta revisiones y limpieza del historial |
| Luz violeta | Ayuda visual, brillo máximo y pantalla encendida; no emite UV real |
| Marca de agua | Ciclo de color y pausa/reanudación; restaura el estado de pantalla al salir |
| Publicidad | Mismos IDs de AdMob y ubicaciones; banners con espacio reservado sólo al cargar |
| Intersticial | Una oportunidad cada tercera revisión terminada por día local |
| Compras | Restauración de las compras anteriores de `remove_ads` en Google Play |
| Reseñas | Acción manual nativa con alternativa Play; feedback optativo en segunda revisión |
| Analítica | Mismo proyecto Firebase, consentimiento explícito y lista limitada de eventos |

Los banners se reutilizan durante la navegación mediante una caché acotada por
unidad y tamaño. Ocultar una pantalla retira la vista del anuncio y conserva
la carga ya iniciada; la misma instancia sólo puede mostrarse en una pantalla
a la vez. No se precargan todas las unidades al abrir la app. Los adaptativos
usan el ancho disponible dentro de su contenedor; IA conserva el formato fijo
de 320 × 50 dp. La renovación de anuncios visibles sigue la configuración de
AdMob. Se conservan hasta cuatro banners inactivos durante diez minutos. Si
falla la carga inicial, se reintenta con esperas de 30, 60 y hasta 120 segundos
sólo mientras la pantalla esté visible y la app en primer plano. Los fallos
de renovación no descartan un anuncio que ya se estaba mostrando.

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

En Android, Análisis con IA ofrece los planes mensual y anual cuando el
servidor habilita Google Play. El chequeo con IA y la ausencia de anuncios
duran hasta el final del período pagado. Un reembolso confirmado retira los
beneficios de la suscripción. Quienes compraron `remove_ads` por separado
conservan la ausencia de anuncios. La app conserva los análisis de bienvenida
y los créditos ya acreditados. En iOS, la suscripción requiere configurar
StoreKit y el servidor de App Store.

## Análisis con IA sin cuenta

La introducción se puede completar o saltar y la app lo recuerda en esa
instalación. Al abrir el análisis con IA, la app obtiene una sesión automática
tras verificar el dispositivo con Play Integrity en Android o DeviceCheck en
iOS. El servidor asigna dos chequeos de bienvenida. Si reinstalás en el mismo
Android con el mismo perfil y firma, se recupera el saldo anterior. En iOS,
una reinstalación de un dispositivo ya marcado empieza sin créditos gratuitos.

En Android y iOS, el bloque de IA usa un banner fijo de 320 × 50 dp debajo
de las instrucciones y de la captura de fotos. La franja tiene espacio propio
fuera del área de los controles. Los informes generados en tiempo real se
presentan sin anuncios.

Pasá `AI_BACKEND_URL` con `--dart-define-from-file`. En Android incluí
`PLAY_INTEGRITY_CLOUD_PROJECT_NUMBER`, el número del proyecto vinculado a
Play Integrity. La configuración y las pruebas con dispositivos físicos se
describen en el [backend](backend/README.md#análisis-con-ia-sin-cuenta).

## Firebase Analytics local

La app funciona offline sin configuración Firebase. La analítica queda
desactivada si no se proporciona la configuración válida del proyecto
original. Para reutilizarla sin guardar valores locales en Git:

```powershell
python tool/prepare_local_config.py PATH_TO_EXISTING/firebase_options.json
flutter run --dart-define-from-file=config/local-defines.json
```

`config/local-defines.json` está ignorado y no viene incluido en el checkout.
Generalo desde las opciones Firebase existentes de esta máquina antes de usar
el perfil **Android · Analítica local**. El perfil **Android · IA local** y el
comando release combinan ese archivo con `config/android-auth-defines.json`.
El archivo original no se modifica. La recopilación sigue apagada hasta aceptar
el consentimiento; no se envían fotografías, texto OCR, número de serie,
billete elegido ni respuestas.

## Analítica de análisis con IA y suscripciones

La unidad de medición es una instalación de la app con consentimiento de
Analytics. El contador arranca con esta versión y registra informes iniciales
completados, sin sumar identificaciones sin informe ni refinamientos. El
acumulado se guarda en el dispositivo y se envía a Firebase cuando hay
consentimiento. Una reinstalación puede empezar un conteo nuevo.

En GA4, registrá `ai_report_count_bucket` como dimensión personalizada
de usuario. Sus valores son `0`, `1`, `2` y `3_plus`. Para obtener el
total exacto por instalación en BigQuery, agrupá por `user_pseudo_id` y
tomá el mayor `completed_count` de `ai_report_count_snapshot` y
`ai_report_completed` hasta la fecha de corte. Cada evento contiene un
acumulado, así que sumar sus valores duplicaría informes.

```sql
WITH installations AS (
  SELECT user_pseudo_id, MAX(p.value.int_value) AS completed_count
  FROM `PROJECT.analytics_PROPERTY.events_*`, UNNEST(event_params) AS p
  WHERE event_name IN ('ai_report_count_snapshot', 'ai_report_completed')
    AND REGEXP_CONTAINS(_TABLE_SUFFIX, r'^[0-9]{8}$')
    AND user_pseudo_id IS NOT NULL
    AND p.key = 'completed_count'
  GROUP BY user_pseudo_id
)
SELECT IF(completed_count >= 3, '3_plus', CAST(completed_count AS STRING)) AS bucket,
       COUNT(*) AS installations,
       SUM(completed_count) AS total_reports
FROM installations
GROUP BY bucket
ORDER BY bucket;
```

En **Explorar → Exploración de embudos**, creá un embudo cerrado con
`ai_purchase_screen_view` seguido indirectamente por
`ai_subscription_verified`. Usá una ventana de siete días y dejá siete
días de seguimiento para las vistas más recientes antes de contar abandonos.
La diferencia entre ambos pasos muestra las instalaciones que vieron los
planes y no registraron una compra confirmada dentro de ese plazo.
`ai_subscription_checkout_started` permite armar un segundo embudo para
distinguir quién eligió avanzar al pago.

Para reproducir el embudo en BigQuery con los datos diarios exportados:

```sql
WITH events AS (
  SELECT user_pseudo_id, event_name, TIMESTAMP_MICROS(event_timestamp) AS at
  FROM `PROJECT.analytics_PROPERTY.events_*`
  WHERE REGEXP_CONTAINS(_TABLE_SUFFIX, r'^[0-9]{8}$')
    AND user_pseudo_id IS NOT NULL
    AND event_name IN ('ai_purchase_screen_view', 'ai_subscription_verified')
),
first_view AS (
  SELECT user_pseudo_id, MIN(at) AS viewed_at
  FROM events
  WHERE event_name = 'ai_purchase_screen_view'
  GROUP BY user_pseudo_id
)
SELECT COUNT(*) AS viewed,
       COUNTIF(purchased) AS purchased,
       COUNTIF(NOT purchased) AS did_not_purchase_in_7_days
FROM (
  SELECT EXISTS (
    SELECT 1
    FROM events AS e
    WHERE e.user_pseudo_id = v.user_pseudo_id
      AND e.event_name = 'ai_subscription_verified'
      AND e.at BETWEEN v.viewed_at AND TIMESTAMP_ADD(v.viewed_at, INTERVAL 7 DAY)
  ) AS purchased
  FROM first_view AS v
  WHERE TIMESTAMP_ADD(v.viewed_at, INTERVAL 7 DAY)
        < TIMESTAMP(DATE_SUB(CURRENT_DATE('UTC'), INTERVAL 3 DAY))
);
```

La consulta deja tres días adicionales para que se consolide la exportación
diaria. Para un período de adquisición concreto, filtrá por `viewed_at` en
la consulta final.

## Compilar Android

```powershell
flutter build apk --debug --dart-define-from-file=config/local-defines.json
flutter build appbundle --release --dart-define-from-file=config/local-defines.json --dart-define-from-file=config/android-auth-defines.json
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

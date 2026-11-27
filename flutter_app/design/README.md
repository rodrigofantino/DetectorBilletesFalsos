# Dirección visual

Se usaron las skills `12ui-design` y `png-to-svg`.

`references/A.png` a `D.png` son las cuatro propuestas originales de 12ui.
Se eligió D: verde profundo, acento lima, tarjetas de contorno fino y motivos
de grabado. `catalog.png`, `review.png` y `result.png` extienden esa propuesta.
Las pantallas generadas son referencias de composición; sus billetes y textos
de muestra no sustituyen datos oficiales ni agregan funciones a la app.

La implementación es Flutter editable, con tipografía Manrope, tarjetas
Material 3, disposición adaptable y un motivo de líneas dibujado con Canvas.
Se conservaron los nombres y textos localizados de la aplicación anterior.
Los controles de cuentas y notificaciones que aparecieron en las referencias
no se incorporaron porque no pertenecen a la aplicación original.

Los PNG se generaron mediante la CLI de 12ui. El brief fue: una utilidad móvil
moderna para revisar referencias de seguridad de billetes, con catálogo,
cámara/manual, luz violeta, marca de agua, favoritos, ajustes y quitar anuncios;
sin afirmar autenticidad. La expansión cubrió catálogo, revisión y resultado.

La conversión HTML de las cuatro pantallas quedó en `generated/pages/`,
ignorada por Git. El empaquetador de su prototipo terminó con ENOENT al formar
una ruta Windows `C:\\C:\\...`. Se conservó la ejecución original en
`%LOCALAPPDATA%/Temp/banknote-flutter-design`; no se repitió la generación ni
se reemplazó por otra compra. Ese prototipo auxiliar no participa del runtime.

## PNG a SVG

`references/security_mark.svg` reconstruye el medallón de billete visible en
la tarjeta principal de `D.png`. La copia que consume Flutter está en
`assets/ui/security_mark.svg`. Fidelidad elegida: **media** para el componente,
con fondo transparente, forma circular, billete inclinado, líneas interiores,
óvalo central y punto de acento en capas semánticas.

Son dos paths, círculos y elipses intencionales, un degradado radial y grupos
con nombres; no hay imagen raster embebida, fuente externa ni trazado por
píxel. La microtextura se simplificó para que el símbolo se lea pequeño.
XML e IDs se validaron y se inspeccionaron los renders `security_mark_220.png`
y `security_mark_440.png` al tamaño del vector y al doble. La comparación es
visual del componente; no se afirma equivalencia píxel a píxel ni una métrica
IoU para un PNG aislado, porque la fuente era una pantalla compuesta.

Las imágenes oficiales de billetes no se vectorizaron ni alteraron.

## Fuentes

Manrope y Newsreader provienen de `google/fonts`; sus licencias OFL están
junto a los archivos en `assets/fonts/`. Se conservó Newsreader como recurso
del sistema visual para variantes editoriales; la interfaz principal prioriza
Manrope y los fallbacks del dispositivo para los otros alfabetos.

Las capturas de comprobación Android se guardan localmente en `runtime/`
(ignorado). `test/goldens/home.png` es la referencia verificable del inicio
Flutter a 390 × 844.

# Backend privado de análisis

Desde `flutter_app`, ejecutá `python backend/server.py create-user tester`. Guardá el token en un lugar privado. Cada usuario aprovisionado recibe dos análisis y tiene su propio saldo e historial. El servidor guarda un hash del token. La app usa el token de prueba y la URL del backend, mientras que la clave de OpenAI queda en la variable de entorno del servidor `OPENAI_API_KEY`.

Iniciá con `python backend/server.py serve`. El servidor escucha en `127.0.0.1:8080`. Para una prueba Android local, `adb reverse tcp:8080 tcp:8080` conecta la app al puerto de la computadora. La configuración de depuración puede usar HTTP local. Para acceso externo, usá HTTPS con un proxy inverso y límites de tráfico delante del proceso. Este servidor está pensado para una beta privada con cuentas aprovisionadas por su operador.

El modelo se configura con `OPENAI_MODEL` y por defecto usa `gpt-6-luna`. El backend envía las imágenes a OpenAI con `store: false`, junto con las referencias del catálogo. SQLite guarda informes, saldo y el estado de compras. Las fotos no quedan en SQLite. Compartir fotos con OpenAI debe estar indicado al usuario. El informe describe señales visibles y límites de la toma. Su confianza se refiere a esas observaciones.

La API devuelve `GET /account` y acepta `POST /analyze` con bearer token,
`Idempotency-Key` y JSON con `noteId`, `language`, `images` e `imageRoles`.
Este último campo debe coincidir con el plan de `/identify` y cada imagen
con su rol en el mismo orden. El servidor exige reutilizar la foto frontal
del billete identificado por la misma cuenta y en el mismo idioma. Para
clientes anteriores sigue aceptando tres o cuatro fotos en orden frente,
dorso, detalle y contraluz cuando no se envía `imageRoles`.

Cada imagen debe ser JPEG base64 de hasta 2 MB. El servidor cobra un crédito
al reservar el análisis, lo devuelve ante fallos y reutiliza el informe si
se repite la misma solicitud con la misma clave. Si el proceso se interrumpe,
al reiniciar devuelve los créditos de reservas incompletas. Ejecutá un
único proceso servidor por archivo de base de datos. El registro HTTP
incluye método y ruta, sin tokens ni cuerpos. Configurá el proxy para
mantener excluidos los encabezados de autorización y los cuerpos de sus
registros.

`POST /identify` recibe el mismo bearer token y JSON con el JPEG frontal en
`image` y el idioma en `language`. Devuelve `status` (`matched`, `ambiguous`
o `unidentified`), `observation` y hasta tres `candidates` con `noteId`,
país, moneda, denominación, serie y justificación. Los candidatos se validan
contra el catálogo. Requiere saldo disponible y permite diez intentos por
cuenta al día UTC sin descontar créditos de análisis. Si ya hay un resultado
para la misma foto e idioma, lo reutiliza. Se guarda el hash de la imagen.

Para una identificación exacta devuelve también `captureRoles` y
`detailFeature`. El plan reutiliza el frente y pide el dorso. Puede pedir
un acercamiento de un elemento estático documentado y una toma a contraluz
si corresponde. El plan no pide fotografías de relieve al tacto, cambios
al inclinar ni fluorescencia UV. El campo `serialNumber` contiene una
transcripción legible del frente o `null`, y se conserva en el informe del
flujo adaptativo. El número leído no se valida contra registros ni prueba
autenticidad.

El informe distingue la presencia visible de una banda o un hilo de su
comportamiento al inclinar el billete. La toma a contraluz aporta evidencia
para la marca de agua y un hilo embebido cuando la iluminación lo permite.

## Créditos con Google Play

Instalá las dependencias de `play-requirements.txt`. Configurá `GOOGLE_APPLICATION_CREDENTIALS` con la ruta privada de una cuenta de servicio autorizada para Android Publisher en Play Console. Definí `PLAY_CREDIT_SKU` con el producto consumible de esta app y `PLAY_CREDITS_PER_PACK` con la cantidad vendida, que por defecto es cinco.

`POST /credits/redeem` recibe `purchaseToken`. Consulta a Play con el paquete y el SKU configurados, comprueba que la compra esté pagada y vinculada al identificador opaco de la cuenta del backend. Registra el crédito una vez y consume la compra en Google Play. Los reintentos no suman créditos adicionales. Antes de abrir ventas, probá el circuito con una versión de pruebas de Play y un usuario autorizado. El MVP no procesa automáticamente avisos de reembolsos posteriores de Play.

Las pruebas locales no requieren claves ni pagos. Desde `flutter_app` ejecutá `python -m unittest discover -s backend -v`.

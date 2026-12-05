# Backend privado de análisis

La app usa una sesión de dispositivo como bearer. Las compilaciones anteriores
envían un token de Firebase Authentication después de iniciar sesión con Google
o Apple. Para ese flujo anterior, configurá `BANKNOTE_FIREBASE_PROJECT`
con el ID exacto del proyecto de Authentication y usá credenciales de
aplicación con permisos `firebaseauth.users.get` y `firebaseauth.users.delete`
en ese proyecto. El servidor verifica firma, proyecto, vencimiento, proveedor
y revocación. El UID mantiene el saldo y el historial entre dispositivos.
La primera sesión de cada cuenta crea dos créditos de análisis de forma
atómica. La clave de OpenAI se configura en el servidor con `OPENAI_API_KEY`.

Para pruebas aisladas, `python backend/server.py create-user tester` desde
`flutter_app` crea una cuenta local con un token de prueba. Guardá ese token
en un lugar privado. Las cuentas de prueba mantienen su saldo e historial
propios y requieren un token aprovisionado explícitamente.

`DELETE /account` requiere un token de ID con autenticación en los últimos
cinco minutos. Antes de llamar desde una cuenta Apple, el cliente revoca la
autorización de Apple al reautenticar. El servidor bloquea nuevas operaciones,
elimina los datos de la cuenta y elimina su identidad de Firebase Auth.
Devuelve `{"deleted": true}` cuando termina. Si falla durante el borrado, se
puede reintentar con un token reciente. Se conserva solo un marcador con hash
de la cuenta para evitar que un token anterior vuelva a crearla durante un
reintento. Las sugerencias de catálogo agregadas se mantienen sin vínculo a
la cuenta.

Iniciá con `python backend/server.py serve`. El servidor escucha en `127.0.0.1:8080`. Para una prueba Android local, `adb reverse tcp:8080 tcp:8080` conecta la app al puerto de la computadora. La configuración de depuración puede usar HTTP local. Para acceso externo, usá HTTPS con un proxy inverso y límites de tráfico delante del proceso. Este servidor está pensado para una beta privada con cuentas aprovisionadas por su operador.

El modelo se configura con `OPENAI_MODEL` y por defecto usa `gpt-6-luna`. El backend envía las imágenes a OpenAI con `store: false`, junto con las referencias del catálogo. SQLite guarda informes, saldo y el estado de compras. Las fotos no quedan en SQLite. Compartir fotos con OpenAI debe estar indicado al usuario. El informe describe señales visibles y límites de la toma. Su confianza se refiere a esas observaciones.

## Identificación por tandas y sugerencias de catálogo

`/identify` prueba primero la moneda de la región, luego las monedas de
países limítrofes, USD, EUR y hasta cinco billetes del historial local.
La última tanda incluye las referencias restantes. Una coincidencia exacta
detiene la búsqueda. El cliente usa la región configurada en el teléfono
como aproximación. Si el proxy calcula el país de conexión, configurá
`BANKNOTE_COUNTRY_HEADER` con el nombre del encabezado que el proxy sobrescribe
para toda solicitud. El servidor usa el país solo para ordenar candidatos.

Cuando la búsqueda en el catálogo termina sin una coincidencia exacta, la
app solicita al backend que consulte la web del emisor usando la moneda y la
denominación que pudo leer. La búsqueda se limita a dominios de emisores
del catálogo y del directorio de autoridades monetarias. Después compara
frente y dorso con los diseños documentados. Si confirma el país, el valor y la serie, devuelve
`outside_catalog` con identidad y enlaces oficiales. Si encuentra medidas de
seguridad documentadas para esa serie, también devuelve un plan de captura
y permite elaborar el mismo informe fotográfico que para un billete del
catálogo. Prepará el proxy para identificaciones que puedan tardar varios
minutos.

Si la primera tanda detecta que una foto inicial claramente muestra algo
ajeno a un billete, devuelve `not_banknote` y omite las demás tandas y la búsqueda web.
Una foto dudosa sigue el flujo de identificación habitual. La identificación
consume un intento diario, sin descontar un crédito de análisis.

Para ver las sugerencias que el backend registra automáticamente, ejecutá
`python3 backend/server.py catalog-suggestions` desde `flutter_app/` con el
mismo `BANKNOTE_DB` del servicio. Cada sugerencia agrupa observaciones por
identidad y guarda los datos del billete, las fuentes y un contador. La cola
excluye fotos, números de serie e identificadores de usuario. El catálogo
oficial se actualiza mediante el proceso de revisión habitual.

### Abrir la bandeja

La API de la beta de `fakebanknotedetector` está en
`https://banknote-api-921007427435.southamerica-east1.run.app`.
[Abrir la bandeja privada de sugerencias](https://banknote-api-921007427435.southamerica-east1.run.app/catalog-inbox).

El proyecto `fakebanknotedetector` tiene Firestore en `southamerica-east1`.
[Abrir los datos del proyecto](https://console.firebase.google.com/project/fakebanknotedetector/firestore/databases/-default-/data).
Las sugerencias aparecen en `banknote_backend/v1/catalog_suggestions` después
de que la API registre la primera.

En un backend con `CATALOG_INBOX_TOKEN` configurado, guardá como favorito
`/catalog-inbox` en la URL de la API. La página acepta el token de operador
y muestra las sugerencias con enlaces a los emisores. El token va en
el encabezado de autorización y se guarda como secreto del servicio.

Para desplegar con almacenamiento duradero, el contenedor usa
`BANKNOTE_STORAGE=firestore`, escucha en `0.0.0.0:$PORT` y accede a Firestore
con las credenciales de la cuenta de servicio. Configurá
`BANKNOTE_FIRESTORE_PROJECT` si necesitás indicar el proyecto explícitamente.
El despliegue en Cloud Run requiere una cuenta de facturación vinculada.
El modo SQLite sigue disponible para ejecutar pruebas locales.

La API devuelve `GET /account` y acepta `POST /analyze` con bearer token,
`Idempotency-Key` y JSON con `noteId`, `language`, `images` e `imageRoles`.
Este último campo debe coincidir con el plan de `/identify` y cada imagen
con su rol en el mismo orden. El servidor verifica que las fotos iniciales
pertenezcan a la misma identificación, cuenta e idioma. En solicitudes de
clientes anteriores sin `imageRoles`, interpreta las fotos en orden frente,
dorso, detalle y contraluz.

Cada imagen debe ser JPEG base64 de hasta 2 MB. El servidor cobra un crédito
al reservar el análisis, lo devuelve ante fallos y reutiliza el informe si
se repite la misma solicitud con la misma clave. Si el proceso se interrumpe,
al reiniciar devuelve los créditos de reservas incompletas. Ejecutá un
único proceso servidor por archivo de base de datos. El registro HTTP
incluye método y ruta, sin tokens ni cuerpos. Configurá el proxy para
mantener excluidos los encabezados de autorización y los cuerpos de sus
registros.

`POST /identify` recibe el mismo bearer token y JSON con el JPEG frontal en
`image`, el dorso en `backImage`, la foto a contraluz en `backlightImage` y
el idioma en `language`. El modelo usa el frente como referencia inicial
y las tomas adicionales para complementar la identificación. Devuelve `status` (`matched`, `ambiguous`,
`outside_catalog`, `not_banknote` o `unidentified`), `observation` y hasta tres `candidates` con `noteId`,
país, moneda, denominación, serie y justificación. Los candidatos se validan
contra el catálogo. Requiere saldo disponible y permite diez intentos por
cuenta al día UTC sin descontar créditos de análisis. Si ya hay un resultado
para las mismas fotos e idioma, lo reutiliza. Se guardan hashes de las fotos.

Con `outsideCatalogReview: true`, la respuesta `outside_catalog` incluye
`outsideCatalog.metadata` y `outsideCatalog.sources`. Cuando hay medidas de
seguridad documentadas, `outsideCatalog` también incluye `noteId`,
`captureRoles` y `detailFeature`. Enviá ese identificador y plan a `/analyze`
con las fotos iniciales y usá `report.outsideCatalog` para mostrar la
identidad y las fuentes, incluso al abrir el informe desde el historial.
La búsqueda y el registro de sugerencias no descuentan un crédito. El
informe completo sigue la política de cobro y devolución de `/analyze`.

Con `genericReview: true` en `/identify` y las tres fotos iniciales, el
servidor puede devolver `genericReview.noteId` cuando falta una identificación
exacta o una guía de seguridad de la serie. El cliente lo usa en `/analyze`
con el mismo plan inicial para generar automáticamente el informe con las fotos
iniciales. La misma llamada al modelo recupera emisor, región, moneda,
denominación y año cuando se distinguen en las tomas. `report.genericReview`
incluye la identidad, las medidas visibles o posibles y la foto que respalda
cada observación. Si la evidencia es
insuficiente, entrega un resultado con una indicación para mejorar la captura.
El informe usa la misma reserva de crédito que un informe con referencia.
Los candidatos sin verificar quedan en la bandeja interna para revisión con
el emisor antes de cualquier incorporación al catálogo oficial.

Para una identificación exacta devuelve también `captureRoles` y
`detailFeature`. Enviá las fotos iniciales a `/analyze` con
`reportStage: 'initial'` y roles `['front', 'back', 'backlight']`. El informe
indica si conviene un acercamiento a una microimpresión documentada que
todavía no se pudo leer mediante `detailAvailable` y `detailFeature`.

Para actualizar ese informe, reutilizá el mismo `Idempotency-Key` con
`reportStage: 'refinement'`, las tres fotos iniciales y el detalle al final
con roles `['front', 'back', 'backlight', 'detail']`. La actualización reutiliza la
entrada del historial y el crédito del informe inicial. Ante un fallo,
el informe anterior sigue disponible y podés reintentar la actualización.

Las versiones anteriores también pueden identificar con el frente solo,
o abrir un informe con `['front', 'back']` y agregar contraluz o detalle más
adelante. El campo `serialNumber` contiene una transcripción legible del
frente. Si el modelo no lo distingue allí, busca en el dorso, la toma a
contraluz y, cuando se agrega, el detalle. El informe guarda el número
observado cuando puede transcribirlo completo. El número leído no se valida
contra registros ni prueba autenticidad.

El informe distingue la presencia visible de una banda o un hilo de su
comportamiento al inclinar el billete. La toma a contraluz aporta evidencia
para la marca de agua y un hilo embebido cuando la iluminación lo permite.

## Análisis con IA sin cuenta

`POST /guest/session` emite una sesión anónima después de verificar el
dispositivo. Es el acceso que usa la app en Android e iOS.
El servidor requiere `GUEST_SESSION_SECRET`, un secreto estable de al menos
32 caracteres. Rotarlo cambia las credenciales y saldos de invitado. Usá un
secreto distinto para cada entorno y guardalo en el gestor de secretos.

- **Android.** Vinculá Play Integrity en Play Console a un proyecto de Google
  Cloud, habilitá la API y autorizá la identidad del backend para decodificar
  tokens. Pasá el número de proyecto al cliente con
  `--dart-define=PLAY_INTEGRITY_CLOUD_PROJECT_NUMBER=...`. En el servidor,
  configurá `PLAY_GUEST_ENABLED=true` y `PLAY_GUEST_CERT_SHA256` con la huella
  del certificado de **firma de Play**. El servidor exige la app reconocida,
  un dispositivo compatible y una instalación con licencia. Un dispositivo
  verificado recupera su saldo al reinstalar con el mismo perfil y firma.
- **iOS.** Creá una clave para DeviceCheck y montala como secreto en el
  backend. Configurá `APPLE_GUEST_ENABLED=true`, `APPLE_DEVICECHECK_KEY_FILE`,
  `APPLE_DEVICECHECK_KEY_ID`, `APPLE_DEVICECHECK_TEAM_ID` y
  `APPLE_DEVICECHECK_TRIAL_BIT` con un bit reservado para esta app. Para el
  entorno de desarrollo existe `APPLE_DEVICECHECK_DEVELOPMENT=true`. Un iPhone
  ya marcado no vuelve a recibir los dos chequeos después de reinstalar. El
  saldo sin usar se conserva durante la instalación que lo recibió.
  El cliente genera tokens independientes para consultar y actualizar el bit;
  desplegá esta versión del backend antes de distribuir el cliente actualizado.
  La actualización del bit y el guardado de créditos no son una transacción
  compartida: si el servidor falla entre ambos pasos, el bono puede perderse.

Probá con dispositivos físicos y bases de datos separadas antes de publicar.
Las compilaciones anteriores conservan su acceso con
Google o Apple. Los saldos e informes anteriores quedan con esas cuentas y no
se migran automáticamente a un dispositivo invitado.

## Suscripciones con Google Play

El producto `fakebilldetector_ai` usa los planes autorrenovables `month` y
`year`. La app lee de Play los precios de los planes base. La cuenta vinculada
tiene chequeos con IA ilimitados y sin anuncios mientras el período pagado
esté vigente. Si se cancela la renovación, los beneficios siguen disponibles
hasta el vencimiento. Un reembolso confirmado, total o parcial, termina ambos
beneficios cuando el servidor lo verifica con Google Play.

Autorizá la cuenta de servicio que ejecuta el backend para consultar
suscripciones y pedidos y confirmar compras de esta app en la API de Android
Publisher. Usá las credenciales de la identidad del servicio en Cloud Run.
Habilitá `PLAY_SUBSCRIPTIONS_ENABLED=true` y `PLAY_ALLOW_TEST_PURCHASES=true`
en un backend de pruebas con datos separados para probar ambos planes en el
canal interno de Google Play. En producción habilitá solo
`PLAY_SUBSCRIPTIONS_ENABLED=true`. `POST /subscriptions/play/redeem` recibe el
token de compra con la sesión autenticada. El servidor verifica la identidad,
el plan, el pago y el período, y confirma la compra con Google Play.
La cuenta y el flujo de IA vuelven a verificar los períodos al usarse. Esta
implementación no requiere notificaciones de Play para renovar el acceso en
la próxima consulta.

En el modo invitado, la compra lleva un identificador opaco distinto del de
las cuentas anteriores. **Recuperar compras** verifica el comprobante de Play
y, si corresponde, reasigna el acceso a otro Android. Los comprobantes
vinculados a las cuentas Firebase anteriores siguen en su flujo original.
La compra histórica `remove_ads` se recupera por separado. La compra de
suscripciones de App Store usa StoreKit y la API de servidor de Apple.

## Suscripciones de App Store

Instalá `backend/play-requirements.txt` para el servidor local o
`backend/cloud-requirements.txt` en Cloud Run; ambos fijan la Apple App Store
Server Library en 3.1.2. En App Store Connect, configurá los productos
autorrenovables `fakebanknotedetector_ai_month` y
`fakebanknotedetector_ai_year` para el bundle `com.appsimple.fakebanknotedetector`.
Los números internos de producto de App Store Connect no se envían a StoreKit.

Habilitá `APPLE_SUBSCRIPTIONS_ENABLED=true` y configurá en el entorno del
backend `APPLE_ISSUER_ID`, `APPLE_KEY_ID` y `APPLE_PRIVATE_KEY_PATH`. El último
debe apuntar al archivo `.p8` de clave In-App Purchase de App Store Connect,
montado como secreto privado fuera del repositorio. El servidor usa el bundle
ID fijo documentado arriba y las raíces públicas Apple incluidas en
`backend/apple_root_certificates/`; esas raíces se cargan localmente y no se
descargan al iniciar el servidor. En producción, configurá `APPLE_APP_ID` con
el ID numérico de la app de App Store Connect. La verificación firmada de
producción queda cerrada si falta ese valor. Para pruebas de sandbox sin el ID,
habilitá explícitamente `APPLE_SUBSCRIPTIONS_ALLOW_SANDBOX=true`. No guardes la
clave `.p8` ni sus contenidos en Git o en los logs.

`GET /account` devuelve `appleAppAccountToken`, un UUID estable asociado a la
cuenta del backend. StoreKit lo incluye en cada compra nueva.
`POST /subscriptions/apple/redeem` recibe el JWS de transacción de StoreKit y
`restore: true` solo durante una restauración explícita. El servidor verifica
la firma/cadena del JWS con la Apple App Store Server Library y las raíces
locales; luego confirma transacción y estado actual con App Store Server API.
Solo concede acceso para esos productos, bundle, períodos vigentes y
transacciones no revocadas.
El servidor vincula cada `originalTransactionId` a la cuenta backend: una
compra normal exige que el `appAccountToken` firmado coincida y no transfiere
titularidad. Una restauración explícita puede transferir una transacción activa
entre cuentas invitadas de iOS cuando ya existe un owner invitado, pero nunca
desde o hacia cuentas Firebase ni para una primera reclamación con token
distinto o ausente. `GET /account` y las operaciones de análisis revalidan las
filas Apple cada cinco minutos y usan una respuesta verificada por un máximo de
quince minutos ante una caída transitoria de Apple. No se implementaron
notificaciones de servidor de App Store.

## Recuperación de créditos anteriores con Google Play

Instalá las dependencias de `play-requirements.txt`. Configurá `GOOGLE_APPLICATION_CREDENTIALS` con la ruta privada de una cuenta de servicio autorizada para Android Publisher en Play Console. Definí `PLAY_CREDIT_SKU` con el producto consumible de esta app y `PLAY_CREDITS_PER_PACK` con la cantidad vendida, que por defecto es cinco.

`POST /credits/redeem` recibe `purchaseToken`. Consulta a Play con el paquete y el SKU configurados, comprueba que la compra esté pagada y vinculada al identificador opaco de la cuenta del backend. Registra el crédito una vez y consume la compra en Google Play. Los reintentos no suman créditos adicionales. Antes de abrir ventas, probá el circuito con una versión de pruebas de Play y un usuario autorizado. El MVP no procesa automáticamente avisos de reembolsos posteriores de Play.

Las pruebas locales no requieren claves ni pagos. Desde `flutter_app` ejecutá `python -m unittest discover -s backend -v`.

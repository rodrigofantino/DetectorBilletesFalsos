# Análisis de billetes con IA

El flujo de beta empieza con tres fotos del billete. La app guía la captura
del frente, del dorso y de una toma a contraluz para revisar la marca de agua.
El informe muestra las coincidencias, los indicios y las diferencias visibles,
la toma que respalda cada observación y las medidas pendientes de revisar.

## Primera prueba Android

1. Creá un proyecto en OpenAI Platform, agregá saldo en API Billing y creá una
   clave de ese proyecto con acceso a Responses. La clave queda en el backend.
2. Configurá las opciones de Firebase Authentication de la app según
   [README.md](README.md). En una terminal PowerShell, desde `flutter_app`,
   configurá `BANKNOTE_FIREBASE_PROJECT` y las credenciales del backend
   según [backend/README.md](backend/README.md) y ejecutá:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File tool/start_ai_beta.ps1
   ```

   El lanzador pide la clave de OpenAI en el primer arranque y la guarda cifrada con Windows
   DPAPI en `%LOCALAPPDATA%/DetectorBilletesFalsos/openai-beta.dpapi`. Los próximos
   arranques con el mismo usuario de Windows la cargan automáticamente.
   Si el servidor se inició con el lanzador anterior, la clave de esa sesión
   no se guardó y se debe ingresar una vez en el lanzador actualizado.
   Para reemplazar la clave, detené el servidor y ejecutá el mismo comando con
   `-ReplaceKey` al final. Dejá la terminal abierta mientras probás la app.
   Para cambiar el modelo configurá `OPENAI_MODEL` en esa
   terminal antes de iniciar. El valor predeterminado es `gpt-6-luna`.
3. Con el emulador o teléfono Android conectado por ADB, en otra terminal:

   ```powershell
   adb reverse tcp:8080 tcp:8080
   flutter run -d emulator-5554 --dart-define-from-file=config/local-defines.json
   ```

   En el archivo de opciones local configurá `AI_BACKEND_URL` como
   `http://127.0.0.1:8080` para usar el túnel de ADB. En un teléfono reemplazá
   `emulator-5554` por el ID de `flutter devices`.
   En Windows, si ADB no está en PATH, usá
   `& "$env:LOCALAPPDATA/Android/sdk/platform-tools/adb.exe" reverse tcp:8080 tcp:8080`.
4. Entrá a **Analizar con IA** e iniciá sesión con Google. En **Iniciar análisis**
   tocá el disparador para tomar cada foto. Mantené visible el número de
   serie en la toma del frente. Para la tercera foto, poné una luz difusa
   detrás del billete y apuntá desde el otro lado. Si el informe ofrece un
   detalle, podés agregarlo para evaluar una microimpresión. El informe
   muestra el número de serie cuando se distingue con claridad en alguna
   de las fotos.

Cada cuenta nueva tiene dos análisis de prueba. El servidor conserva el saldo
y el historial para recuperarlos al iniciar sesión con la misma cuenta en otro
dispositivo. Las imágenes se envían al
servidor y a OpenAI. El historial guarda el informe y el número de serie leído
cuando está disponible. Las fotos no quedan en el historial.

## Compras y publicación

Los créditos pagos requieren un producto consumible activo de Google Play
para el paquete Android existente y acceso autorizado de una cuenta de servicio
a la API de Google Play. Configurá `PLAY_CREDIT_SKU`,
`GOOGLE_APPLICATION_CREDENTIALS` y opcionalmente `PLAY_CREDITS_PER_PACK` en el
servidor. Instalá `backend/play-requirements.txt`. Para probar compras reales
usá una compilación distribuida mediante una pista de prueba de Play con un
usuario habilitado. El saldo de OpenAI solo cubre las llamadas a Luna.

Para una beta remota, publicá el backend detrás de HTTPS y compilá la app
con esa URL. [La documentación del backend](backend/README.md) describe la
operación y el almacenamiento.

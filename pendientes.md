# Pendientes para producción

## Backend y sesiones invitadas

- [x] Backend del catálogo actualizado en producción y habilitado. Verificado el 2026-12-03 en `banknote-api-00009-q9h`, con 100 % del tráfico en la última revisión lista.
- [ ] Confirmar la configuración Android de Play Integrity: proyecto de Cloud, API habilitada, `PLAY_GUEST_ENABLED`, `PLAY_GUEST_CERT_SHA256` con la huella de firma de Play y `GUEST_SESSION_SECRET` en Secret Manager.
- [x] Habilitar `PLAY_SUBSCRIPTIONS_ENABLED=true` en producción. Verificado el 2026-12-02 en la revisión `banknote-api-00008-5hn`, con el 100 % del tráfico y sin otros cambios de configuración.
- [ ] Confirmar los permisos de la cuenta de servicio de Google Play y probar compras y renovaciones reales.
- [x] Corregir el ID del producto de suscripción Android en producción a `fakebilldetector_ai`: revisión `banknote-api-00015-giv` (2026-12-05). Falta probar una compra real.
- [ ] Suscripciones Apple configuradas en producción, revisión `banknote-api-00022-sip` (2026-12-05), con clave privada en Secret Manager y App Apple ID `6840624221`. Sandbox activado temporalmente para App Review a pedido del usuario; desactivarlo cuando finalice la revisión y verificar que los accesos de prueba dejen de funcionar. La autenticación con Sandbox respondió; producción devolvió HTTP 401 para una transacción ficticia. Verificar compra y restauración reales.
- [ ] **Apple DeviceCheck (iOS).** Clave habilitada y montada desde Secret Manager; variables configuradas en producción, revisión `banknote-api-00012-yar` (5 de diciembre de 2026). Pendiente validar con un iPhone físico que Apple acepte la clave, que la primera instalación reciba dos chequeos y que reinstalar en el mismo equipo no vuelva a otorgarlos.

## Pruebas de tienda y publicación

- [ ] Subir `flutter_app/build/app/outputs/bundle/release/app-release.aab` a la prueba interna de Google Play.
- [ ] Confirmar que la firma del AAB corresponde a la clave de carga registrada en Play Console; resolverlo antes de publicar si Play la rechaza.
- [ ] Probar en Android la compra, la restauración y la consulta de suscripción al iniciar la app; confirmar plan y vencimiento en Settings.
- [ ] Cuando Apple habilite los productos para pruebas, probar compra, restauración y consulta al iniciar en iOS; confirmar plan y vencimiento en Settings.
- [ ] Enviar los productos de Apple a revisión y verificar que ambos IDs estén disponibles para la app y el bundle correctos.
- [ ] Si la prueba interna de Android sale bien, promover a producción esa misma versión ya probada.

## Mejora posterior

- [ ] Evaluar y configurar App Store Server Notifications V2 para recibir antes cancelaciones y revocaciones. El backend actual consulta el estado periódicamente y limita el acceso con una ventana de verificación.

## Billetes sugeridos para incorporar

- [x] Argentina, ARS 10, emisión 2016 (Manuel Belgrano).
- [x] Argentina, ARS 20, diseño de 2000 (Juan Manuel de Rosas).
- [x] Argentina, ARS 20, emisión 2017 (Guanaco).
- [x] Argentina, ARS 500, emisión 2016 (Yaguareté).
- [x] Argentina, ARS 1.000, emisión 2017 (Hornero).
- [x] Eurozona, EUR 10, primera serie.
- [ ] México, MXN 500, familia F (Diego Rivera y Frida Kahlo).
- [ ] Estados Unidos, USD 100, serie 2006 (diseño 1996–2013). Confirmar la identificación provisional de Firebase.
- [ ] Al incorporar variantes, documentar el año de los diseños existentes cuando el emisor lo confirme, para que el explorador pueda elegir la portada correcta.
- [x] Antes de publicar las altas, actualizar la referencia de validación de Flutter preservando la verificación de los registros importados, validar los recursos oficiales y probar las variantes en Flutter y en el reconocimiento del backend. Catálogo actualizado en Cloud Run, revisión `banknote-api-00009-q9h`.

Las sugerencias de Argentina ARS 10.000 (2024), EUR 5 y EUR 100 (Europa),
México MXN 200 (familia G) y XOF 5.000 (BCEAO 2003) ya están representadas.
MXN 500 F requiere autorización expresa de SHCP para reproducir su imagen;
USD 100 requiere un anverso verificado de la serie 2006 (H), no 2006A, y una
forma de uso compatible con las reglas de BEP. Los registros de 1.000 CFA sin
emisor y 500 sin moneda quedan pendientes de identificar.

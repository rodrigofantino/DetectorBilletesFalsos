# Países sin billetes en el catálogo

## Criterio

Esta lista compara el universo de 195 Estados (193 miembros de la ONU más
Palestina y Ciudad del Vaticano) con el catálogo canónico activo:
`godot/data/currencyinfo.json`.

- Se considera cubierto un país con una ficha propia en `CurrencyInfo`.
- Los países que usan el euro se consideran cubiertos por la ficha común
  `Eurozone`; no se duplican billetes idénticos por país.
- Los países de la Unión Monetaria del Caribe Oriental se consideran cubiertos
  por las fichas regionales XCD de la ECCB; no se duplican billetes compartidos
  por cada Estado miembro.
- Los países de la UEMOA se consideran cubiertos por las fichas regionales XOF
  de la BCEAO; no se duplican billetes compartidos por cada Estado miembro.
- Los países de la CEMAC se consideran cubiertos por las fichas regionales XAF
  de la BEAC; no se duplican billetes compartidos por cada Estado miembro.
- Liechtenstein se considera cubierto por las fichas CHF de Suiza: conforme al
  Tratado Monetario, usa los billetes emitidos por el Banco Nacional Suizo.
- Hong Kong y Taiwán ya aparecen en el catálogo, pero no se cuentan dentro del
  universo de 195 Estados.
- La lista no agrega billetes ni reemplaza la verificación oficial exigida por
  `add_banknote.md`.

Las fichas compartidas no requieren duplicar los billetes de una misma moneda.
La lista actualizada contiene **41 entradas pendientes**, correspondientes a
países con billetes o emisión por relevar. Los diez países que utilizan billetes
de otras autoridades indicados al final ya tienen fichas propias.

## Actualizaciones de esta sesión (2026-10-10)

- [x] CEMAC: el selector y la revisión muestran Camerún, República
  Centroafricana, República del Congo, Gabón, Guinea Ecuatorial y Chad con los
  mismos tres billetes BEAC XAF de 10.000, 5.000 y 2.000. Se conservaron las
  fichas e identificadores únicos; no se agregaron seis series nacionales.
  [Emisor y miembros oficiales](https://www.beac.int/beac/la-beac/).
- [x] Brasil, `brl_200`: ficha existente completada con serie, tokens de
  reconocimiento y dos pasos específicos de revisión en los 62 idiomas
  activos. No es una incorporación de un país nuevo.
  [Referencia oficial](https://www.bcb.gov.br/novasnotas/nota-200-reais.html).
- [x] Lote de cinco países: 15 billetes nuevos completos; catálogo de 334 a
  349 registros. Imágenes originales oficiales conservadas sin recortar,
  redimensionar ni recomprimir; textos del billete y de revisión completos
  para los 62 idiomas activos. No se necesitó una fuente no oficial.
  Los datos siguen el diseño/serie de cada imagen, aunque existan variantes
  posteriores de firma que también circulen.
- [x] Compatibilidad y verificación de los 15 registros en Godot aprobadas;
  flujo visual revisado a 360 × 640. La validación release del catálogo global
  sigue fallando por datos legacy ajenos al lote: el primer error es la serie
  vacía de `brl_100`.

### Referencias del lote

| País | Tres denominaciones más altas | Serie de las imágenes | Referencias oficiales |
| --- | --- | --- | --- |
| Noruega | NOK 1000, 500, 200 | VIII; emisiones 2019, 2018 y 2017 | [1000](https://www.norges-bank.no/en/topics/notes-and-coins/legal-tender-notes-coins/1000-krone-note/), [500](https://www.norges-bank.no/en/topics/notes-and-coins/legal-tender-notes-coins/500-krone-note/), [200](https://www.norges-bank.no/en/topics/notes-and-coins/legal-tender-notes-coins/200-krone-note/) |
| Suecia | SEK 1000, 500, 200 | 2015–2016 | [1000](https://www.riksbank.se/en-gb/payments--cash/notes--coins/notes/valid-banknotes/1000-krona-banknote/), [500](https://www.riksbank.se/en-gb/payments--cash/notes--coins/notes/valid-banknotes/500-krona-banknote/), [200](https://www.riksbank.se/en-gb/payments--cash/notes--coins/notes/valid-banknotes/200-krona-banknote/) |
| Polonia | PLN 500, 200, 100 | Gobernantes polacos; emisiones 2017, 2016 y 2014 | [500](https://static.nbp.pl/strony/bezpiecznepieniadze/500.html), [200](https://static.nbp.pl/strony/bezpiecznepieniadze/200.html), [100](https://static.nbp.pl/strony/bezpiecznepieniadze/100.html) |
| República Checa | CZK 5000, 2000, 1000 | Versiones 2023, 2007 y 2008 | [5000](https://www.cnb.cz/en/banknotes-and-coins/banknotes/5000-czk/), [2000](https://www.cnb.cz/en/banknotes-and-coins/banknotes/2000-czk/), [1000](https://www.cnb.cz/en/banknotes-and-coins/banknotes/1000-czk/) |
| Rumania | RON 500, 200, 100 | Polímero 2005, 2006 y 2005 | [Galería de circulación y seguridad por denominación](https://www.bnr.ro/764-bancnote-in-circulatie) |

Los anversos de Noruega, Suecia, Polonia y República Checa conservan las marcas
SPECIMEN/WZÓR de los archivos del emisor. Las imágenes rumanas proceden de la
galería actual del BNR; se mantiene el crédito al banco en la ficha.

## Pendientes: países con billetes o emisión para relevar

- [x] Macedonia del Norte — MKD 2000, 1000 y 500, completos en los 62 idiomas.
  Compatibilidad aprobada: 352 registros; revisión guiada y UI a 360 × 640
  verificadas. Release global conserva el fallo legacy de serie en `brl_100`.
  - Imágenes alternativas autorizadas por el usuario ante los errores 403
    del emisor: [2000, IBNS](https://www.theibns.org/joomla/index.php?option=com_content&view=article&id=577),
    [1000, Banknote Index](https://banknoteindex.com/browse.mhtml?browseBy=Id&browse=55444)
    y [500, Banknote Index](https://banknoteindex.com/browse.mhtml?browseBy=Country&browse=Macedonia&offset=63).
    Anversos completos, originales sin recortar ni recomprimir; 1000 y 500
    son specimens de enero de 2003; 2000 corresponde a noviembre de 2016.
    Los permisos de reutilización de estas fuentes no están aclarados; no se
    presentan como imágenes con licencia libre y se conserva la atribución.
  - Las tres denominaciones más altas están corroboradas en el
    [Boletín Oficial de 2025, estados del NBRM de 2024](https://slvesnik.com.mk/Issues/7d79361c7ed241d5a249329101768ac5.pdf).
    Seguridad contrastada con la [guía oficial de 2016](https://www.nbrm.mk/WBStorage/Files/WebBuilder_Know_Your_Banknotes_2016.pdf)
    y los materiales educativos del emisor. Los intentos oficiales incluyeron
    la [página de características](https://www.nbrm.mk/karakteristiki-na-novite-knizni-pari-en.nspx),
    [billetes en circulación](https://www.nbrm.mk/banknotes_in_circulation-en.nspx),
    la guía y las imágenes enlazadas: HTTP 403. Los originales de Numista
    también devolvieron 403; Commons no ofreció un fallback libre pertinente.
- [x] Madagascar — MGA 20.000, 10.000 y 5.000, NG17 de 2017; completos en los
  62 idiomas. Compatibilidad aprobada: 355 registros; revisión guiada y UI a
  360 × 640 verificadas. Release global conserva el fallo legacy de `brl_100`.
  - Seguridad verificada en el [decreto oficial 2017-400](http://nouveauxbillets.bfm.mg/pdf/DECRET_num_2017_400.pdf):
    marca de agua de cebú y valor; marcas táctiles de triángulo y dos líneas,
    cuadrado y dos líneas, círculo y una línea, respectivamente.
  - Imágenes originales completas de [20.000](http://www.banknote.ws/COLLECTION/countries/AFR/MAD/MAD0104.htm),
    [10.000](http://www.banknote.ws/COLLECTION/countries/AFR/MAD/MAD0103.htm) y
    [5.000](http://www.banknote.ws/COLLECTION/countries/AFR/MAD/MAD0102.htm)
    del catálogo Bank Note Museum / banknote.ws. Son escaneos de circulación,
    no specimens oficiales; se conservan sin recortar ni recomprimir.
    El sitio no publica licencia explícita de reutilización; se registra el
    riesgo y se conserva la atribución, sin afirmar que sean imágenes libres.
  - Intentos oficiales: [sitio NG17](http://nouveauxbillets.bfm.mg/), sus
    publicaciones, galería y carteles; decreto y
    [comunicado](http://nouveauxbillets.bfm.mg/pdf/NG17_communique_vf.pdf),
    cuyos PDF contienen páginas escaneadas enteras sin imágenes de billetes
    separables; [sitio actual BFM](https://www.banky-foibe.mg/), configuración
    y recursos públicos. No se encontraron anversos individuales oficiales.
    Se utiliza HTTP en el sitio NG17 porque su certificado HTTPS está incompleto.
  - Los cambios de firma e hilo de 2025 de 20.000 y 10.000 no retiraron las
    emisiones anteriores, según la [aclaración del emisor recogida por 2424.mg](https://2424.mg/monnaie-un-nouveau-fil-de-securite-pour-la-nouvelle-serie-de-billets-actualises-de-10-000-et-20-000-ariary/).
    Estas fichas describen las imágenes de 2017 y sus medidas, sin mezclar
    características de las variantes posteriores.
- [x] Malaui — MWK 5000 y 2000, fechados el 1 de octubre
  de 2021 y emitidos en 2022; MWK 1000, variante de 2020 con holograma de pez.
  Textos completos en los 62 idiomas; compatibilidad aprobada con 358
  registros, revisión guiada y UI a 360 × 640 verificadas. Release global
  conserva el fallo legacy de serie vacía en `brl_100`.
  - Datos contrastados con el [material del RBM presentado a IACA](https://currencyaffairs.org/document/malawi-5000-kwacha/),
    el [fabricante Louisenthal](https://www.louisenthal.com/de/highlights/neuigkeiten/aktuelle-banknoten-themen/translate-to-german-malawis-new-5000-kwacha-advanced-security-for-the-warm-heart-of-africa),
    [Keesing](https://platform.keesingtechnologies.com/malawi-issues-new-high-denomination-banknote-5000-kwacha/),
    [aviso del RBM conservado por Secura](https://securamonde.com/wp-content/uploads/2016/11/English-Newspaper-Notice-on-K2000-Banknote-11.1.-2016-image-3-1.pdf)
    y [Numista para 1000](https://en.numista.com/320785).
    Marca de agua de Banda (5000/1000) o Chilembwe (2000), más valor;
    dos cuadrados, dos círculos y cuatro puntos táctiles, respectivamente.
  - Anversos íntegros de [5000](http://www.banknote.ws/COLLECTION/countries/AFR/MLW/MLWW2022-5000.htm),
    [2000](http://www.banknote.ws/COLLECTION/countries/AFR/MLW/MLWW2022-2000.htm)
    y [1000](http://www.banknote.ws/COLLECTION/countries/AFR/MLW/MLW0067.htm#2020)
    de Bank Note Museum / banknote.ws. Escaneos de circulación conservados
    sin recortar ni recomprimir, sin marcas de agua del catálogo. No hay una
    licencia de reutilización explícita: riesgo registrado y crédito retenido,
    sin presentar las imágenes como libres ni como specimens oficiales.
  - Intentos oficiales: dominios RBM con/sin www, HTTP y HTTPS; páginas de
    moneda, billetes y sitemap, sin respuesta. Descargas de póster y folleto
    del emisor alojados en IACA y PDF original de su proveedor: HTTP 403.
    La vista previa accesible es una página editorial combinada, no un
    anverso individual extraíble sin recortar. No se usó ese recorte.
    La actualización de fecha y firma de 5000 observada en 2026 conserva el
    diseño; estas fichas identifican las variantes de las imágenes cargadas.
- [ ] Mauritania
  - **Bloqueado (2026-09-07):** el decreto oficial de la nueva unidad
    monetaria confirma las denominaciones actuales de 1000, 500 y 200 MRU
    ([Journal Officiel](https://msgg.gov.mr/sites/default/files/2020-11/JO%201402%20BIS%20FR%2027%2012%202017.pdf));
    la BCM es el emisor, pero su sitio oficial no expone specimens individuales
    reutilizables. Se intentaron BCM y la documentación oficial/estatal de AMI,
    y no se encontraron archivos pertinentes con licencia explícita en
    Wikimedia Commons. No incorporar imágenes de catálogos o subastas sin una
    licencia verificable; reintentar cuando BCM publique assets completos.
- [ ] Mozambique
  - **Bloqueado (2026-09-07):** el Banco de Moçambique confirma la serie
    2024 y las denominaciones MZN 1000, 500 y 200 en sus [anuncios oficiales](https://www.bancomoc.mz/en/media/highlights/banco-de-mocambique-releases-metical-app/)
    y en el [aviso de emisión](https://www.bancomoc.mz/media/v41le3wr/aviso-n-%C2%BA-8-gbm-2024-estabelece-a-emiss%C3%A3o-de-notas-e-moedas-do-metical-da-s%C3%A9rie-2024-e-define-as-respectivas-caracter%C3%ADsticas.pdf),
    pero los assets públicos encontrados son pósteres o PDFs anotados y no
    specimens individuales completos reutilizables. Se revisaron la [galería
    oficial de billetes](https://www.bancomoc.mz/en/educational/currency/banknotes/)
    (póster compuesto), el [PDF técnico MZN 1000](https://www.bancomoc.mz/media/xbip3c25/one-thousand-1000-meticais.pdf)
    (frente anotado, no specimen limpio), el [anuncio de la app Metical](https://www.bancomoc.mz/en/media/highlights/banco-de-mocambique-releases-metical-app/)
    (confirma 1000/500/200 pero no entrega fronts individuales), el [aviso de
    emisión 2024](https://www.bancomoc.mz/media/v41le3wr/aviso-n-%C2%BA-8-gbm-2024-estabelece-a-emiss%C3%A3o-de-notas-e-moedas-do-metical-da-s%C3%A9rie-2024-e-define-as-respectivas-caracter%C3%ADsticas.pdf)
    (características, sin assets limpios) y las búsquedas de [Wikimedia Commons para
    1000](https://commons.wikimedia.org/w/api.php?action=query&generator=search&gsrsearch=Mozambique%201000%20meticais%20banknote&gsrnamespace=6&format=json),
    [500](https://commons.wikimedia.org/w/api.php?action=query&generator=search&gsrsearch=Mozambique%20500%20meticais%20banknote&gsrnamespace=6&format=json)
    y [200](https://commons.wikimedia.org/w/api.php?action=query&generator=search&gsrsearch=Mozambique%20200%20meticais%20banknote&gsrnamespace=6&format=json)
    (sin resultados licenciados pertinentes). No recortar ni usar imágenes de
    catálogos; reintentar cuando el emisor publique fronts completos.
- [ ] Myanmar
- [ ] Namibia
- [ ] Nauru
- [ ] Nepal
- [ ] Nicaragua
- [x] Noruega — NOK 1000, 500 y 200, serie VIII.
- [ ] Omán
- [ ] Papúa Nueva Guinea
- [ ] Paraguay
- [x] Polonia — PLN 500, 200 y 100, serie de gobernantes polacos.
- [x] República Centroafricana — cubierta por los tres billetes XAF de la BEAC;
  disponible por nombre en el selector y en la revisión.
- [x] República Checa — CZK 5000, 2000 y 1000.
- [ ] Ruanda
- [x] Rumania — RON 500, 200 y 100, billetes de polímero.
- [ ] Samoa
- [ ] San Cristóbal y Nieves
- [ ] San Vicente y las Granadinas
- [ ] Santa Lucía
- [ ] Santo Tomé y Príncipe
- [ ] Senegal
- [ ] Seychelles
- [ ] Sierra Leona
- [ ] Singapur
- [ ] Somalia
- [ ] Sri Lanka
- [ ] Sudán
- [ ] Sudán del Sur
- [x] Suecia — SEK 1000, 500 y 200, serie 2015–2016.
- [x] Suiza — el catálogo ya contiene CHF 1000, 200 y 100; esta entrada estaba
  desactualizada.
- [ ] Surinam
- [ ] Tanzania
- [ ] Tayikistán
- [ ] Togo
- [ ] Tonga
- [ ] Trinidad y Tobago
- [ ] Túnez
- [ ] Turkmenistán
- [ ] Tuvalu
- [ ] Uganda
- [ ] Uzbekistán
- [ ] Vanuatu
- [ ] Vietnam
- [ ] Yemen
- [ ] Yibuti
- [ ] Zambia
- [ ] Zimbabue

## Cubiertos por emisión regional compartida

- [x] Malí — usa los billetes XOF de la BCEAO; la BCEAO identifica a Mali
  como Estado miembro de la UMOA y describe la gama común de billetes FCFA en
  su [catálogo oficial](https://www.bceao.int/fr/content/billets-et-pieces).
- [x] Níger — usa los billetes XOF de la BCEAO; la BCEAO identifica a Niger
  como Estado miembro de la UMOA y describe la gama común de billetes FCFA en
  su [catálogo oficial](https://www.bceao.int/fr/content/billets-et-pieces).

## Sin emisión de billetes nacionales independientes

Estos diez países ya tienen una ficha propia en el selector. Las fichas muestran
los billetes existentes de las monedas utilizadas, conservando su emisor, sus
imágenes y sus identificadores originales. Cada ficha explica el uso de moneda
extranjera y las particularidades de sus monedas nacionales, cuando corresponde.
Las fuentes oficiales y las explicaciones en los 62 idiomas están registradas en
`godot/data/country_currency_usage.json`.

- [x] Liechtenstein — franco suizo; los billetes son emitidos por el Banco
  Nacional Suizo conforme al Tratado Monetario con Suiza.
- [x] Montenegro — el euro es su medio oficial de pago desde 2002 y la
  autoridad nacional sólo gestiona la circulación de billetes euro; no emite
  una serie nacional propia. Véase la [información oficial de la CBCG](https://www.cbcg.me/en/currency/money-in-circulation).
- [x] Ecuador — siete billetes USD; también circulan monedas fraccionarias locales.
- [x] El Salvador — siete billetes USD; el colón conserva su condición de moneda
  de curso legal. La ficha identifica los billetes mostrados como estadounidenses.
- [x] Estados Federados de Micronesia — siete billetes USD.
- [x] Islas Marshall — siete billetes USD.
- [x] Palaos — siete billetes USD.
- [x] Panamá — siete billetes USD; el balboa es su moneda nacional y circula en monedas.
- [x] Palestina — 19 billetes: ILS, JOD, USD y EUR. No tiene moneda nacional;
  la Autoridad Monetaria Palestina reconoce la circulación legal de las cuatro.
- [x] Timor-Leste — siete billetes USD; emite sus propias monedas de centavo.

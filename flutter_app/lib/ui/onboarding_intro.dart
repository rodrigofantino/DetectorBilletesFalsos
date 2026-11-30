typedef OnboardingIntro = ({String title, String description});

const onboardingIntros = <String, OnboardingIntro>{
  'en': (
    title: 'What would you look for if you weren’t sure about a banknote?',
    description:
        'We help you understand the security features of each banknote. '
        'Run an automatic AI check or follow a step-by-step manual review. '
        'Browse banknotes from over 100 countries and use the watermark and violet-light viewers.',
  ),
  'es': (
    title: '¿Qué mirarías si un billete te genera dudas?',
    description:
        'Te ayudamos a entender las medidas de seguridad de cada billete. '
        'Podés analizarlo automáticamente con IA o revisarlo paso a paso. '
        'También tenés un catálogo de billetes de más de 100 países y visores de marca de agua y luz violeta.',
  ),
  'pt': (
    title: 'O que você verificaria se desconfiasse de uma cédula?',
    description:
        'Ajudamos você a entender os elementos de segurança de cada cédula. '
        'Use a análise automática com IA ou a verificação manual guiada, consulte um catálogo de cédulas de mais de 100 países e use os visores de marca-d’água e de luz violeta.',
  ),
  'zh': (
    title: '如果你对一张纸币有疑问，会检查哪些地方？',
    description: '我们帮你了解每种纸币的防伪特征。你可以使用 AI 自动分析或按指引手动检查，查阅涵盖 100 多个国家的纸币目录，还可以使用水印查看器和紫光查看器。',
  ),
  'he': (
    title: 'מה היית בודק אם שטר כסף היה מעורר בך חשד?',
    description:
        'אנחנו עוזרים לך להבין את סימני האבטחה של כל שטר. '
        'אפשר להשתמש בניתוח אוטומטי באמצעות בינה מלאכותית או בבדיקה ידנית מודרכת, לעיין בקטלוג שטרות מיותר מ־100 מדינות ולהשתמש בכלי לצפייה בסימני מים ובכלי המציג אור סגול.',
  ),
  'id': (
    title: 'Apa yang akan Anda periksa jika meragukan keaslian selembar uang?',
    description:
        'Kami membantu Anda memahami fitur keamanan setiap uang kertas. '
        'Gunakan analisis AI otomatis atau pemeriksaan manual terpandu, lihat katalog uang kertas dari lebih dari 100 negara, dan gunakan penampil tanda air serta penampil cahaya ungu.',
  ),
  'ur': (
    title: 'اگر کسی کرنسی نوٹ پر شک ہو تو آپ کیا دیکھیں گے؟',
    description: 'ہم ہر کرنسی نوٹ کی حفاظتی خصوصیات سمجھنے میں آپ کی مدد کرتے ہیں۔ مصنوعی ذہانت سے خودکار تجزیہ کریں یا رہنمائی کے ساتھ خود جانچیں، 100 سے زیادہ ممالک کے نوٹوں کا کیٹلاگ دیکھیں، اور آبی نشان دیکھنے یا بنفشی روشنی والا ٹول استعمال کریں۔',
  ),
  'fil': (
    title: 'Ano ang titingnan mo kung nagdududa ka sa isang perang papel?',
    description:
        'Tinutulungan ka naming maunawaan ang mga katangiang panseguridad ng bawat perang papel. '
        'Puwede mong gamitin ang awtomatikong pagsusuri gamit ang AI o ang manwal na pagsusuring may gabay, tingnan ang katalogo ng perang papel mula sa mahigit 100 bansa, at gamitin ang viewer ng watermark at ang viewer na may lilang ilaw.',
  ),
  'fa': (
    title: 'اگر به یک اسکناس مشکوک شوید، چه چیزهایی را بررسی می‌کنید؟',
    description:
        'کمک می‌کنیم ویژگی‌های امنیتی هر اسکناس را بشناسید. '
        'می‌توانید از تحلیل خودکار با هوش مصنوعی یا بررسی دستیِ مرحله‌به‌مرحله استفاده کنید، فهرست اسکناس‌های بیش از 100 کشور را ببینید و از ابزارهای نمایش آب‌نشان و نور بنفش استفاده کنید.',
  ),
  'ms': (
    title: 'Apakah yang akan anda periksa jika ragu-ragu tentang sekeping wang kertas?',
    description:
        'Kami membantu anda memahami ciri keselamatan setiap wang kertas. '
        'Anda boleh menggunakan analisis AI automatik atau semakan manual berpandu, menyemak katalog wang kertas dari lebih daripada 100 negara dan menggunakan alat paparan tera air serta cahaya ungu.',
  ),
  'de': (
    title:
        'Was würdest du prüfen, wenn dir ein Geldschein verdächtig vorkommt?',
    description:
        'Wir helfen dir, die Sicherheitsmerkmale von Banknoten zu verstehen. '
        'Nutze die automatische KI-Analyse oder die geführte manuelle Prüfung, stöbere im Banknotenkatalog mit Scheinen aus mehr als 100 Ländern und verwende die Werkzeuge für Wasserzeichen und violettes Licht.',
  ),
  'ar': (
    title: 'ما الذي ستفحصه إذا ساورك الشك بشأن ورقة نقدية؟',
    description:
        'نساعدك على فهم خصائص الأمان في كل ورقة نقدية. '
        'يمكنك استخدام التحليل الآلي بالذكاء الاصطناعي أو الفحص اليدوي الموجّه، وتصفّح دليل أوراق نقدية من أكثر من 100 دولة، واستخدام عارض العلامة المائية وعارض الضوء البنفسجي.',
  ),
  'fr': (
    title: 'Que regarderais-tu si tu avais un doute sur un billet ?',
    description:
        'On t’aide à comprendre les signes de sécurité de chaque billet. '
        'Tu peux utiliser l’analyse automatique par IA ou la vérification manuelle guidée, consulter un catalogue de billets de plus de 100 pays et utiliser la visionneuse de filigranes et l’outil à lumière violette.',
  ),
  'tr': (
    title: 'Bir banknottan şüphelensen neyi kontrol ederdin?',
    description:
        'Her banknotun güvenlik özelliklerini anlamana yardımcı oluyoruz. '
        'Yapay zekâyla otomatik analiz veya adım adım yönlendirmeli elle kontrol yapabilir, 100’den fazla ülkenin banknot kataloğuna göz atabilir ve filigran ile mor ışık görüntüleyicilerini kullanabilirsin.',
  ),
  'hi': (
    title: 'अगर किसी नोट पर शक हो, तो आप क्या देखेंगे?',
    description:
        'हम हर नोट की सुरक्षा विशेषताएँ समझने में आपकी मदद करते हैं। '
        'आप एआई से अपने-आप विश्लेषण करा सकते हैं या निर्देशों के साथ खुद जाँच कर सकते हैं, 100 से ज़्यादा देशों के नोटों की सूची देख सकते हैं और वॉटरमार्क व बैंगनी रोशनी वाले व्यूअर का इस्तेमाल कर सकते हैं।',
  ),
  'bn': (
    title: 'কোনো নোট নিয়ে সন্দেহ হলে আপনি কী দেখে যাচাই করবেন?',
    description:
        'প্রতিটি নোটের নিরাপত্তা বৈশিষ্ট্য বুঝতে আমরা আপনাকে সাহায্য করি। '
        'আপনি এআই দিয়ে স্বয়ংক্রিয় বিশ্লেষণ বা নির্দেশনা মেনে নিজে যাচাই করতে পারেন, 100টির বেশি দেশের নোটের ক্যাটালগ দেখতে পারেন এবং জলছাপ ও বেগুনি আলো দেখার টুল ব্যবহার করতে পারেন।',
  ),
  'ro': (
    title: 'Ce ai verifica dacă o bancnotă ți-ar trezi suspiciuni?',
    description:
        'Te ajutăm să înțelegi elementele de siguranță ale fiecărei bancnote. '
        'Poți folosi analiza automată cu IA sau verificarea manuală ghidată, consulta un catalog cu bancnote din peste 100 de țări și folosi instrumentele pentru vizualizarea filigranului și a luminii violete.',
  ),
  'nl': (
    title: 'Waar zou je op letten als je twijfelt aan een bankbiljet?',
    description:
        'We helpen je de echtheidskenmerken van elk bankbiljet te begrijpen. '
        'Je kunt automatische AI-analyse of een stapsgewijze handmatige controle gebruiken, een catalogus met biljetten uit meer dan 100 landen bekijken en de watermerkviewer en de viewer voor violet licht gebruiken.',
  ),
  'ru': (
    title: 'Что вы проверите, если банкнота вызовет сомнения?',
    description:
        'Мы помогаем разобраться в защитных признаках каждой банкноты. '
        'Можно запустить автоматический анализ с помощью ИИ или выполнить пошаговую ручную проверку, посмотреть каталог банкнот более чем из 100 стран и воспользоваться инструментом для просмотра водяных знаков и экраном с фиолетовым светом.',
  ),
  'sw': (
    title: 'Ungeangalia nini ikiwa ungeitilia shaka noti?',
    description:
        'Tunakusaidia kuelewa alama za usalama za kila noti. '
        'Unaweza kutumia uchanganuzi wa kiotomatiki kwa AI au ukague noti mwenyewe kwa kufuata maelekezo. '
        'Unaweza pia kuangalia katalogi ya noti kutoka zaidi ya nchi 100 na kutumia zana za kuangalia alama fiche na za mwanga wa zambarau.',
  ),
  'th': (
    title: 'ถ้าคุณสงสัยธนบัตรใบหนึ่ง คุณจะตรวจดูตรงไหน?',
    description: 'เราช่วยให้คุณเข้าใจลักษณะป้องกันการปลอมแปลงของธนบัตรแต่ละแบบ คุณจะใช้การวิเคราะห์อัตโนมัติด้วย AI หรือตรวจด้วยตัวเองตามคำแนะนำก็ได้ มีแค็ตตาล็อกธนบัตรจากกว่า 100 ประเทศ พร้อมเครื่องมือดูลายน้ำและเครื่องมือแสงสีม่วง',
  ),
  'el': (
    title: 'Τι θα κοίταζες αν ένα χαρτονόμισμα σου φαινόταν ύποπτο;',
    description:
        'Σε βοηθάμε να κατανοήσεις τα χαρακτηριστικά ασφαλείας κάθε χαρτονομίσματος. '
        'Χρησιμοποίησε αυτόματη ανάλυση με τεχνητή νοημοσύνη ή καθοδηγούμενο χειροκίνητο έλεγχο, δες έναν κατάλογο με χαρτονομίσματα από περισσότερες από 100 χώρες και χρησιμοποίησε τα εργαλεία προβολής υδατογραφήματος και μοβ φωτός.',
  ),
  'hu': (
    title: 'Mit néznél meg, ha gyanúsnak tűnne egy bankjegy?',
    description:
        'Segítünk megérteni az egyes bankjegyek biztonsági elemeit. '
        'Választhatsz automatikus MI-elemzést vagy lépésről lépésre vezetett kézi ellenőrzést, böngészhetsz több mint 100 ország bankjegykatalógusában, és ellenőrizheted a vízjeleket vagy használhatod az ibolyafényes nézetet.',
  ),
  'sr': (
    title: 'Шта гледаш када ти новчаница делује сумњиво?',
    description:
        'Помажемо ти да разумеш заштитне елементе сваке новчанице. '
        'Можеш да изабереш аутоматску анализу помоћу вештачке интелигенције или ручну проверу уз упутства, прегледаш каталог новчаница из више од 100 земаља, провериш водене жигове или користиш приказ са љубичастим светлом.',
  ),
  'uk': (
    title: 'На що звернути увагу, якщо банкнота викликає сумніви?',
    description:
        'Допомагаємо розібратися в захисних елементах кожної банкноти. '
        'Можна скористатися автоматичним аналізом за допомогою ШІ або ручною перевіркою з підказками, переглянути каталог банкнот із понад 100 країн, перевірити водяні знаки чи увімкнути режим фіолетового світла.',
  ),
  'bg': (
    title: 'Какво проверяваш, ако една банкнота ти се стори съмнителна?',
    description:
        'Помагаме ти да разбереш защитните елементи на всяка банкнота. '
        'Можеш да ползваш автоматичен анализ с изкуствен интелект или ръчна проверка с напътствия, да разгледаш каталог с банкноти от над 100 държави, да провериш водните знаци или да включиш режима с виолетова светлина.',
  ),
  'it': (
    title: 'Cosa controlleresti se una banconota ti sembrasse sospetta?',
    description:
        'Ti aiutiamo a riconoscere gli elementi di sicurezza di ogni banconota. '
        'Puoi usare l’analisi automatica con l’IA o la verifica manuale guidata, consultare un catalogo di banconote di oltre 100 Paesi e controllare le filigrane o usare la modalità a luce viola.',
  ),
  'pl': (
    title: 'Co sprawdzisz, gdy banknot wzbudzi twoje wątpliwości?',
    description:
        'Pomożemy ci zrozumieć zabezpieczenia każdego banknotu. '
        'Możesz skorzystać z automatycznej analizy z użyciem AI lub ręcznej weryfikacji z instrukcjami, przejrzeć katalog banknotów z ponad 100 krajów, sprawdzić znaki wodne albo włączyć tryb fioletowego światła.',
  ),
  'vi': (
    title: 'Nếu thấy một tờ tiền đáng ngờ, bạn sẽ kiểm tra điều gì?',
    description:
        'Chúng tôi giúp bạn hiểu các đặc điểm bảo an của từng tờ tiền. '
        'Bạn có thể dùng AI để phân tích tự động hoặc tự kiểm tra theo hướng dẫn, tra cứu danh mục tiền giấy của hơn 100 quốc gia, kiểm tra hình chìm hoặc dùng chế độ ánh sáng tím.',
  ),
  'hr': (
    title: 'Što biste provjerili kad bi vam novčanica izgledala sumnjivo?',
    description:
        'Pomažemo vam razumjeti zaštitne elemente svake novčanice. '
        'Možete odabrati automatsku analizu uz umjetnu inteligenciju ili vođenu ručnu provjeru, pregledati katalog novčanica iz više od 100 zemalja, provjeriti vodene žigove ili uključiti prikaz s ljubičastim svjetlom.',
  ),
  'si': (
    title: 'මුදල් නෝට්ටුවක් ගැන සැකයක් ඇති වුණොත් ඔබ මොනවාද පරීක්ෂා කරන්නේ?',
    description:
        'එක් එක් මුදල් නෝට්ටුවේ ආරක්ෂක ලක්ෂණ තේරුම් ගැනීමට අපි ඔබට උදව් කරනවා. '
        'AI මඟින් ස්වයංක්‍රීයව විශ්ලේෂණය කරන්න හෝ උපදෙස් අනුව ඔබම පරීක්ෂා කරන්න පුළුවන්. '
        'රටවල් 100කට වැඩි ගණනක නෝට්ටු ඇතුළත් නාමාවලිය බලන්න, ජල සලකුණු පරීක්ෂා කරන්න හෝ දම් ආලෝක ප්‍රකාරය භාවිතා කරන්න.',
  ),
  'my': (
    title: 'ငွေစက္ကူတစ်ရွက်ကို သံသယဖြစ်ရင် ဘာကို စစ်ဆေးမလဲ။',
    description: 'ငွေစက္ကူတစ်မျိုးစီရဲ့ လုံခြုံရေးအင်္ဂါရပ်တွေကို နားလည်ဖို့ ကူညီပေးပါတယ်။ AI နဲ့ အလိုအလျောက် ခွဲခြမ်းစိတ်ဖြာနိုင်သလို လမ်းညွှန်ချက်အတိုင်း ကိုယ်တိုင်လည်း စစ်ဆေးနိုင်ပါတယ်။ နိုင်ငံပေါင်း 100 ကျော်ရဲ့ ငွေစက္ကူစာရင်းကို ကြည့်ရှုနိုင်ပြီး ရေစာတွေကို စစ်ဆေးတာ ဒါမှမဟုတ် ခရမ်းရောင်အလင်းမုဒ်ကို သုံးတာလည်း လုပ်နိုင်ပါတယ်။',
  ),
  'sv': (
    title: 'Vad skulle du titta efter om en sedel verkade misstänkt?',
    description:
        'Vi hjälper dig att förstå säkerhetsdetaljerna på varje sedel. '
        'Du kan använda automatisk AI-analys eller kontrollera sedeln själv med stegvis vägledning, bläddra i en katalog med sedlar från över 100 länder, granska vattenmärken eller använda läget med violett ljus.',
  ),
  'ps': (
    title: 'که پر یوه بانکنوټ شک درته پیدا شي، څه به پکې وګورې؟',
    description:
        'موږ درسره مرسته کوو چې د هر بانکنوټ امنیتي ځانګړنې وپېژنې. '
        'د مصنوعي ځیرکتیا له لارې اتومات شننه یا د لارښوونو په مرسته لاسي کتنه کارولای شې. '
        'له 100 څخه د زیاتو هېوادونو د بانکنوټونو کتلاګ کتلی شې، د اوبو نښې کتلای شې یا د بنفشې رڼا حالت کارولای شې.',
  ),
  'cs': (
    title: 'Co byste zkontrolovali, kdyby vám bankovka připadala podezřelá?',
    description:
        'Pomůžeme vám porozumět ochranným prvkům každé bankovky. '
        'Můžete použít automatickou analýzu pomocí AI nebo ruční kontrolu podle pokynů, prohlížet katalog bankovek z více než 100 zemí, zkontrolovat vodoznaky nebo zapnout režim s fialovým světlem.',
  ),
  'ko': (
    title: '지폐가 의심스러울 때 무엇을 확인하시겠어요?',
    description:
        '지폐마다 적용된 위조 방지 요소를 이해할 수 있도록 도와드려요. '
        'AI 자동 분석을 이용하거나 안내에 따라 직접 확인할 수 있어요. '
        '100개가 넘는 나라의 지폐를 카탈로그에서 찾아보고, 워터마크를 확인하거나 보라색 조명 모드를 사용할 수 있어요.',
  ),
  'no': (
    title: 'Hva ville du sett etter hvis en seddel virket mistenkelig?',
    description:
        'Vi hjelper deg å forstå sikkerhetsdetaljene på hver seddel. '
        'Du kan bruke automatisk KI-analyse eller sjekke seddelen selv med trinnvis veiledning, bla i en katalog med sedler fra over 100 land, sjekke vannmerker eller bruke modusen med fiolett lys.',
  ),
  'uz': (
    title: 'Banknot sizda shubha uyg‘otsa, nimalarni tekshirgan bo‘lardingiz?',
    description:
        'Har bir banknotning himoya belgilarini tushunishingizga yordam beramiz. '
        'Sun’iy intellekt yordamida avtomatik tahlildan foydalanishingiz yoki ko‘rsatmalarga amal qilib banknotni o‘zingiz tekshirishingiz mumkin. '
        '100 dan ortiq mamlakat banknotlari katalogini ko‘ring, suv belgilarini tekshiring yoki binafsha yorug‘lik rejimidan foydalaning.',
  ),
  'sq': (
    title:
        'Çfarë do të kontrollonit nëse një kartëmonedhë ju dukej e dyshimtë?',
    description:
        'Ju ndihmojmë të kuptoni elementet e sigurisë të çdo kartëmonedhe. '
        'Mund të përdorni analizën automatike me inteligjencë artificiale ose kontrollin manual me udhëzime, të shfletoni katalogun e kartëmonedhave nga mbi 100 vende, të kontrolloni filigranët ose të përdorni modalitetin me dritë vjollcë.',
  ),
  'bs': (
    title: 'Šta biste provjerili kad bi vam novčanica izgledala sumnjivo?',
    description:
        'Pomažemo vam da razumijete zaštitne elemente svake novčanice. '
        'Možete odabrati automatsku analizu uz umjetnu inteligenciju ili ručnu provjeru uz upute, pregledati katalog novčanica iz više od 100 zemalja, provjeriti vodene žigove ili uključiti prikaz s ljubičastim svjetlom.',
  ),
  'be': (
    title: 'На што звярнуць увагу, калі банкнота выклікае сумнеў?',
    description:
        'Дапамагаем разабрацца ў ахоўных элементах кожнай банкноты. '
        'Можна скарыстацца аўтаматычным аналізам з дапамогай штучнага інтэлекту або ручной праверкай з падказкамі, прагледзець каталог банкнот з больш як 100 краін, праверыць вадзяныя знакі ці ўключыць рэжым фіялетавага святла.',
  ),
  'fi': (
    title: 'Mitä tarkistaisit, jos seteli vaikuttaisi epäilyttävältä?',
    description:
        'Autamme sinua ymmärtämään kunkin setelin turvatekijät. '
        'Voit käyttää automaattista tekoälyanalyysiä tai tarkistaa setelin itse ohjeiden avulla, selata yli 100 maan seteliluetteloa, tarkistaa vesileimat tai käyttää violettivalotilaa.',
  ),
  'ht': (
    title: 'Si w gen dout sou yon biyè lajan, ki sa w ta tcheke?',
    description:
        'Nou ede w konprann eleman sekirite chak biyè. '
        'Ou ka sèvi ak analiz otomatik ak entèlijans atifisyèl oswa suiv yon gid pou verifye biyè a ou menm. '
        'Ou ka gade katalòg biyè ki soti nan plis pase 100 peyi, tcheke filigràn yo oswa sèvi ak zouti pou gade biyè anba limyè vyolèt la.',
  ),
  'ja': (
    title: '紙幣に違和感があったら、どこを確認しますか？',
    description: '紙幣ごとの偽造防止の特徴がわかります。AIで自動分析するか、ガイドに沿って自分で確認できます。100か国を超える世界の紙幣をカタログで調べたり、透かしを確認したり、紫色の光で見るためのツールを使ったりすることもできます。',
  ),
  'km': (
    title: 'បើអ្នកសង្ស័យលើក្រដាសប្រាក់មួយសន្លឹក តើអ្នកនឹងពិនិត្យមើលអ្វី?',
    description: 'យើងជួយអ្នកឱ្យយល់ពីលក្ខណៈសុវត្ថិភាពរបស់ក្រដាសប្រាក់នីមួយៗ។ អ្នកអាចប្រើការវិភាគដោយស្វ័យប្រវត្តិជាមួយ AI ឬពិនិត្យដោយខ្លួនឯងតាមការណែនាំ។ អ្នកក៏អាចមើលកាតាឡុកក្រដាសប្រាក់ពីជាង 100 ប្រទេស ពិនិត្យសញ្ញាសម្គាល់ទឹក ឬប្រើឧបករណ៍មើលក្រោមពន្លឺពណ៌ស្វាយ។',
  ),
  'lt': (
    title: 'Ką patikrintumėte, jei banknotas sukeltų įtarimų?',
    description:
        'Padedame suprasti kiekvieno banknoto apsaugos požymius. '
        'Galite naudoti automatinę DI analizę arba patys patikrinti banknotą pagal instrukcijas. '
        'Taip pat galite peržiūrėti daugiau nei 100 šalių banknotų katalogą, patikrinti vandens ženklus arba pasinaudoti peržiūros violetinėje šviesoje įrankiu.',
  ),
  'lv': (
    title: 'Ko jūs pārbaudītu, ja banknote šķistu aizdomīga?',
    description:
        'Mēs palīdzam izprast katras banknotes drošības pazīmes. '
        'Varat izmantot automātisku mākslīgā intelekta analīzi vai pārbaudīt banknoti paši, sekojot norādēm. '
        'Varat arī pārlūkot vairāk nekā 100 valstu banknošu katalogu, pārbaudīt ūdenszīmes vai izmantot apskates rīku ar violetu gaismu.',
  ),
  'sk': (
    title: 'Čo by ste skontrolovali, keby sa vám bankovka zdala podozrivá?',
    description:
        'Pomôžeme vám porozumieť ochranným prvkom každej bankovky. '
        'Môžete využiť automatickú analýzu pomocou umelej inteligencie alebo si bankovku skontrolovať podľa návodu. '
        'Môžete tiež nahliadnuť do katalógu bankoviek z viac ako 100 krajín, skontrolovať vodoznaky alebo použiť nástroj na prezeranie vo fialovom svetle.',
  ),
  'ta': (
    title: 'ஒரு பணத்தாள் மீது சந்தேகம் வந்தால் எதைப் பார்ப்பீர்கள்?',
    description:
        'ஒவ்வொரு பணத்தாளின் பாதுகாப்பு அம்சங்களையும் புரிந்துகொள்ள உதவுகிறோம். '
        'செயற்கை நுண்ணறிவின் தானியங்கிப் பகுப்பாய்வைப் பயன்படுத்தலாம் அல்லது வழிகாட்டுதலுடன் நீங்களே சரிபார்க்கலாம். '
        '100க்கும் மேற்பட்ட நாடுகளின் பணத்தாள்கள் அடங்கிய பட்டியலைப் பார்க்கலாம், நீர்க்குறிகளைச் சரிபார்க்கலாம் அல்லது ஊதா ஒளியில் பார்க்கும் கருவியைப் பயன்படுத்தலாம்.',
  ),
  'te': (
    title: 'ఏదైనా కరెన్సీ నోటుపై సందేహం కలిగితే మీరు దేన్ని పరిశీలిస్తారు?',
    description:
        'ప్రతి నోటులోని భద్రతా లక్షణాలను అర్థం చేసుకోవడంలో మేము మీకు సహాయపడతాం. '
        'మీరు ఏఐతో స్వయంచాలక విశ్లేషణ చేయించవచ్చు లేదా సూచనల ప్రకారం మీరే పరిశీలించవచ్చు. '
        '100 కంటే ఎక్కువ దేశాల నోట్ల కేటలాగ్‌ను చూడవచ్చు, వాటర్‌మార్క్‌లను పరిశీలించవచ్చు లేదా ఊదా కాంతిలో చూసే సాధనాన్ని ఉపయోగించవచ్చు.',
  ),
  'mr': (
    title: 'एखाद्या नोटेबद्दल शंका आली, तर तुम्ही काय तपासाल?',
    description:
        'प्रत्येक नोटेची सुरक्षा वैशिष्ट्ये समजून घेण्यात आम्ही तुम्हाला मदत करतो. '
        'तुम्ही एआयच्या मदतीने स्वयंचलित विश्लेषण करू शकता किंवा सूचनांनुसार स्वतः तपासणी करू शकता. '
        '100 हून अधिक देशांच्या नोटांची सूची पाहू शकता, जलचिन्हे तपासू शकता किंवा जांभळ्या प्रकाशात पाहण्यासाठीचे साधन वापरू शकता.',
  ),
  'pa': (
    title: 'ਜੇ ਕਿਸੇ ਨੋਟ ’ਤੇ ਸ਼ੱਕ ਹੋਵੇ, ਤਾਂ ਤੁਸੀਂ ਕੀ ਜਾਂਚੋਗੇ?',
    description:
        'ਅਸੀਂ ਹਰ ਨੋਟ ਦੀਆਂ ਸੁਰੱਖਿਆ ਵਿਸ਼ੇਸ਼ਤਾਵਾਂ ਸਮਝਣ ਵਿੱਚ ਤੁਹਾਡੀ ਮਦਦ ਕਰਦੇ ਹਾਂ। '
        'ਤੁਸੀਂ ਏਆਈ ਨਾਲ ਸਵੈਚਾਲਿਤ ਵਿਸ਼ਲੇਸ਼ਣ ਕਰਵਾ ਸਕਦੇ ਹੋ ਜਾਂ ਹਦਾਇਤਾਂ ਦੀ ਮਦਦ ਨਾਲ ਖ਼ੁਦ ਜਾਂਚ ਕਰ ਸਕਦੇ ਹੋ। '
        'ਤੁਸੀਂ 100 ਤੋਂ ਵੱਧ ਦੇਸ਼ਾਂ ਦੇ ਨੋਟਾਂ ਦੀ ਸੂਚੀ ਵੇਖ ਸਕਦੇ ਹੋ, ਵਾਟਰਮਾਰਕ ਜਾਂਚ ਸਕਦੇ ਹੋ ਜਾਂ ਬੈਂਗਣੀ ਰੌਸ਼ਨੀ ਵਿੱਚ ਵੇਖਣ ਵਾਲਾ ਸਾਧਨ ਵਰਤ ਸਕਦੇ ਹੋ।',
  ),
  'gu': (
    title: 'જો કોઈ ચલણી નોટ વિશે શંકા થાય, તો તમે શું તપાસશો?',
    description:
        'અમે તમને દરેક નોટની સુરક્ષા વિશેષતાઓ સમજવામાં મદદ કરીએ છીએ. '
        'તમે એઆઈથી સ્વચાલિત વિશ્લેષણ કરાવી શકો છો અથવા માર્ગદર્શન પ્રમાણે જાતે તપાસ કરી શકો છો. '
        'તમે 100થી વધુ દેશોની નોટોની સૂચિ જોઈ શકો છો, વૉટરમાર્ક તપાસી શકો છો અથવા જાંબલી પ્રકાશમાં જોવા માટેના સાધનનો ઉપયોગ કરી શકો છો.',
  ),
  'kn': (
    title: 'ಯಾವುದಾದರೂ ನೋಟಿನ ಬಗ್ಗೆ ಅನುಮಾನ ಬಂದರೆ ನೀವು ಏನನ್ನು ಪರಿಶೀಲಿಸುತ್ತೀರಿ?',
    description:
        'ಪ್ರತಿ ನೋಟಿನ ಭದ್ರತಾ ವೈಶಿಷ್ಟ್ಯಗಳನ್ನು ಅರ್ಥಮಾಡಿಕೊಳ್ಳಲು ನಾವು ನಿಮಗೆ ಸಹಾಯ ಮಾಡುತ್ತೇವೆ. '
        'ನೀವು ಎಐ ಮೂಲಕ ಸ್ವಯಂಚಾಲಿತ ವಿಶ್ಲೇಷಣೆ ಮಾಡಿಸಬಹುದು ಅಥವಾ ಮಾರ್ಗದರ್ಶನ ಅನುಸರಿಸಿ ನೀವೇ ಪರಿಶೀಲಿಸಬಹುದು. '
        '100ಕ್ಕೂ ಹೆಚ್ಚು ದೇಶಗಳ ನೋಟುಗಳ ಪಟ್ಟಿಯನ್ನು ನೋಡಬಹುದು, ಜಲಗುರುತುಗಳನ್ನು ಪರಿಶೀಲಿಸಬಹುದು ಅಥವಾ ನೇರಳೆ ಬೆಳಕಿನಲ್ಲಿ ನೋಡುವ ಸಾಧನವನ್ನು ಬಳಸಬಹುದು.',
  ),
  'ml': (
    title: 'ഒരു കറൻസി നോട്ടിനെക്കുറിച്ച് സംശയം തോന്നിയാൽ നിങ്ങൾ എന്താണ് പരിശോധിക്കുക?',
    description:
        'ഓരോ നോട്ടിന്റെയും സുരക്ഷാ സവിശേഷതകൾ മനസ്സിലാക്കാൻ ഞങ്ങൾ സഹായിക്കും. '
        'എഐ ഉപയോഗിച്ച് സ്വയമേവ വിശകലനം ചെയ്യാം, അല്ലെങ്കിൽ നിർദേശങ്ങൾ പിന്തുടർന്ന് സ്വയം പരിശോധിക്കാം. '
        '100-ലധികം രാജ്യങ്ങളിലെ നോട്ടുകളുടെ കാറ്റലോഗ് നോക്കുകയോ വാട്ടർമാർക്കുകൾ പരിശോധിക്കുകയോ വയലറ്റ് വെളിച്ചത്തിൽ കാണാനുള്ള ഉപകരണം ഉപയോഗിക്കുകയോ ചെയ്യാം.',
  ),
  'ne': (
    title: 'कुनै नोटमा शङ्का लाग्यो भने तपाईं के जाँच्नुहुन्छ?',
    description:
        'हामी तपाईंलाई हरेक नोटका सुरक्षा विशेषताहरू बुझ्न मद्दत गर्छौँ। '
        'तपाईं एआईबाट स्वचालित विश्लेषण गराउन वा निर्देशनअनुसार आफैँ जाँच्न सक्नुहुन्छ। '
        '100 भन्दा बढी देशका नोटहरूको सूची हेर्न, पानीछाप जाँच्न वा बैजनी प्रकाशमा हेर्ने उपकरण प्रयोग गर्न सक्नुहुन्छ।',
  ),
  'az': (
    title: 'Bir əsginas sizdə şübhə doğursa, nəyi yoxlayardınız?',
    description:
        'Hər bir əsginasın mühafizə əlamətlərini anlamağınıza kömək edirik. '
        'Süni intellektlə avtomatik təhlildən istifadə edə və ya təlimata uyğun olaraq əsginası özünüz yoxlaya bilərsiniz. '
        'Həmçinin 100-dən çox ölkənin əsginas kataloquna baxa, su nişanlarını yoxlaya və ya bənövşəyi işıqda baxış alətindən istifadə edə bilərsiniz.',
  ),
  'kk': (
    title: 'Күмән тудырған банкноттың қай жерін тексерер едіңіз?',
    description:
        'Әр банкноттың қорғаныш белгілерін түсінуге көмектесеміз. '
        'Жасанды интеллект арқылы автоматты талдау жасата аласыз немесе нұсқаулық бойынша өзіңіз тексере аласыз. '
        'Сондай-ақ 100-ден астам елдің банкноттар каталогын қарай аласыз, сутаңбаларын тексере аласыз немесе күлгін жарықта қарау құралын пайдалана аласыз.',
  ),
  'da': (
    title: 'Hvad ville du se efter, hvis du var i tvivl om en pengeseddel?',
    description:
        'Vi hjælper dig med at forstå de enkelte pengesedlers sikkerhedselementer. '
        'Du kan bruge automatisk AI-analyse eller følge en guide til manuel kontrol. '
        'Du kan også slå op i et katalog over pengesedler fra mere end 100 lande, tjekke vandmærker eller bruge værktøjet til at se sedlen i violet lys.',
  ),
  'sl': (
    title: 'Kaj bi preverili, če bi se vam bankovec zdel sumljiv?',
    description:
        'Pomagamo vam razumeti zaščitne elemente vsakega bankovca. '
        'Uporabite lahko samodejno analizo z umetno inteligenco ali bankovec ročno preverite po navodilih. '
        'Ogledate si lahko tudi katalog bankovcev iz več kot 100 držav, preverite vodne znake ali uporabite orodje za ogled v vijolični svetlobi.',
  ),
  'mn': (
    title: 'Мөнгөн дэвсгэрт эргэлзээ төрүүлбэл та юуг нь шалгах вэ?',
    description:
        'Бид мөнгөн дэвсгэрт бүрийн хамгаалалтын шинж тэмдгийг ойлгоход тань тусална. '
        'Та хиймэл оюунаар автоматаар шинжлүүлэх эсвэл зааврын дагуу өөрөө шалгаж болно. '
        'Мөн 100 гаруй улсын мөнгөн дэвсгэртийн каталогийг үзэж, усан хээг шалгах эсвэл нил ягаан гэрлээр харах хэрэгслийг ашиглаж болно.',
  ),
  'zh_hant': (
    title: '如果你對一張鈔票有疑問，會檢查哪些地方？',
    description: '我們幫你了解每張鈔票的防偽特徵。你可以使用 AI 自動分析，或跟著指引手動檢查，也能查閱收錄超過 100 個國家鈔票的目錄、檢查浮水印，或使用紫光檢視工具。',
  ),
};

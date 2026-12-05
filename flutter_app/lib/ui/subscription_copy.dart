typedef SubscriptionCopy = ({String terms, String subscribe});

const subscriptionCopy = <String, SubscriptionCopy>{
  'en': (
    terms: 'AI checks and ad-free access apply only during the paid period. The subscription renews automatically unless canceled.',
    subscribe: 'Subscribe',
  ),
  'es': (
    terms: 'Los chequeos con IA y el acceso sin anuncios están incluidos solo durante el período pago. La suscripción se renueva automáticamente salvo cancelación.',
    subscribe: 'Suscribirme',
  ),
  'pt': (
    terms: 'As verificações com IA e o acesso sem anúncios valem somente durante o período pago. A assinatura é renovada automaticamente, salvo cancelamento.',
    subscribe: 'Assinar',
  ),
  'zh': (terms: 'AI 检查和无广告访问仅在付费期间有效。除非取消，否则订阅将自动续订。', subscribe: '订阅'),
  'zh_hant': (terms: 'AI 檢查與無廣告使用權僅在付費期間有效。除非取消，否則訂閱將自動續訂。', subscribe: '訂閱'),
  'he': (
    terms: 'בדיקות AI וגישה ללא פרסומות כלולות רק בתקופה ששולמה. המינוי מתחדש אוטומטית אם לא מבטלים אותו.',
    subscribe: 'להירשם למינוי',
  ),
  'id': (
    terms: 'Pemeriksaan AI dan akses bebas iklan hanya berlaku selama masa berbayar. Langganan diperpanjang otomatis kecuali dibatalkan.',
    subscribe: 'Berlangganan',
  ),
  'ur': (
    terms: 'اے آئی سے جانچ اور اشتہارات کے بغیر رسائی صرف ادا شدہ مدت میں شامل ہیں۔ منسوخ نہ کرنے پر سبسکرپشن خودکار طور پر تجدید ہوتی ہے۔',
    subscribe: 'سبسکرائب کریں',
  ),
  'fil': (
    terms: 'Kasama lang ang AI na pagsusuri at paggamit na walang ad sa panahong binayaran. Awtomatikong nagre-renew ang subscription kung hindi kakanselahin.',
    subscribe: 'Mag-subscribe',
  ),
  'fa': (
    terms: 'بررسی با هوش مصنوعی و دسترسی بدون تبلیغ فقط در دورهٔ پرداخت‌شده فعال است. اشتراک به‌طور خودکار تمدید می‌شود مگر اینکه آن را لغو کنید.',
    subscribe: 'خرید اشتراک',
  ),
  'ms': (
    terms: 'Semakan AI dan akses tanpa iklan hanya tersedia sepanjang tempoh berbayar. Langganan diperbaharui secara automatik melainkan dibatalkan.',
    subscribe: 'Langgan',
  ),
  'de': (
    terms: 'KI-Prüfungen und werbefreier Zugriff gelten nur im bezahlten Zeitraum. Das Abo verlängert sich automatisch, wenn es nicht gekündigt wird.',
    subscribe: 'Abonnieren',
  ),
  'ar': (
    terms: 'تتوفر عمليات الفحص بالذكاء الاصطناعي وإمكانية الاستخدام بدون إعلانات خلال الفترة المدفوعة فقط. يتجدد الاشتراك تلقائيًا ما لم تلغه.',
    subscribe: 'اشترك',
  ),
  'fr': (
    terms: 'Les vérifications par IA et l’accès sans publicité sont inclus uniquement pendant la période payée. L’abonnement se renouvelle automatiquement sauf résiliation.',
    subscribe: 'S’abonner',
  ),
  'tr': (
    terms: 'Yapay zekâ kontrolleri ve reklamsız erişim yalnızca ücretli dönem boyunca geçerlidir. Abonelik iptal edilmezse otomatik olarak yenilenir.',
    subscribe: 'Abone ol',
  ),
  'hi': (
    terms: 'एआई जाँच और विज्ञापन-मुक्त ऐक्सेस केवल भुगतान की गई अवधि में शामिल हैं। रद्द न करने पर सदस्यता अपने-आप नवीनीकृत होती है।',
    subscribe: 'सदस्यता लें',
  ),
  'bn': (
    terms: 'এআই যাচাই এবং বিজ্ঞাপনমুক্ত ব্যবহার শুধু মূল্য পরিশোধ করা মেয়াদে অন্তর্ভুক্ত। বাতিল না করলে সাবস্ক্রিপশন স্বয়ংক্রিয়ভাবে নবায়ন হবে।',
    subscribe: 'সাবস্ক্রাইব করুন',
  ),
  'ro': (
    terms: 'Verificările cu IA și accesul fără reclame sunt incluse doar în perioada plătită. Abonamentul se reînnoiește automat dacă nu este anulat.',
    subscribe: 'Abonează-te',
  ),
  'nl': (
    terms: 'AI-controles en toegang zonder advertenties gelden alleen tijdens de betaalde periode. Het abonnement wordt automatisch verlengd, tenzij je het opzegt.',
    subscribe: 'Abonneren',
  ),
  'ru': (
    terms: 'Проверки с ИИ и доступ без рекламы действуют только в оплаченный период. Подписка продлевается автоматически, если её не отменить.',
    subscribe: 'Подписаться',
  ),
  'sw': (
    terms: 'Ukaguzi wa AI na ufikiaji bila matangazo unapatikana tu katika kipindi kilicholipiwa. Usajili unasasishwa kiotomatiki usipoughairi.',
    subscribe: 'Jisajili',
  ),
  'th': (
    terms: 'การตรวจสอบด้วย AI และการใช้งานแบบไม่มีโฆษณามีให้เฉพาะในช่วงที่ชำระเงินแล้ว การสมัครจะต่ออายุโดยอัตโนมัติหากไม่ได้ยกเลิก',
    subscribe: 'สมัครสมาชิก',
  ),
  'el': (
    terms: 'Οι έλεγχοι με ΤΝ και η πρόσβαση χωρίς διαφημίσεις ισχύουν μόνο για την πληρωμένη περίοδο. Η συνδρομή ανανεώνεται αυτόματα αν δεν ακυρωθεί.',
    subscribe: 'Εγγραφή',
  ),
  'hu': (
    terms: 'Az MI-ellenőrzések és a reklámmentes hozzáférés csak a kifizetett időszakra érvényesek. Az előfizetés automatikusan megújul, ha nem mondod le.',
    subscribe: 'Előfizetés',
  ),
  'sr': (
    terms: 'Провере помоћу ВИ и приступ без огласа важе само током плаћеног периода. Претплата се аутоматски обнавља ако је не откажеш.',
    subscribe: 'Претплати се',
  ),
  'uk': (
    terms: 'Перевірки зі ШІ та доступ без реклами діють лише протягом оплаченого періоду. Підписка поновлюється автоматично, якщо її не скасувати.',
    subscribe: 'Підписатися',
  ),
  'bg': (
    terms: 'Проверките с ИИ и достъпът без реклами са включени само през платения период. Абонаментът се подновява автоматично, ако не бъде отменен.',
    subscribe: 'Абонирай се',
  ),
  'it': (
    terms: 'Le verifiche con IA e l’accesso senza pubblicità sono inclusi solo durante il periodo pagato. L’abbonamento si rinnova automaticamente salvo disdetta.',
    subscribe: 'Abbonati',
  ),
  'pl': (
    terms: 'Sprawdzanie z użyciem AI i dostęp bez reklam są dostępne tylko w opłaconym okresie. Subskrypcja odnawia się automatycznie, jeśli jej nie anulujesz.',
    subscribe: 'Subskrybuj',
  ),
  'vi': (
    terms: 'Tính năng kiểm tra bằng AI và quyền truy cập không quảng cáo chỉ áp dụng trong thời gian đã thanh toán. Gói đăng ký sẽ tự động gia hạn nếu không bị hủy.',
    subscribe: 'Đăng ký',
  ),
  'hr': (
    terms: 'Provjere s pomoću umjetne inteligencije i pristup bez oglasa vrijede samo tijekom plaćenog razdoblja. Pretplata se automatski obnavlja ako je ne otkažeš.',
    subscribe: 'Pretplati se',
  ),
  'si': (
    terms: 'AI පරීක්ෂා කිරීම් සහ දැන්වීම් රහිත ප්‍රවේශය ගෙවූ කාලය තුළ පමණක් ලබා ගත හැකිය. අවලංගු නොකළහොත් දායකත්වය ස්වයංක්‍රීයව අලුත් වේ.',
    subscribe: 'දායක වන්න',
  ),
  'my': (
    terms: 'AI ဖြင့် စစ်ဆေးခြင်းနှင့် ကြော်ငြာမပါဘဲ အသုံးပြုခြင်းကို ငွေပေးချေထားသော ကာလအတွင်းသာ ရရှိပါမည်။ မပယ်ဖျက်ပါက စာရင်းသွင်းမှုသည် အလိုအလျောက် သက်တမ်းတိုးပါမည်။',
    subscribe: 'စာရင်းသွင်းမည်',
  ),
  'sv': (
    terms: 'AI-kontroller och reklamfri åtkomst ingår endast under den betalda perioden. Prenumerationen förnyas automatiskt om den inte sägs upp.',
    subscribe: 'Prenumerera',
  ),
  'ps': (
    terms: 'د مصنوعي ځیرکتیا کتنې او له اعلانونو پرته لاسرسی یوازې د تادیې شوې مودې لپاره دي. که ګډون لغوه نه کړئ، په اتومات ډول نوي کېږي.',
    subscribe: 'ګډون وکړئ',
  ),
  'cs': (
    terms: 'Kontroly pomocí AI a přístup bez reklam platí jen po zaplacenou dobu. Předplatné se obnovuje automaticky, pokud ho nezrušíš.',
    subscribe: 'Předplatit',
  ),
  'ko': (
    terms: 'AI 검사와 광고 없는 이용은 결제한 기간에만 제공됩니다. 취소하지 않으면 구독이 자동으로 갱신됩니다.',
    subscribe: '구독하기',
  ),
  'no': (
    terms: 'KI-kontroller og reklamefri tilgang gjelder bare i den betalte perioden. Abonnementet fornyes automatisk hvis du ikke sier det opp.',
    subscribe: 'Abonner',
  ),
  'uz': (
    terms: 'Sun’iy intellekt yordamida tekshiruv va reklamasiz foydalanish faqat to‘langan davrda amal qiladi. Obuna bekor qilinmasa, avtomatik yangilanadi.',
    subscribe: 'Obuna bo‘lish',
  ),
  'sq': (
    terms: 'Kontrollet me IA dhe qasja pa reklama përfshihen vetëm gjatë periudhës së paguar. Abonimi rinovohet automatikisht nëse nuk anulohet.',
    subscribe: 'Abonohu',
  ),
  'bs': (
    terms: 'Provjere pomoću umjetne inteligencije i pristup bez oglasa vrijede samo tokom plaćenog perioda. Pretplata se automatski obnavlja ako je ne otkažeš.',
    subscribe: 'Pretplati se',
  ),
  'be': (
    terms: 'Праверкі з дапамогай ШІ і доступ без рэкламы дзейнічаюць толькі ў аплачаны перыяд. Падпіска падаўжаецца аўтаматычна, калі яе не скасаваць.',
    subscribe: 'Падпісацца',
  ),
  'fi': (
    terms: 'Tekoälytarkistukset ja mainokseton käyttö sisältyvät vain maksettuun jaksoon. Tilaus uusiutuu automaattisesti, jos sitä ei peruuteta.',
    subscribe: 'Tilaa',
  ),
  'ht': (
    terms: 'Verifikasyon ak IA epi aksè san piblisite disponib sèlman pandan peryòd ou peye a. Abònman an renouvle otomatikman sof si ou anile li.',
    subscribe: 'Abòne',
  ),
  'ja': (
    terms: 'AI チェックと広告なしでの利用は、お支払い済みの期間中のみ有効です。解約しない限り、サブスクリプションは自動更新されます。',
    subscribe: '登録する',
  ),
  'km': (
    terms: 'ការត្រួតពិនិត្យដោយ AI និងការប្រើប្រាស់ដោយគ្មានការផ្សាយពាណិជ្ជកម្ម មានតែក្នុងរយៈពេលដែលបានបង់ប្រាក់។ ការជាវនឹងបន្តដោយស្វ័យប្រវត្តិ លុះត្រាតែអ្នកបោះបង់។',
    subscribe: 'ជាវ',
  ),
  'lt': (
    terms: 'DI patikros ir prieiga be reklamų galioja tik apmokėtu laikotarpiu. Prenumerata atnaujinama automatiškai, jei jos neatšauksi.',
    subscribe: 'Prenumeruoti',
  ),
  'lv': (
    terms: 'MI pārbaudes un piekļuve bez reklāmām ir pieejamas tikai apmaksātajā periodā. Abonements tiek automātiski atjaunots, ja to neatceļ.',
    subscribe: 'Abonēt',
  ),
  'sk': (
    terms: 'Kontroly pomocou AI a prístup bez reklám platia iba počas zaplateného obdobia. Predplatné sa automaticky obnovuje, ak ho nezrušíš.',
    subscribe: 'Predplatiť',
  ),
  'ta': (
    terms: 'AI சரிபார்ப்பும் விளம்பரமற்ற அணுகலும் கட்டணம் செலுத்திய காலத்திற்கு மட்டுமே கிடைக்கும். ரத்து செய்யாவிட்டால் சந்தா தானாகப் புதுப்பிக்கப்படும்.',
    subscribe: 'சந்தா செலுத்து',
  ),
  'te': (
    terms: 'AI తనిఖీలు, ప్రకటనలు లేని యాక్సెస్ చెల్లించిన వ్యవధిలో మాత్రమే అందుబాటులో ఉంటాయి. రద్దు చేయకపోతే సబ్‌స్క్రిప్షన్ స్వయంచాలకంగా పునరుద్ధరించబడుతుంది.',
    subscribe: 'సబ్‌స్క్రైబ్ చేయండి',
  ),
  'mr': (
    terms: 'AI तपासणी आणि जाहिरातींशिवाय वापर फक्त पैसे भरलेल्या कालावधीत उपलब्ध असतो. रद्द न केल्यास सदस्यत्व आपोआप नूतनीकरण होते.',
    subscribe: 'सदस्यत्व घ्या',
  ),
  'pa': (
    terms: 'AI ਜਾਂਚ ਅਤੇ ਇਸ਼ਤਿਹਾਰਾਂ ਤੋਂ ਬਿਨਾਂ ਪਹੁੰਚ ਸਿਰਫ਼ ਭੁਗਤਾਨ ਕੀਤੀ ਮਿਆਦ ਦੌਰਾਨ ਮਿਲਦੀ ਹੈ। ਰੱਦ ਨਾ ਕਰਨ ’ਤੇ ਗਾਹਕੀ ਆਪਣੇ ਆਪ ਨਵੀਂ ਹੋ ਜਾਂਦੀ ਹੈ।',
    subscribe: 'ਗਾਹਕੀ ਲਓ',
  ),
  'gu': (
    terms: 'AI તપાસ અને જાહેરાત વિના ઍક્સેસ ફક્ત ચૂકવેલા સમયગાળા માટે મળે છે. રદ ન કરો તો સબ્સ્ક્રિપ્શન આપમેળે રિન્યૂ થાય છે.',
    subscribe: 'સબ્સ્ક્રાઇબ કરો',
  ),
  'kn': (
    terms: 'AI ಪರಿಶೀಲನೆ ಮತ್ತು ಜಾಹೀರಾತು ರಹಿತ ಪ್ರವೇಶ ಪಾವತಿಸಿದ ಅವಧಿಯಲ್ಲಿ ಮಾತ್ರ ಲಭ್ಯ. ರದ್ದುಗೊಳಿಸದಿದ್ದರೆ ಚಂದಾದಾರಿಕೆ ಸ್ವಯಂಚಾಲಿತವಾಗಿ ನವೀಕರಣಗೊಳ್ಳುತ್ತದೆ.',
    subscribe: 'ಚಂದಾದಾರರಾಗಿ',
  ),
  'ml': (
    terms: 'AI പരിശോധനയും പരസ്യമില്ലാത്ത ഉപയോഗവും പണം അടച്ച കാലയളവിൽ മാത്രമാണ് ലഭിക്കുക. റദ്ദാക്കിയില്ലെങ്കിൽ സബ്‌സ്‌ക്രിപ്‌ഷൻ സ്വയമേവ പുതുക്കും.',
    subscribe: 'സബ്‌സ്‌ക്രൈബ് ചെയ്യുക',
  ),
  'ne': (
    terms: 'AI जाँच र विज्ञापनरहित पहुँच भुक्तानी गरिएको अवधिमा मात्र उपलब्ध हुन्छ। रद्द नगरे सदस्यता स्वतः नवीकरण हुन्छ।',
    subscribe: 'सदस्यता लिनुहोस्',
  ),
  'az': (
    terms: 'Süni intellektlə yoxlama və reklamsız giriş yalnız ödəniş edilmiş müddətdə keçərlidir. Abunəlik ləğv edilməzsə, avtomatik yenilənir.',
    subscribe: 'Abunə ol',
  ),
  'kk': (
    terms: 'ЖИ арқылы тексеру және жарнамасыз кіру тек төленген кезеңде қолжетімді. Жазылым тоқтатылмаса, автоматты түрде жаңартылады.',
    subscribe: 'Жазылу',
  ),
  'da': (
    terms: 'AI-tjek og reklamefri adgang gælder kun i den betalte periode. Abonnementet fornyes automatisk, hvis det ikke opsiges.',
    subscribe: 'Abonner',
  ),
  'sl': (
    terms: 'Preverjanja z umetno inteligenco in dostop brez oglasov veljajo samo v plačanem obdobju. Naročnina se samodejno podaljša, če je ne odpoveš.',
    subscribe: 'Naroči se',
  ),
  'mn': (
    terms: 'Хиймэл оюунаар шалгах болон зар сурталчилгаагүй ашиглах эрх зөвхөн төлбөр төлсөн хугацаанд хүчинтэй. Цуцлаагүй бол захиалга автоматаар сунгагдана.',
    subscribe: 'Захиалах',
  ),
};
